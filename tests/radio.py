#!/usr/bin/env python3
"""The other side of tests/radio.sh.

    radio.py devices   a few Bluetooth devices in a chip made of software
    radio.py listen    what `pideck-session scout` makes of all of it
"""

import asyncio
import json
import subprocess
import sys
import threading
import time


async def devices():
    from bumble.controller import Controller
    from bumble.core import AdvertisingData, UUID
    from bumble.device import Device
    from bumble.gatt import Characteristic, Service
    from bumble.hci import Address
    from bumble.host import Host
    from bumble.link import LocalLink
    from bumble.transport import open_transport

    class Link(LocalLink):
        """The one of bumble 0.0.236 forgets under which address somebody has
        connected, and Linux uses another one to look around."""

        def send_acl_data(self, sender_controller, destination_address, transport, data):
            for connection in sender_controller.le_connections.values():
                receiver = self.find_le_controller(destination_address)
                if connection.peer_address == destination_address and receiver:
                    asyncio.get_running_loop().call_soon(receiver.on_link_acl_data, connection.self_address, transport, data)
                    return
            super().send_acl_data(sender_controller, destination_address, transport, data)

    link = Link()
    kernel = await open_transport("vhci")
    deck = Controller("deck", host_source=kernel.source, host_sink=kernel.sink, link=link, public_address="D8:3A:DD:00:00:01")

    async def device(name, address, advert, services=()):
        host = Host()
        host.controller = Controller(name, link=link)
        one = Device(name=name, address=Address(address), host=host)
        for service in services:
            one.add_service(service)
        one.advertising_data = bytes(AdvertisingData(advert))
        await one.power_on()
        await one.start_advertising(auto_restart=True)
        return one

    def read(uuid, value):
        return Characteristic(uuid, Characteristic.Properties.READ, Characteristic.READABLE, value)

    kinds = AdvertisingData
    flags = (kinds.FLAGS, bytes([6]))
    there = [
        # 21.50 °C, 48 % and 91 % battery in the open format of BTHome.
        await device("Sensor", "C4:7C:8D:00:00:02", [
            flags, (kinds.COMPLETE_LOCAL_NAME, "Fühler".encode()),
            (kinds.SERVICE_DATA_16_BIT_UUID, bytes([0xD2, 0xFC, 0x40, 0x01, 0x5B, 0x02, 0x66, 0x08, 0x2E, 0x30])),
        ], [
            Service(UUID.from_16_bits(0x180F), [read(UUID.from_16_bits(0x2A19), bytes([91]))]),
            Service(UUID.from_16_bits(0x180A), [read(UUID.from_16_bits(0x2A29), "Werkbank".encode())]),
        ]),
        # A tag that is away from its owner.
        await device("Tag", "E1:09:4A:00:00:03", [
            (kinds.MANUFACTURER_SPECIFIC_DATA, bytes([0x4C, 0x00, 0x12, 0x19, 0x10]) + bytes(24)),
        ]),
    ]
    print("ready", len(there), deck.name, flush=True)
    await asyncio.get_running_loop().create_future()


def listen(program):
    process = subprocess.Popen([program, "scout"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    last, count = {}, {}

    def read():
        for line in process.stdout:
            topic, value = next(iter(json.loads(line).items()))
            if topic == "fault":
                last["fault-" + value["topic"]] = value["reason"]
            else:
                last[topic] = value
            count[topic] = count.get(topic, 0) + 1

    threading.Thread(target=read, daemon=True).start()

    def order(what):
        process.stdin.write(json.dumps(what) + "\n")
        process.stdin.flush()

    failed = []

    def check(name, test, seconds=30):
        end = time.monotonic() + seconds
        while True:
            try:
                good = test()
            except (KeyError, IndexError, StopIteration, TypeError):
                good = None
            if good or time.monotonic() > end:
                break
            time.sleep(0.3)
        print("   ok " if good else "  BAD ", name, flush=True)
        if not good:
            failed.append(name)

    def net(**wanted):
        return next(n for n in last["air"]["nets"] if all(n[k] == v for k, v in wanted.items()))

    def thing(**wanted):
        return next(t for t in last["blue"]["things"] if all(t[k] == v for k, v in wanted.items()))

    order({"watch": ["air", "link", "path", "lan"]})
    check("hears three routers", lambda: len(last["air"]["nets"]) >= 3)
    check("knows its own one", lambda: net(mine=True)["name"] == "Radio Lab" and net(mine=True)["channel"] == 6 and net(mine=True)["security"] == "wpa2-wpa3")
    check("knows that it signs its orders", lambda: net(mine=True)["protected"] != "no" and not net(mine=True)["wps"])
    check("reads names with other letters", lambda: net(name="Frühstück \\ Bar")["security"] == "wpa")
    check("warns of the trap", lambda: any(r["kind"] == "trap" and r["level"] == "bad" for r in last["air"]["remarks"]))
    check("recommends a channel", lambda: any(c["best"] for c in last["air"]["channels"]))
    check("follows the signal", lambda: last["link"]["connected"] and -95 < last["link"]["signal"] < 0 and count["link"] > 3)
    check("asks for a new scan by itself", lambda: count["air"] > 2, 40)
    check("finds the way out", lambda: last["path"]["gateway"]["address"] and last["path"]["verdict"], 40)
    check("finds devices in the network", lambda: last["lan"]["progress"] is None and any(d["own"] for d in last["lan"]["devices"]), 40)
    order({"watch": ["blue"]})
    check("hears the sensor", lambda: {r["kind"]: r["value"] for r in thing(name="Fühler")["readings"]} == {"battery": 91, "temperature": 21.5, "humidity": 48}, 40)
    check("hears the lost tag", lambda: any(t["kind"] == "tracker" and t["alone"] for t in last["blue"]["things"]))
    order({"seek": thing(name="Fühler")["id"] if "blue" in last and last["blue"]["things"] else ""})
    check("follows one device", lambda: count["near"] > 3)
    order({"look": last.get("near", {}).get("id", "")})
    check("looks inside", lambda: last["inside"]["phase"] == "done" and "91 %" in json.dumps(last["inside"], ensure_ascii=False) and "Werkbank" in json.dumps(last["inside"]), 60)
    # Nothing goes on without anybody who looks.
    order({"watch": []})
    time.sleep(3)
    before = dict(count)
    time.sleep(4)
    check("falls silent", lambda: count == before, 0)
    process.stdin.close()
    check("ends with the interface", lambda: process.poll() == 0, 5)
    if failed:
        print(json.dumps(last, ensure_ascii=False, indent=1)[:12000])
        sys.exit(f"{len(failed)} of the checks failed")


if __name__ == "__main__":
    if sys.argv[1] == "devices":
        asyncio.run(devices())
    else:
        listen(sys.argv[2])
