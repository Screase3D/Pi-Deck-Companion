"""A Bluetooth speaker with a microphone, which can do only one thing well.

As long as somebody records from it, it is connected like a telephone: narrow
and thin. For music there is another way, but then its microphone is closed.
WirePlumber changes between the two when a recording begins and ends, but it
waits before both, and now and then it misses one: then a recording runs and
nothing but silence arrives. So the change is made here, before and after, and
nobody listens or speaks until the speaker is there again.

After a few changes some speakers stay silent although everything looks right.
Then they are asked in another way, and if that does not help, connected anew."""

import json
import subprocess
import sys
import threading
import time

# How long a change may take.
CHANGE = 5.0
OPENS = 3.0
# How long it may be away when it is connected anew.
RETURNS = 15.0


def _dump():
    try:
        done = subprocess.run(["pw-dump"], capture_output=True, text=True, timeout=4, check=False)
        found = json.loads(done.stdout)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return []
    return [one for one in found if isinstance(one, dict)] if isinstance(found, list) else []


def _props(one):
    return (one.get("info") or {}).get("props") or {}


def _params(one, name):
    return ((one.get("info") or {}).get("params") or {}).get(name) or []


def _chosen(dump, key):
    """Name of the output or the microphone in use."""
    for one in dump:
        if one.get("type") == "PipeWire:Interface:Metadata" and (one.get("props") or {}).get("metadata.name") == "default":
            for entry in one.get("metadata") or []:
                if entry.get("key") == key and isinstance(entry.get("value"), dict):
                    return entry["value"].get("name", "")
    return ""


def look(dump):
    """The Bluetooth device the sound goes to or comes from, or nothing.

    `speaks` and `hears` tell whether it is the output and the microphone in
    use, `music` whether it is connected for music right now. `ways` and
    `calls` are what it could do for music and as a telephone, the best first,
    `open` whether its microphone is there, and `others` whether somebody
    records at the moment."""
    nodes = [one for one in dump if _props(one).get("media.class")]
    names = {"speaks": _chosen(dump, "default.audio.sink"), "hears": _chosen(dump, "default.audio.source")}
    found = {what: next((_props(one).get("device.id") for one in nodes if _props(one).get("node.name") == name), None)
             for what, name in names.items() if name.startswith("bluez")}
    ids = [i for i in found.values() if i is not None]
    card = next((one for one in dump if ids and one.get("id") == ids[0]), None)
    if card is None:
        return None
    now = next((p.get("name", "") for p in _params(card, "Profile")), "")

    def best(kind):
        some = [p for p in _params(card, "EnumProfile") if str(p.get("name", "")).startswith(kind) and p.get("available") != "no"]
        return [(p["name"], p["index"]) for p in sorted(some, key=lambda p: -p.get("priority", 0))]

    mine = [_props(one) for one in nodes if _props(one).get("device.id") == card["id"]]
    return {"card": card["id"], "address": _props(card).get("api.bluez5.address", ""), "profile": now, "music": now.startswith("a2dp"), "speaks": "speaks" in found, "hears": "hears" in found,
            "ways": best("a2dp-sink"), "calls": best("headset-head-unit"),
            "open": any("Source" in p["media.class"] and str(p.get("api.bluez5.profile", "")).startswith("headset") for p in mine),
            "others": any(_props(one)["media.class"] == "Stream/Input/Audio" for one in nodes)}


def _become(now, index):
    subprocess.run(["wpctl", "set-profile", str(now["card"]), str(index)], capture_output=True, timeout=4, check=False)


class Speaker:
    """What the voice comes out of, and maybe also what it is heard with."""

    def __init__(self):
        # Whether the answer may wait until it sounds good.
        self.clear = True
        self.wireless = False
        # Its microphone is the one in use.
        self.hears = False
        self.before = ""
        # It is a telephone because of us, so we have to take that back.
        self.switched = False
        self.change = None
        # The kind of call that has worked last.
        self.call = ""

    def notice(self):
        """Looks where the sound goes."""
        now = look(_dump())
        self.wireless = now is not None and now["speaks"]
        if now and now["music"]:
            self.before = now["profile"]
        return now

    def to_talk(self):
        """Opens its microphone. Whether it is open, or needs no opening."""
        self.wait()
        now = self.notice()
        self.hears = now is not None and now["hears"]
        if not self.hears:
            return True
        if not now["music"]:
            # Left like this by somebody who is gone.
            self.switched = self.switched or not now["others"]
            return now["open"]
        return self._call(now, self.call)

    def _call(self, now, kind):
        """Connects it like a telephone, the best way if `kind` is not there."""
        if not now["calls"]:
            return False
        self.switched = True
        _become(now, dict(now["calls"]).get(kind, now["calls"][0][1]))
        return self._until(lambda now: not now["music"] and now["open"], OPENS) is not None

    @staticmethod
    def _until(right, seconds):
        """How it is connected as soon as that is right, or nothing."""
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            time.sleep(0.1)
            now = look(_dump())
            if now and right(now):
                return now
        return None

    def recover(self, step):
        """Its microphone is open, but nothing arrives. The first time it hangs
        up and calls in the other way there is, then it is connected anew."""
        now = look(_dump())
        if not now or not now["hears"]:
            return False
        if step > 1:
            now = self._reconnect(now)
            return now is not None and self._call(now, self.call)
        kinds = [name for name, _ in now["calls"]]
        after = kinds.index(now["profile"]) + 1 if now["profile"] in kinds else 0
        if now["ways"]:
            _become(now, dict(now["ways"]).get(self.before, now["ways"][0][1]))
            now = self._until(lambda now: now["music"], OPENS)
            if now is None:
                return False
            time.sleep(0.5)
        self.call = kinds[after % len(kinds)] if kinds else ""
        return self._call(now, self.call)

    def _reconnect(self, now):
        address = now["address"]
        if not address:
            return None
        print("microphone: connects the Bluetooth speaker anew", file=sys.stderr, flush=True)
        for order in ("disconnect", "connect"):
            try:
                subprocess.run(["bluetoothctl", order, address], capture_output=True, timeout=RETURNS, check=False)
            except (OSError, subprocess.TimeoutExpired):
                return None
            time.sleep(1.5 if order == "disconnect" else 0)
        # Its microphone becomes the one in use a moment after it is there.
        now = self._until(lambda now: now["hears"] and now["calls"], RETURNS)
        if now:
            time.sleep(1)
        return now

    def to_music(self):
        """Begins to change back. Nobody may be recording any more."""
        if not self.switched:
            return
        self.switched = False
        self.change = threading.Thread(target=self._to_music, daemon=True)
        self.change.start()

    def _to_music(self):
        end = time.monotonic() + CHANGE
        asked = False
        while time.monotonic() < end:
            now = look(_dump())
            if now and now["music"]:
                # Its amplifier has to wake up as well.
                time.sleep(0.25)
                return
            if now and now["ways"] and not asked:
                asked = True
                _become(now, dict(now["ways"]).get(self.before, now["ways"][0][1]))
            time.sleep(0.12)

    def wait(self, stopped=lambda: False):
        """Until it has changed, before something is played or recorded."""
        change = self.change
        while change and change.is_alive() and not stopped():
            change.join(timeout=0.1)
        if change is self.change:
            self.change = None


SPEAKER = Speaker()
