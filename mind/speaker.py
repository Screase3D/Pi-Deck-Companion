"""A Bluetooth speaker with a microphone, which can do only one thing well.

As long as somebody records from it, it is connected like a telephone: narrow
and thin. For music there is another way, but then its microphone is closed.
WirePlumber changes to the first one as soon as a recording begins, and back
two seconds after its end. Here it goes back at once, and nobody speaks before
the speaker is there again."""

import json
import subprocess
import threading
import time

# How long it may take, and how long WirePlumber thinks about it afterwards.
CHANGE = 5.0
AFTER = 2.6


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


def look(dump):
    """The Bluetooth speaker that is in use: its `card`, the `profile` it has
    now, whether that is for `music`, and those for music, the best one first.
    Nothing if the sound goes somewhere else."""
    name = ""
    for one in dump:
        if one.get("type") == "PipeWire:Interface:Metadata" and (one.get("props") or {}).get("metadata.name") == "default":
            for entry in one.get("metadata") or []:
                if entry.get("key") == "default.audio.sink" and isinstance(entry.get("value"), dict):
                    name = entry["value"].get("name", "")
    sink = next((one for one in dump if name and _props(one).get("node.name") == name and _props(one).get("media.class") == "Audio/Sink"), None)
    if sink is None or not name.startswith("bluez"):
        return None
    card = next((one for one in dump if one.get("id") == _props(sink).get("device.id")), None)
    if card is None:
        return None
    now = next((p.get("name", "") for p in _params(card, "Profile")), "")
    ways = [p for p in _params(card, "EnumProfile") if str(p.get("name", "")).startswith("a2dp-sink") and p.get("available") != "no"]
    ways.sort(key=lambda p: -p.get("priority", 0))
    return {"card": card["id"], "profile": now, "music": now.startswith("a2dp"), "ways": [(p["name"], p["index"]) for p in ways]}


class Speaker:
    """What the voice comes out of."""

    def __init__(self):
        # Whether the answer may wait until it sounds good.
        self.clear = True
        self.wireless = False
        self.before = ""
        self.asleep = 0.0
        self.change = None

    def notice(self):
        """Remembers how music comes out, while a recording is starting."""
        now = look(_dump())
        self.wireless = now is not None
        if now and now["music"]:
            self.before = now["profile"]

    def telephone(self):
        """Whether it sounds like one and could do better."""
        if not self.clear:
            return False
        now = look(_dump())
        return now is not None and not now["music"] and bool(now["ways"])

    def to_music(self):
        """Begins to change over. Nobody may be recording any more."""
        self.asleep = time.monotonic() + AFTER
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
                # The same as before, or WirePlumber changes it once more.
                index = dict(now["ways"]).get(self.before, now["ways"][0][1])
                asked = True
                subprocess.run(["wpctl", "set-profile", str(now["card"]), str(index)], capture_output=True, timeout=4, check=False)
            time.sleep(0.12)

    def wait(self, stopped=lambda: False):
        """Before something is played."""
        change, self.change = self.change, None
        while change and change.is_alive() and not stopped():
            change.join(timeout=0.1)

    def settle(self):
        """Before somebody records again: until then WirePlumber still thinks
        that it is a telephone, and would not make it one."""
        self.wait()
        time.sleep(max(0.0, self.asleep - time.monotonic()))
        self.asleep = 0.0


SPEAKER = Speaker()
