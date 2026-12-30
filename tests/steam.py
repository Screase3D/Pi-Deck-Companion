#!/usr/bin/python3
"""Plugs in a Steam Controller that does not exist and looks what comes of it.

    sudo ./steam.py

Runs in the machine of lite.sh while somebody is logged in at the screen.
Needs python3-evdev and the kernel module uhid.
"""

import os
import select
import shutil
import struct
import subprocess
import sys
import threading
import time

import evdev
from evdev import ecodes as e

CREATE, DESTROY, OUTPUT, INPUT, SET, SET_REPLY = 11, 1, 6, 12, 13, 14
SIZE = 4380
# Its messages with 45, 14 and one byte, its settings and its motors.
DESCRIPTOR = bytes.fromhex(
    "0600ff0901a101150026ff007508"
    "8542952d09018102" "8543950e09018102" "8579950109018102"
    "8501953f0901b102" "8580950909019102" "c0")
# No button that starts something in Pi-Deck, which listens as well.
L3, UP, L4 = 1 << 15, 1 << 13, 1 << 17
RIGHT_TOUCH, RIGHT_PRESS, LEFT_TOUCH = 1 << 21, 1 << 22, 1 << 25


class Fake:
    """The other end of the cable."""

    def __init__(self):
        self.file = os.open("/dev/uhid", os.O_RDWR)
        self.settings = []
        self.motors = []
        name = lambda text, size: text.encode().ljust(size, b"\0")
        self.say(CREATE, name("Steam Controller", 128) + name("test/input0", 64) + name("", 64)
                 + struct.pack("<HHIIII", len(DESCRIPTOR), 3, 0x28DE, 0x1302, 1, 0) + DESCRIPTOR)
        threading.Thread(target=self.hear, daemon=True).start()

    def say(self, kind, data):
        os.write(self.file, (struct.pack("<I", kind) + data).ljust(SIZE, b"\0"))

    def hear(self):
        while True:
            event = os.read(self.file, SIZE)
            kind = struct.unpack_from("<I", event)[0]
            if kind == SET:
                number, _, _, size = struct.unpack_from("<IBBH", event, 4)
                self.settings.append(event[12:12 + size])
                self.say(SET_REPLY, struct.pack("<IH", number, 0))
            elif kind == OUTPUT:
                size = struct.unpack_from("<H", event, 4 + 4096)[0]
                self.motors.append(event[4:4 + size])

    def message(self, data):
        self.say(INPUT, struct.pack("<H", len(data)) + data)

    def state(self, buttons=0, pull=(0, 0), left=(0, 0), right=(0, 0), left_pad=(0, 0), right_pad=(0, 0)):
        self.message(struct.pack("<BBI6h2hH2hH", 0x42, 1, buttons, *pull, *left, *right, *left_pad, 0, *right_pad, 0).ljust(46, b"\0"))


def find(name, there=True, seconds=8):
    """Waits until a device with this name is there, or gone."""
    end = time.time() + seconds
    while time.time() < end:
        for path in evdev.list_devices():
            try:
                device = evdev.InputDevice(path)
            except OSError:
                continue
            if device.name == name and "virtual" in os.path.realpath(f"/sys/class/input/{os.path.basename(path)}") and device.info.vendor in (0x28DE, 0):
                if there:
                    return device
                break
        else:
            if not there:
                return None
        time.sleep(0.1)
    sys.exit(f"{name}: {'missing' if there else 'still there'}")


def events(device, seconds=0.4):
    """Everything it says in this time, the last value of each code and the sums."""
    last, total = {}, {}
    end = time.time() + seconds
    while (rest := end - time.time()) > 0:
        if select.select([device], [], [], rest)[0]:
            for one in device.read():
                if one.type != e.EV_SYN:
                    last[(one.type, one.code)] = one.value
                    total[(one.type, one.code)] = total.get((one.type, one.code), 0) + one.value
    return last, total


def check(what, right):
    print(f"   {'ok' if right else 'NO'}  {what}")
    if not right:
        sys.exit(1)


fake = Fake()
time.sleep(2.5)
check("it does not have to be a mouse any more", any(s[:6] == bytes([1, 0x87, 3, 9, 0, 0]) for s in fake.settings))
fake.state()
pad, mouse = find("Steam Controller"), find("Steam Controller pads")
check("games know who it is", (pad.info.vendor, pad.info.product) == (0x28DE, 0x1302))

fake.state(L3 | UP | L4, pull=(32767, 0), left=(-32768, 32767))
last, _ = events(pad)
check("buttons", last.get((e.EV_KEY, e.BTN_THUMBL)) == 1 and last.get((e.EV_KEY, 0x224)) == 1)
check("cross and stick", last.get((e.EV_ABS, e.ABS_HAT0Y)) == -1 and last.get((e.EV_ABS, e.ABS_X), 0) <= -32767 and last.get((e.EV_ABS, e.ABS_Y)) == -32767)
check("trigger", last.get((e.EV_ABS, e.ABS_Z)) == 1023)
fake.state()
events(pad)

for x in range(-12000, 12001, 600):
    fake.state(RIGHT_TOUCH, right_pad=(x, 0))
    time.sleep(0.004)
_, total = events(mouse)
check(f"the right pad moves the pointer by {total.get((e.EV_REL, e.REL_X))}", total.get((e.EV_REL, e.REL_X), 0) > 100)
fake.state(RIGHT_TOUCH | RIGHT_PRESS, right_pad=(12000, 0))
last, _ = events(mouse)
check("and clicks", last.get((e.EV_KEY, e.BTN_LEFT)) == 1)
fake.state()
events(mouse)
for y in range(16000, -16001, -800):
    fake.state(LEFT_TOUCH, left_pad=(0, y))
    time.sleep(0.004)
_, total = events(mouse)
check(f"the left pad scrolls by {total.get((e.EV_REL, e.REL_WHEEL))}", total.get((e.EV_REL, e.REL_WHEEL), 0) < -2)
fake.state()

effect = evdev.ff.Effect(e.FF_RUMBLE, -1, 0, evdev.ff.Trigger(0, 0), evdev.ff.Replay(300, 0),
                         evdev.ff.EffectType(ff_rumble_effect=evdev.ff.Rumble(strong_magnitude=0x8000, weak_magnitude=0x1000)))
number = pad.upload_effect(effect)
pad.write(e.EV_FF, number, 1)
time.sleep(0.8)
strong = [m for m in fake.motors if m[:1] == b"\x80" and m[4:6] == b"\x00\x80"]
check(f"it shakes, {len(strong)} times said", len(strong) >= 4)
check("and stops", fake.motors[-1][4:6] == b"\0\0")
pad.erase_effect(number)

# Steam reads it by itself.
shutil.copy("/usr/bin/sleep", "/tmp/steam")
steam = subprocess.Popen(["/tmp/steam", "60"])
find("Steam Controller", there=False)
print("   ok  out of the way while Steam runs")
steam.kill()
steam.wait()
time.sleep(3)
fake.state()
find("Steam Controller")
print("   ok  back again")
fake.say(DESTROY, b"")
find("Steam Controller", there=False)
print("   ok  unplugged")
