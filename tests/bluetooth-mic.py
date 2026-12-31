#!/usr/bin/env python3
"""Finds out where the voice gets lost between a Bluetooth microphone and the deck.

Runs on the deck, as the normal user, and changes nothing for good: every way
the device can be connected as a telephone is tried for a few seconds, then it
goes back to music. Addresses and names of devices are not shown."""

import array
import json
import math
import os
import re
import select
import subprocess
import sys
import time

GERMAN = os.environ.get("LANG", "").startswith("de") or "--de" in sys.argv
SECONDS = 5


def say(german, english):
    print(german if GERMAN else english, flush=True)


def run(*command, wait=8):
    try:
        done = subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=wait, check=False)
        return done.stdout + done.stderr
    except (OSError, subprocess.TimeoutExpired) as error:
        return f"{command[0]}: {type(error).__name__}"


def hidden(text):
    return re.sub(r"(?i)\b[0-9a-f]{2}(?:[:_][0-9a-f]{2}){5}\b", "<address>", text)


def dump():
    try:
        return [one for one in json.loads(run("pw-dump")) if isinstance(one, dict)]
    except ValueError:
        return []


def props(one):
    return (one.get("info") or {}).get("props") or {}


def params(one, name):
    return ((one.get("info") or {}).get("params") or {}).get(name) or []


def card():
    """The Bluetooth device that can be a telephone."""
    for one in dump():
        if props(one).get("device.api") == "bluez5" and any(str(p.get("name", "")).startswith("headset") for p in params(one, "EnumProfile")):
            return one
    return None


def source(number):
    for one in dump():
        p = props(one)
        if p.get("device.id") == number and "Source" in p.get("media.class", "") and str(p.get("api.bluez5.profile", "")).startswith("headset"):
            return one
    return None


def packets():
    """Voice packets the chip has received and sent so far."""
    return [int(n) for n in re.findall(r"sco:(\d+)", run("hciconfig"))[:2]]


def record(name):
    """What arrives in a few seconds: bytes, share of samples that are not zero, the loudest one in dB, seconds until the first."""
    # Newer ones put a header in front if nobody tells them not to.
    plain = ["--raw"] if "--raw" in run("pw-record", "--help") else []
    process = subprocess.Popen(["pw-record", *plain, "--target", name, "--rate", "16000", "--channels", "1", "--format", "s16", "-"],
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    data, first, begin = b"", None, time.monotonic()
    while time.monotonic() - begin < SECONDS:
        if select.select([process.stdout], [], [], 0.1)[0]:
            piece = os.read(process.stdout.fileno(), 65536)
            if not piece:
                break
            if first is None and any(piece[-len(piece) // 2:]):
                first = round(time.monotonic() - begin, 1)
            data += piece
    process.kill()
    said = process.stderr.read().decode(errors="replace").strip()
    process.wait()
    # A header of a sound file is not a sound.
    samples = array.array("h", data[128:len(data) // 2 * 2])
    loudest = max((abs(s) for s in samples), default=0)
    return {"bytes": len(data), "not zero": f"{100 * sum(1 for s in samples if s) // max(1, len(samples))} %",
            "loudest": f"{round(20 * math.log10(loudest / 32768))} dB" if loudest else "nothing", "first": first, "says": hidden(said)[:200]}


def attempt(title, number, profile, before=lambda: None):
    before()
    run("wpctl", "set-profile", str(number), str(profile["index"]))
    end = time.monotonic() + 6
    while (node := source(number)) is None and time.monotonic() < end:
        time.sleep(0.2)
    print(f"\n== {title}: {profile['name']} ({hidden(str(profile.get('description', '')))})")
    if node is None:
        print("   no microphone appears")
        return
    p = props(node)
    print(f"   codec {p.get('api.bluez5.codec')}, volume {[q.get('volume') for q in params(node, 'Props') if 'volume' in q]}, "
          f"mute {[q.get('mute') for q in params(node, 'Props') if 'mute' in q]}")
    old = packets()
    say(f"   >>> JETZT {SECONDS} Sekunden lang laut sprechen <<<", f"   >>> SPEAK NOW for {SECONDS} seconds <<<")
    found = record(p["node.name"])
    new = packets()
    print("   " + ", ".join(f"{k} {v}" for k, v in found.items() if v not in ("", None)))
    print(f"   packets received {new[0] - old[0]}, sent {new[1] - old[1]}" if len(old) == len(new) == 2 else "   packets unknown")


def main():
    found = card()
    if found is None:
        say("Kein verbundenes Bluetooth-Gerät mit Mikrofon gefunden.", "No connected Bluetooth device with a microphone was found.")
        return 1
    number = found["id"]
    every = params(found, "EnumProfile")
    now = next(iter(params(found, "Profile")), {})
    print("kernel", run("uname", "-r").strip())
    print(hidden(run("dpkg-query", "-W", "-f", "${Package} ${Version}\n", "pipewire", "libspa-0.2-bluetooth", "wireplumber", "bluez")).strip())
    print("profile now:", now.get("name"))
    for p in every:
        print(f"   {p.get('index')} {p.get('name')} priority {p.get('priority')} available {p.get('available')}")
    print("somebody records:", [props(o).get("application.name") or props(o).get("node.name") for o in dump() if props(o).get("media.class") == "Stream/Input/Audio"])
    calls = sorted((p for p in every if str(p.get("name", "")).startswith("headset-head-unit")), key=lambda p: -p.get("priority", 0))
    music = next((p for p in every if str(p.get("name", "")).startswith("a2dp-sink")), None)
    address = props(found).get("api.bluez5.address", "")

    def quiet():
        if music:
            run("wpctl", "set-profile", str(number), str(music["index"]))
            time.sleep(2)

    for p in calls:
        attempt("as a telephone", number, p, quiet)
    if calls and address:
        say("\nJetzt wird der Lautsprecher kurz getrennt und neu verbunden …", "\nNow the speaker is disconnected and connected again …")
        run("bluetoothctl", "disconnect", address)
        time.sleep(3)
        run("bluetoothctl", "connect", address, wait=20)
        end = time.monotonic() + 15
        while card() is None and time.monotonic() < end:
            time.sleep(0.5)
        again = card()
        if again is None:
            print("   it does not come back")
        else:
            time.sleep(3)
            number = again["id"]
            for p in calls:
                attempt("after connecting again", number, p, quiet)
    back = next((p for p in every if p.get("name") == now.get("name")), music)
    if back:
        run("wpctl", "set-profile", str(number), str(back["index"]))
    print("\n== messages")
    print(hidden(run("sh", "-c", "journalctl -k -b --no-pager -o cat | grep -iE 'bluetooth|hci0|sco' | tail -n 15")).strip())
    print(hidden(run("sh", "-c", "journalctl --user -b --no-pager -o cat -u pipewire -u wireplumber | grep -iE 'bluez|sco|hfp|hsp|msbc|cvsd|profile' | tail -n 25")).strip())
    return 0


if __name__ == "__main__":
    sys.exit(main())
