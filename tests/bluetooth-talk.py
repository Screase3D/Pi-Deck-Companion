#!/usr/bin/env python3
"""Asks a Bluetooth speaker with a microphone the way the local AI does it:
open the microphone, record, answer with a tone, and again. With the real
`speaker.py`, without a model. Nobody has to speak, but listen for the tones.

Runs on the deck as the normal user, next to `speaker.py` and `mic.py`."""

import array
import math
import os
import re
import select
import subprocess
import sys
import time

here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [here, os.path.join(here, "../mind")]
sys.dont_write_bytecode = True
import speaker  # pylint: disable=import-error,wrong-import-position

ROUNDS = int(os.environ.get("ROUNDS", "20"))
START = time.monotonic()
GERMAN = "--de" in sys.argv


def packets():
    said = subprocess.run(["hciconfig"], capture_output=True, text=True, check=False).stdout
    return int((re.findall(r"sco:(\d+)", said) or ["0"])[0])


def record(seconds=2.0):
    before = packets()
    process = subprocess.Popen(["pw-record", "--raw", "--rate", "16000", "--channels", "1", "--format", "s16", "-"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    begin, first = time.monotonic(), None
    while time.monotonic() - begin < seconds:
        if select.select([process.stdout], [], [], 0.05)[0] and any(os.read(process.stdout.fileno(), 65536)) and first is None:
            first = time.monotonic() - begin
    process.kill()
    process.wait()
    return packets() - before, first


def tone(number):
    """Higher every time, so that a missing one can be heard."""
    pitch = 440 * 2 ** ((number % 12) / 12)
    wave = [int(9000 * math.sin(2 * math.pi * pitch * i / 24000)) if i > 7000 else 0 for i in range(20000)]
    subprocess.run(["pw-play", "--raw", "--rate", "24000", "--channels", "1", "--format", "s16", "-"], input=array.array("h", wave).tobytes(), stderr=subprocess.DEVNULL, timeout=15, check=False)


def main():
    one = speaker.SPEAKER
    silent, thin, slow = 0, 0, 0.0
    subprocess.run(["wpctl", "set-log-level", "2,spa.bluez5*:4"], capture_output=True, check=False)
    since = time.strftime("%Y-%m-%d %H:%M:%S")
    print(f"{ROUNDS} Runden, etwa {ROUNDS * 6 // 60 + 1} Minuten. Bitte mitzählen, wie viele Töne du hörst." if GERMAN else f"{ROUNDS} rounds. Please count the tones you hear.", flush=True)
    for number in range(1, ROUNDS + 1):
        begin = time.monotonic()
        opened = one.to_talk()
        opening = time.monotonic() - begin
        if not one.hears:
            print("the microphone in use is not the one of the speaker")
            return 1
        count, first = record()
        mended = ""
        for step in (1, 2):
            if count:
                break
            silent += step == 1
            fine = one.recover(step)
            count, first = record()
            mended += f", recover {step}: {fine} {count}"
        begin = time.monotonic()
        one.to_music(patient=False)
        one.wait()
        back = time.monotonic() - begin
        slow = max(slow, opening, back)
        now = one._look() or {}  # pylint: disable=protected-access
        thin += not now.get("music")
        tone(number)
        one.to_music()
        print(f"[{time.monotonic() - START:4.0f} s] {number:2}: open {opened} {opening:.1f} s, {count} packets, first sound {'never' if first is None else f'{first:.1f} s'}{mended}, "
              f"answer as {'music' if now.get('music') else 'telephone'} after {back:.1f} s", flush=True)
        # Sometimes somebody goes on at once, sometimes not.
        time.sleep((0.3, 2, 6)[number % 3])
    one.wait()
    now = one._look() or {}  # pylint: disable=protected-access
    print(f"\n== {ROUNDS} rounds, {silent} times silent at first, {thin} answers as a telephone, longest wait {slow:.1f} s, at the end {'music' if now.get('music') else 'telephone'}")
    subprocess.run(["wpctl", "set-log-level", "-"], capture_output=True, check=False)
    lines = subprocess.run(["journalctl", "--user", "-u", "wireplumber", "--since", since, "--no-pager", "-o", "short-monotonic"], capture_output=True, text=True, check=False).stdout.splitlines()
    told = [re.sub(r"(?i)\b[0-9a-f]{2}(?:[:_][0-9a-f]{2}){5}\b", "<address>", re.sub(r"^\[ *([\d.]+)\] \S+ \S+", r"\1", line))[:190] for line in lines
            if re.search(r"(?i)codec switch|codec_switch|failed|profiles changed|error|Unable|SetConfiguration|transport.*(remove|free|state)", line)]
    print("-- messages", len(lines), len(told))
    print("\n".join(told[:45]))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    finally:
        speaker.SPEAKER.to_music()
        speaker.SPEAKER.wait()
