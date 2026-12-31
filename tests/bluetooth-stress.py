#!/usr/bin/env python3
"""Changes a Bluetooth speaker with a microphone between music and telephone
until it stays silent, in several ways, and finds out what brings it back.

Runs on the deck as the normal user. Nobody has to speak: it counts the voice
packets the chip receives. Addresses and names of devices are not shown."""

import importlib.util
import os
import re
import select
import subprocess
import sys
import time

here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("mic", os.path.join(here, "mic.py" if os.path.exists(os.path.join(here, "mic.py")) else "bluetooth-mic.py"))
mic = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mic)
CYCLES = int(os.environ.get("CYCLES", "12"))
START = time.time()


def note(text):
    print(f"[{time.time() - START:5.0f} s] {mic.hidden(text)}", flush=True)


def received():
    return (mic.packets() or [0])[0]


def profile():
    one = mic.card()
    return next(iter(mic.params(one, "Profile")), {}).get("name") if one else None


def until(right, seconds):
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if right():
            return True
        time.sleep(0.15)
    return False


def become(kind, seconds=5):
    """Whether it is connected like that now."""
    one = mic.card()
    some = [p for p in mic.params(one, "EnumProfile") if str(p.get("name", "")).startswith(kind)] if one else []
    if not some:
        return False
    mic.run("wpctl", "set-profile", str(one["id"]), str(max(some, key=lambda p: p.get("priority", 0))["index"]))
    if kind == "a2dp":
        return until(lambda: str(profile()).startswith("a2dp"), seconds)
    return until(lambda: (c := mic.card()) is not None and mic.source(c["id"]) is not None, seconds)


def listen(seconds=2.5):
    """Records like the local AI. How many packets came, and whether there was a sound."""
    before = received()
    process = subprocess.Popen(["pw-record", "--raw", "--rate", "16000", "--channels", "1", "--format", "s16", "-"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    sound, end = False, time.monotonic() + seconds
    while time.monotonic() < end:
        if select.select([process.stdout], [], [], 0.1)[0]:
            sound = any(os.read(process.stdout.fileno(), 65536)) or sound
    process.kill()
    process.wait()
    return received() - before, sound


def works():
    """Whether its microphone brings something."""
    if not become("headset"):
        return False
    packets, sound = listen(3)
    note(f"   microphone: {packets} packets, {'sound' if sound else 'silence'}")
    return packets > 0


def back(address):
    """Tries one thing after the other until its microphone works again."""
    def connect():
        for number in range(2):
            said = mic.run("bluetoothctl", "connect", address, wait=20)
            line = next((l for l in said.splitlines() if "ailed" in l or "uccess" in l), said.strip()[-120:])
            note(f"   connect {number + 1}: {line}")
            if until(lambda: mic.card() is not None, 8):
                time.sleep(2)
                return True
            time.sleep(4)
        return False

    def anew():
        mic.run("bluetoothctl", "disconnect", address)
        time.sleep(4)
        return connect()

    def chip():
        mic.run("bluetoothctl", "power", "off")
        time.sleep(3)
        note("   " + (mic.run("bluetoothctl", "power", "on").strip().splitlines() or [""])[-1])
        time.sleep(3)
        return mic.card() is not None or connect()

    def sound():
        mic.run("systemctl", "--user", "restart", "wireplumber", "pipewire", "pipewire-pulse", wait=20)
        time.sleep(6)
        return mic.card() is not None or connect()

    if mic.card() is not None and works():
        return "nothing"
    if mic.card() is None and connect() and works():
        return "connect"
    for name, way in (("through music", lambda: become("a2dp")), ("disconnect and connect", anew), ("sound service", sound), ("chip off and on", chip)):
        note(f"tries: {name}")
        if way() and works():
            return name
    return None


def cycles(name, one):
    note(f"== {name}")
    become("a2dp")
    time.sleep(3)
    for number in range(1, CYCLES + 1):
        packets, said = one()
        note(f"   {number}: {packets} packets {said}")
        if packets == 0:
            return number
    return 0


def as_now():
    talks = become("headset")
    packets, _ = listen()
    music = become("a2dp")
    time.sleep(2.5)
    return packets, f"telephone {talks}, music {music}"


def patient():
    talks = become("headset")
    time.sleep(0.8)
    packets, _ = listen()
    # Until the voice connection has really ended.
    last = [received()]

    def over():
        time.sleep(0.5)
        last.append(received())
        return last[-1] == last[-2]
    ended = until(over, 9)
    time.sleep(0.5)
    music = become("a2dp")
    time.sleep(2.5)
    return packets, f"telephone {talks}, ended {ended}, music {music}"


def stays():
    if not str(profile()).startswith("headset"):
        become("headset")
    packets, _ = listen()
    time.sleep(2.5)
    return packets, f"stays {profile()}"


def main():
    known = re.findall(r"Device ((?:[0-9A-F]{2}:){5}[0-9A-F]{2})", mic.run("bluetoothctl", "devices", "Paired"))
    one = mic.card()
    address = mic.props(one).get("api.bluez5.address", "") if one else ""
    if not address:
        # Those that can be a telephone.
        address = next((a for a in known if "Handsfree " in mic.run("bluetoothctl", "info", a) or "Headset " in mic.run("bluetoothctl", "info", a)), "")
    if not address:
        mic.say("Kein Bluetooth-Gerät mit Mikrofon gefunden.", "No Bluetooth device with a microphone was found.")
        return 1
    mic.say("Das dauert etwa fünf Minuten, du musst nichts sagen.", "This takes about five minutes, you do not have to speak.")
    since = time.strftime("%Y-%m-%d %H:%M:%S")
    note(f"now: {profile()}")
    found = back(address)
    note(f"brought back by: {found}")
    results = {}
    if found:
        for name, way in (("as it is now", as_now), ("patient", patient), ("stays a telephone", stays)):
            results[name] = cycles(name, way)
            if results[name]:
                found = back(address)
                note(f"brought back by: {found}")
                if not found:
                    break
    become("a2dp")
    print("\n== result")
    for name, number in results.items():
        print(f"   {name}: {f'silent in round {number}' if number else f'{CYCLES} rounds without a problem'}")
    print("== messages")
    for order in (["journalctl", "-k"], ["journalctl", "-u", "bluetooth"], ["journalctl", "--user", "-u", "wireplumber", "-u", "pipewire"]):
        lines = mic.run(*order, "--since", since, "--no-pager", "-o", "cat").splitlines()
        lines = [l for l in lines if order[1] != "-k" or re.search(r"(?i)bluetooth|hci|sco", l)]
        shown = list(dict.fromkeys(l.strip()[:200] for l in lines))[-14:]
        print("--", order[-1], len(lines))
        print(mic.hidden("\n".join(shown)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
