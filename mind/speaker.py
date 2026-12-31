"""A Bluetooth speaker with a microphone, which can do only one thing well.

As long as somebody records from it, it is connected like a telephone: narrow
and thin. For music there is another way, but then its microphone is closed.
WirePlumber changes between the two when a recording begins and ends, but it
waits before both and believes what it is told. The change is made here instead,
and nobody listens or speaks until the speaker is really there again.

What it is told is not always true: on the way back to music a speaker may have
no line for music any more. PipeWire takes away its sound and its microphone
then, tries for a long time to get a new line, and still calls it a telephone.
Whoever records now hears nothing but silence. So only the sound and the
microphone themselves count here, never the name of the profile, and the change
to a telephone is always asked for, even if it seems to be one."""

import json
import subprocess
import sys
import threading
import time

# How long the microphone may take to open.
OPENS = 4.0
# With a line for music the change takes no time, without one it can take
# forever. An answer does not wait for that, it is spoken as a telephone.
QUICK = 1.5
# How long a new line for music may take when nobody waits for it.
PATIENT = 12.0
# How long it may be away when it is connected anew, and how often to ask.
RETURNS = 15.0
CALLS = 3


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


def look(dump, known=""):
    """The Bluetooth device the sound goes to or comes from, or nothing. While
    it changes it may be neither, then its address is `known`.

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
    if card is None and known:
        card = next((one for one in dump if _props(one).get("device.api") == "bluez5" and _props(one).get("api.bluez5.address") == known), None)
    if card is None:
        return None
    now = next((p.get("name", "") for p in _params(card, "Profile")), "")

    def best(kind):
        some = [p for p in _params(card, "EnumProfile") if str(p.get("name", "")).startswith(kind) and p.get("available") != "no"]
        return [(p["name"], p["index"]) for p in sorted(some, key=lambda p: -p.get("priority", 0))]

    mine = [_props(one) for one in nodes if _props(one).get("device.id") == card["id"]]

    def there(kind, profile):
        return any(kind in p["media.class"] and str(p.get("api.bluez5.profile", "")).startswith(profile) for p in mine)
    return {"card": card["id"], "address": _props(card).get("api.bluez5.address", ""), "profile": now,
            "music": there("Sink", "a2dp"), "speaks": "speaks" in found, "hears": "hears" in found,
            "ways": best("a2dp-sink"), "calls": best("headset-head-unit"), "open": there("Source", "headset"),
            "others": any(_props(one)["media.class"] == "Stream/Input/Audio" for one in nodes)}


def _order(seconds, *command, stopped=lambda: False):
    """Runs a program, but not for longer than somebody wants to wait."""
    try:
        process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError:
        return
    end = time.monotonic() + seconds
    while process.poll() is None:
        if time.monotonic() > end or stopped():
            process.kill()
            process.wait()
            return
        time.sleep(0.05)


def _become(now, index):
    """Asks for another profile, 0 is none at all. It is not kept for later."""
    _order(4, "wpctl", "set-profile", str(now["card"]), str(index))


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
        # Somebody wants to speak, a patient change has to stop.
        self.hurry = threading.Event()
        self.address = ""

    def _look(self):
        now = look(_dump(), self.address)
        if now:
            self.address = now["address"]
        return now

    def notice(self):
        """Looks where the sound goes."""
        now = look(_dump())
        self.address = now["address"] if now else ""
        self.wireless = now is not None and now["speaks"]
        if now and now["music"] and now["profile"].startswith("a2dp"):
            self.before = now["profile"]
        return now

    def _until(self, right, seconds, stopped=lambda: False):
        """How it is connected as soon as that is right, or nothing."""
        end = time.monotonic() + seconds
        while time.monotonic() < end and not stopped():
            now = self._look()
            if now and right(now):
                return now
            time.sleep(0.1)
        return None

    def to_talk(self):
        """Opens its microphone. Whether it is open, or needs no opening."""
        self.hurry.set()
        self.wait()
        self.hurry.clear()
        now = self.notice()
        self.hears = now is not None and now["hears"]
        if not self.hears:
            return True
        if now["open"] and now["others"]:
            # Somebody talks with it already.
            return True
        return self._call(now)

    def _call(self, now):
        if not now["calls"]:
            return False
        self.switched = True
        _become(now, now["calls"][0][1])
        return self._until(lambda now: now["open"], OPENS) is not None

    def to_music(self, patient=True):
        """Begins to change back. Nobody may be recording any more. If it is
        not `patient`, it is a telephone again if that does not work at once."""
        if not self.switched:
            return
        self.change = threading.Thread(target=self._to_music, args=(patient, self.change), daemon=True)
        self.change.start()

    def _music(self, seconds):
        now = self._look()
        if now is None or not now["ways"]:
            return False
        _become(now, dict(now["ways"]).get(self.before, now["ways"][0][1]))
        return self._until(lambda now: now["music"], seconds, self.hurry.is_set) is not None

    def _to_music(self, patient, earlier):
        if earlier:
            earlier.join()
        if not self.switched or self.hurry.is_set():
            return
        if self._music(QUICK):
            self.switched = False
            # Its amplifier has to wake up as well.
            time.sleep(0.25)
            return
        now = self._look()
        if now is None:
            return
        if patient and not self.hurry.is_set():
            # A speaker that is connected gets the lines that are missing.
            print("speaker: no line for music, asks for a new one", file=sys.stderr, flush=True)
            _order(PATIENT, "bluetoothctl", "connect", now["address"], stopped=self.hurry.is_set)
            if self._music(PATIENT):
                self.switched = False
                return
        if not self.hurry.is_set():
            # Thin, but it can be heard and it hears.
            self._call(self._look() or now)

    def wait(self, stopped=lambda: False):
        """Until it has changed, before something is played or recorded."""
        change = self.change
        while change and change.is_alive() and not stopped():
            change.join(timeout=0.1)
        if change is self.change:
            self.change = None

    def recover(self, step, stopped=lambda: False):
        """Its microphone is open, but nothing arrives. The first time it hangs
        up and calls again, then it is connected anew."""
        now = self._look()
        if now is None:
            return False
        if step == 1:
            _become(now, 0)
            time.sleep(0.7)
            return self._call(now)
        now = self._reconnect(now, stopped)
        return now is not None and self._call(now)

    def _reconnect(self, now, stopped):
        if not now["address"]:
            return None
        print("speaker: is connected anew", file=sys.stderr, flush=True)
        _order(5, "bluetoothctl", "disconnect", now["address"])
        for _ in range(CALLS):
            # Right after it was sent away it does not answer for a while.
            time.sleep(2)
            _order(RETURNS, "bluetoothctl", "connect", now["address"], stopped=stopped)
            there = self._until(lambda now: now["calls"], 5, stopped)
            if there:
                # Its microphone becomes the one in use a moment later.
                time.sleep(1)
            if there or stopped():
                return there
        return None


SPEAKER = Speaker()
