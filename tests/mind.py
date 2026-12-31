#!/usr/bin/python3
"""Talks to the assistant of the deck without a model, or with one.

    dbus-run-session -- tests/mind.py target/debug            # simulation
    dbus-run-session -- tests/mind.py target/debug --real gemma-4-e2b

The second way downloads the model and asks what somebody would ask."""

import atexit
import json
import os
import pathlib
import queue
import subprocess
import sys
import tempfile
import threading
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "mind"))
import lookup  # noqa: E402
import memory  # noqa: E402
import quick  # noqa: E402
import spell  # noqa: E402
import voice  # noqa: E402
import words  # noqa: E402

PROGRAMS = ["PPSSPP", "Chromium", "Steam", "Thunar", "Visual Studio Code"]
FACTS = {"now": {"temp": 48, "fan": 30, "load": 12, "mhz": 1500, "memory": "2.1 of 7.9 GB", "disk": "61 of 238 GB", "profile": "balanced", "time": "08:30",
                 "date": "2026-12-30", "network": "Wi-Fi, 71 %"}, "programs": PROGRAMS, "owner": "Dennis",
         "weather": {"today": {"code": 3, "low": 1.4, "high": 5.6, "rain": 20}, "tomorrow": {"code": 61, "low": 2, "high": 4, "rain": 80}}}


class Mind:
    def __init__(self, binaries, *options, **more):
        environment = os.environ | more | {"PIDECKCTL": str(pathlib.Path(binaries) / "pideckctl"), "PYTHONDONTWRITEBYTECODE": "1"}
        self.process = subprocess.Popen([sys.executable, str(ROOT / "mind/main.py"), *options], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env=environment)
        # Nothing may stay behind after a check that failed.
        atexit.register(self.process.kill)
        self.news = queue.Queue()
        self.acts = []
        threading.Thread(target=self.hear, daemon=True).start()

    def hear(self):
        for line in self.process.stdout:
            news = json.loads(line)
            if news["say"] == "act":
                self.acts.append((news["action"], news["args"]))
                self.send("did", id=news["id"], text="ok")
            self.news.put(news)

    def send(self, order, **facts):
        self.process.stdin.write(json.dumps({"do": order, **facts}) + "\n")
        self.process.stdin.flush()

    def until(self, kind, seconds=20, **facts):
        """All news up to this one."""
        seen = []
        end = time.time() + seconds
        while time.time() < end:
            try:
                news = self.news.get(timeout=max(0.01, end - time.time()))
            except queue.Empty:
                break
            seen.append(news)
            if news["say"] == kind and all(news.get(k) == v for k, v in facts.items()):
                return seen
        sys.exit(f"no {kind} {facts}, but {seen[-6:]}")

    def ask(self, text, seconds=20, **more):
        self.acts.clear()
        self.send("ask", text=text, **more)
        seen = self.until("phase", seconds, name="idle")
        return next(n["text"] for n in seen if n["say"] == "answered"), seen


def check(what, right, facts=""):
    print(f"   {'ok' if right else 'NO'}  {what} {facts if not right else ''}")
    if not right:
        sys.exit(1)


def rules():
    def ask(text, german=True):
        return quick.understand(text, FACTS, german)

    check("hears numbers", [quick.number(w) for w in ("dreißig", "fünfunddreißig", "thirty-five", "hundert", "7")] == [30, 35, 35, 100, 7])
    check("knows plain orders", ask("Hey Deck, stell die Lautstärke auf dreißig Prozent.")[0] == [("volume", {"to": 30})])
    check("knows its programs", ask("Starte bitte PPSSPP!")[0] == [("open", {"name": "PPSSPP"})] and ask("öffne Netflix") is None)
    check("counts minutes", ask("Mach einen Timer für 5 Minuten")[0] == [("timer", {"seconds": 300})] and ask("remind me in an hour", False)[0] == [("timer", {"seconds": 3600})])
    check("switches off only after a question", ask("Schalte das Deck aus")[0] == [("power", {"do": "off"})])
    check("leaves real questions to the model", all(ask(t) is None for t in ("Warum ist es so laut?", "Was kannst du?", "Ist die Temperatur zu heiß?", "Erzähl mir einen Witz")))
    check("puts right what was misheard", quick.heard("Wie warn ist es? Warum ist mein Wählerin so langsam?") == "Wie warm ist es? Warum ist mein WLAN so langsam?")
    # Everything that is switched, set and asked without a model.
    full = FACTS | {"timers": [{"left": 500, "label": "Pizza"}], "alarm": "07:00", "weekday": 2, "notices": [{"title": "Update", "text": "3 Pakete"}],
                    "days": [FACTS["weather"]["today"], FACTS["weather"]["tomorrow"], {"code": 0, "low": -2, "high": 3, "rain": 0}, {"code": 71, "low": -4, "high": 0, "rain": 60}]}

    def acts(text):
        known = quick.understand(text, full)
        return known and known[0]

    def says(text):
        known = quick.understand(text, full)
        return known[1] if known and not known[0] else None

    for text, wanted in {
        "Schalte das WLAN aus": [("switch", {"id": "wifi", "on": False})], "Nachtlicht an": [("switch", {"id": "night", "on": True})],
        "dunkles Design": [("switch", {"id": "look", "on": False})], "Verbinde den Lautsprecher": [("connect", {"kind": "sound"})],
        "Weck mich morgen um halb acht": [("alarm", {"on": True, "time": "07:30"})], "Weck mich in 20 Minuten": [("timer", {"seconds": 1200})],
        "Stopp den Timer": [("timer-stop", {})], "Suche Lofi Musik auf YouTube": [("web", {"text": "Lofi Musik", "site": "youtube"})],
        "Zeig mir meine Bilder": [("folder", {"name": "Pictures"})], "Nimm den Bildschirm auf": [("film", {"on": True})],
        "Programme nebeneinander": [("windows", {"do": "split"})], "Mach lauter und öffne Steam": [("volume", {"by": 10}), ("open", {"name": "Steam"})],
        "Merk dir, dass ich am Freitag zum Zahnarzt muss": [("memory-add", {"text": "Ich muss am Freitag zum Zahnarzt"})],
        "Vergiss das mit dem Zahnarzt": [("memory-forget", {"text": "dem Zahnarzt"})], "Danke!": [("end", {})],
        "Mach mal einen Speedtest": [("page", {"id": "route"})], "Wo sind meine Kopfhörer?": [("page", {"id": "seek"})], "Wer ist in meinem WLAN?": [("page", {"id": "lan"})],
        "Welcher Kanal ist am besten?": [("page", {"id": "channels"})], "Ist mein WLAN sicher?": [("page", {"id": "guard"})], "Öffne den Bluetooth-Scanner": [("page", {"id": "blue"})],
        "Zeig mir die Sensoren": [("page", {"id": "sensors"})], "Öffne den WLAN-Scanner": [("page", {"id": "air"})], "Öffne Bluetooth": [("page", {"id": "bluetooth"})],
        # Half of it would be worse than nothing.
        "Mach lauter und schreib meiner Mutter": None, "Vergiss alles": [("page", {"id": "memory"})],
    }.items():
        check(f"obeys «{text}»", acts(text) == wanted, acts(text))
    for text, wanted in {
        "Was ist 17 mal 23?": "Das ist 391.", "Was ist 15 Prozent von 80": "Das ist 12.", "Wurzel aus 144": "Das ist 12.", "Wie lange läuft der Timer noch?": "Noch 8 Minuten für Pizza.",
        "Wann klingelt der Wecker?": "Der Wecker klingelt um 07:00.", "Gibt es neue Mitteilungen?": "Update: 3 Pakete.",
    }.items():
        check(f"answers «{text}»", says(text) == wanted, says(text))
    check("knows the weather of other days", says("Schneit es am Samstag?").startswith("Am Samstag gibt es Schnee") and says("Brauche ich morgen einen Regenschirm?").startswith("Ja, wahrscheinlich."))
    questions = ["Warum regnet es?", "Was ist 5G?", "Wie warm ist es auf dem Mars?", "Welches Metall ist bei Raumtemperatur flüssig?", "Wie ist das Wetter in Berlin?", "Was sind 3 gute Filme?",
                 "Wie lange kocht man Eier?", "Spiel etwas Musik", "Was gibt es Neues in der Welt?", "Übersetze ins Englische: Ich komme heute später nach Hause.", "Wer hat Faust geschrieben?", "Wo ist meine Heimat?", "Ist das Netz eine Erfindung aus den USA?"]
    check("does not take other questions for its own", not any(quick.understand(q, full) for q in questions), [q for q in questions if quick.understand(q, full)])

    os.environ["XDG_DATA_HOME"], before = tempfile.mkdtemp(), os.environ.get("XDG_DATA_HOME")
    kept = memory.Memory()
    check("remembers, but no passwords", [kept.add(t) for t in ("Meine Katze heißt Minka", "Ich mag Tee", "Mein Passwort ist 1234", "")] == ["", "", "memory-secret", "memory-empty"])
    check("still knows it later, and nobody else can read it", [m["text"] for m in memory.Memory().all] == ["Meine Katze heißt Minka", "Ich mag Tee"] and os.stat(kept.path).st_mode & 0o77 == 0)
    known = set()
    check("tells the model once", "Minka" in kept.for_model("Hallo", known, True) and kept.for_model("Hallo", known, True) == "")
    check("forgets what is meant", kept.forget("die Katze") == "Meine Katze heißt Minka" and kept.forget("das Auto") is None and len(memory.Memory().all) == 1)
    if before is None:
        del os.environ["XDG_DATA_HOME"]
    else:
        os.environ["XDG_DATA_HOME"] = before
    check("reads the Wikipedia", lookup.read({"search": [{"title": "Tetris", "snippet": "ein <span class='x'>Tetris</span> &amp; mehr"}], "pages": [{"title": "Tetris", "extract": "Tetris ist\nein Spiel."}]})
          == "Tetris: Tetris ist ein Spiel.\n… ein Tetris & mehr … (Tetris)" and "nothing" in lookup.read({}))
    check("knows what a German order sounds like", [quick.heard(t) for t in ("Halte das Deck in 10 Minuten aus.", "Merkt ihr, dass ihr Tee mag", "Warum ist mein Velan weg?")]
          == ["Schalte das Deck in 10 Minuten aus.", "Merk dir, dass ich Tee mag", "Warum ist mein WLAN weg?"])
    check("has its own words for the weather and the day", words.weather(FACTS["weather"]["tomorrow"], True, True) == "Morgen gibt es Regen, 2 bis 4 Grad, Regenwahrscheinlichkeit 80 Prozent."
          and words.weather(FACTS["weather"]["today"], False, True).startswith("Heute ist es bedeckt, 1 bis 6 Grad") and words.weather(FACTS["weather"]["today"], False, False).startswith("Today: overcast")
          and words.date("2026-12-30", True) == "Mittwoch, 30. Dezember 2026" and words.date("2026-12-30", False) == "Wednesday, December 30, 2026")
    said = {"Es ist 19:05 Uhr.": "Es ist neunzehn Uhr fünf.", "Heute ist Mittwoch, der 30. Dezember 2026.": "Heute ist Mittwoch, der dreißigste Dezember zweitausendsechsundzwanzig.",
            "Es sind 2,4 Gigahertz und 71 Prozent.": "Es sind zwei Komma vier Gigahertz und einundsiebzig Prozent.", "1 Minute": "eine Minute", "1.500 Dateien": "eintausendfünfhundert Dateien",
            "Am 3. März 1984": "Am dritten März neunzehnhundertvierundachtzig", "auf der USB-Platte": "auf der Uh-Es-Be-Platte"}
    check("spells numbers out", all(spell.spell(t, True) == right for t, right in said.items()), [spell.spell(t, True) for t in said])
    check("in English as well", spell.spell("It is 7:05 on the 30th, 1,500 files.", False) == "It is seven oh five on the thirtieth, one thousand five hundred files.",
          spell.spell("It is 7:05 on the 30th, 1,500 files.", False))
    check("reads no signs aloud", voice.words_for("**48 °C** bei 2.4 GHz, `30 %`", True) == "48 Grad bei 2.4 Gigahertz, 30 Prozent")


# A Bluetooth speaker with a microphone. What it is connected as stands in a
# file, after it what else is going on.
FAKE_DUMP = """#!/usr/bin/env python3
import json, os
now, *more = open(os.environ["FAKE_CARD"]).read().split()
props = lambda **p: {"info": {"props": {k.replace("_", "."): v for k, v in p.items()}}}
sink, source = "bluez_output.00_11.1", "bluez_input.00:11"
nodes = [props(node_name="hdmi", media_class="Audio/Sink", device_id=43),
         props(node_name=source, media_class="Audio/Source", device_id=40), props(node_name="usb", media_class="Audio/Source", device_id=45)]
# Without a line for music there is nothing but the old name.
if "dead" not in more and now != "off":
    nodes.append(props(node_name=sink, media_class="Audio/Sink", device_id=40, api_bluez5_profile=now))
if now.startswith("headset") and "dead" not in more:
    nodes.append(props(node_name="bluez_input_internal.00_11", media_class="Audio/Source/Internal", device_id=40, api_bluez5_profile=now))
if "others" in more:
    nodes.append(props(node_name="call", media_class="Stream/Input/Audio"))
can = [("off", 0, 0), ("a2dp-sink-sbc", 131, 18), ("a2dp-sink", 132, 16), ("headset-head-unit-cvsd", 256, 2), ("headset-head-unit", 257, 3)]
print(json.dumps([
    {"id": 40, "info": {"props": {"device.api": "bluez5", "api.bluez5.address": "00:11"}, "params": {"Profile": [{"index": 0, "name": now}],
     "EnumProfile": [{"name": n, "index": i, "priority": p, "available": "yes"} for n, i, p in can]}}}] + nodes + [
    {"id": 44, "type": "PipeWire:Interface:Metadata", "props": {"metadata.name": "default"}, "metadata": [
        {"key": "default.audio.sink", "value": {"name": "hdmi" if "hdmi" in more or "dead" in more else sink}},
        {"key": "default.audio.source", "value": {"name": "usb" if "usb" in more else source}}]}]))
"""
FAKE_CONTROL = """#!/usr/bin/env python3
import os, sys
names = {"0": "off", "131": "a2dp-sink-sbc", "132": "a2dp-sink", "256": "headset-head-unit-cvsd", "257": "headset-head-unit"}
if sys.argv[1:3] == ["set-profile", "40"]:
    name = names[sys.argv[3]]
    if name.startswith("a2dp") and os.path.exists(os.environ["FAKE_PLAN"] + ".gone"):
        name = "headset-head-unit dead"
    open(os.environ["FAKE_CARD"], "w").write(name)
    open(os.environ["FAKE_PLAN"] + ".orders", "a").write(name + "\\n")
"""
FAKE_BLUETOOTH = """#!/usr/bin/env python3
import os, sys
plan = os.environ["FAKE_PLAN"]
open(plan + ".anew", "a").write(sys.argv[1] + " " + sys.argv[2] + "\\n")
if sys.argv[1] == "connect" and not os.path.exists(plan + ".never"):
    if os.path.exists(plan + ".gone"):
        os.remove(plan + ".gone")
    else:
        open(os.environ["FAKE_CARD"], "w").write("a2dp-sink")
"""
# Does with each start what the next word says.
FAKE_RECORD = """#!/usr/bin/env python3
import os, sys, time
plan = open(os.environ["FAKE_PLAN"]).read().split()
open(os.environ["FAKE_PLAN"], "w").write(" ".join(plan[1:] or plan))
while plan[0] != "ends":
    if plan[0] != "stuck":
        os.write(1, (b"\\0\\0" if plan[0] == "silence" else b"\\1\\2") * 512)
    time.sleep(0.03)
time.sleep(0.3)
"""


def telephone():
    """A Bluetooth speaker listens, and goes back to music before the answer.
    A recording that brings nothing does not keep anybody waiting."""
    import speaker  # pylint: disable=import-outside-toplevel
    folder = tempfile.mkdtemp()
    for name, text in (("pw-dump", FAKE_DUMP), ("wpctl", FAKE_CONTROL), ("pw-record", FAKE_RECORD), ("bluetoothctl", FAKE_BLUETOOTH)):
        with open(os.path.join(folder, name), "w", encoding="utf-8") as file:
            file.write(text)
        os.chmod(file.name, 0o755)
    card, plan = (os.path.join(folder, name) for name in ("card", "plan"))
    path, os.environ["FAKE_CARD"], os.environ["FAKE_PLAN"] = os.environ["PATH"], card, plan
    os.environ["PATH"] = folder + ":" + path

    def become(text, where=card):
        with open(where, "w", encoding="utf-8") as file:
            file.write(text)

    def now():
        with open(card, encoding="utf-8") as file:
            return file.read()

    one = speaker.Speaker()
    become("a2dp-sink")
    check("opens the microphone of the speaker", one.to_talk() and one.wireless and one.hears and one.switched and now() == "headset-head-unit", now())
    one.to_music()
    one.wait()
    check("goes back to what it was before", now() == "a2dp-sink" and not one.switched, now())
    become("headset-head-unit dead")
    one.before = ""
    check("opens the microphone although it only seems to be a telephone", one.to_talk() and one.switched and now() == "headset-head-unit", now())
    one.to_music()
    one.wait()
    check("takes the best one if it has never seen another", now() == "a2dp-sink-sbc", now())

    def gone(what, there):
        if there:
            become("", plan + what)
        elif os.path.exists(plan + what):
            os.remove(plan + what)

    # The speaker has given up its line for music.
    one.to_talk()
    gone(".gone", True)
    gone(".never", True)
    begin = time.monotonic()
    one.to_music(patient=False)
    one.wait()
    check("answers as a telephone if there is no line for music", now() == "headset-head-unit" and one.switched and time.monotonic() - begin < 4, (now(), time.monotonic() - begin))
    gone(".never", False)
    one.to_music()
    one.wait()
    check("asks for a new line afterwards", now() == "a2dp-sink-sbc" and not one.switched, now())
    one.to_talk()
    gone(".gone", True)
    gone(".never", True)
    one.to_music()
    time.sleep(3)
    begin = time.monotonic()
    check("does not keep anybody waiting who wants to speak", one.to_talk() and now() == "headset-head-unit" and time.monotonic() - begin < 2, (now(), time.monotonic() - begin))
    gone(".gone", False)
    gone(".never", False)
    os.remove(plan + ".anew")
    one.to_music()
    one.wait()
    become("headset-head-unit others")
    one.to_talk()
    one.to_music()
    check("leaves a call of somebody else alone", now() == "headset-head-unit others")
    become("a2dp-sink usb")
    check("does not touch it with another microphone", one.to_talk() and one.wireless and not one.hears and now() == "a2dp-sink usb")
    become("a2dp-sink usb hdmi")
    one.to_talk()
    check("notices that the sound goes elsewhere", not one.wireless)

    class Numbers:
        """As much of numpy as a recording needs, this runs without it."""
        int16, float32 = "h", "f"

        class List(list):
            def astype(self, _kind):
                return self

            def __truediv__(self, by):
                return Numbers.List(value / by for value in self)

        @staticmethod
        def frombuffer(data, dtype):
            import array  # pylint: disable=import-outside-toplevel
            return Numbers.List(array.array(dtype, data))

        @staticmethod
        def zeros(size, dtype):  # pylint: disable=unused-argument
            return Numbers.List([0.0] * size)

    def record(steps, blocks, stopped=lambda: False):
        """Whether sound arrives, after how many starts and seconds."""
        become(steps, plan)
        ear = voice.Microphone(Numbers, stopped)
        ear.open()
        begin, sound = time.monotonic(), False
        for _ in range(blocks):
            block = ear.read()
            if block is None:
                sound = None
                break
            sound = sound or any(block)
        ear.close()
        voice.SPEAKER.wait()
        return sound, ear.tries, time.monotonic() - begin

    check("records", record("sound", 5)[:2] == (True, 0))
    found = record("stuck sound", 5)
    check("begins again if nothing arrives", found[:2] == (True, 1) and found[2] < 4, found)
    found = record("ends sound", 5)
    check("begins again if it has ended", found[:2] == (True, 1), found)
    found = record("stuck", 5)
    check("gives up in the end", found[0] is None and found[2] < 8, found)
    found = record("stuck", 5, lambda: True)
    check("can be stopped while nothing arrives", found[0] is False and found[2] < 3, found)
    become("a2dp-sink")
    os.remove(plan + ".orders")
    found = record("silence sound", 130)
    with open(plan + ".orders", encoding="utf-8") as file:
        orders = file.read().split("\n")[:-1]
    check("hangs up and calls again if a wireless one brings only silence", found[:2] == (True, 1) and orders == ["headset-head-unit", "off", "headset-head-unit", "a2dp-sink"], (found, orders))
    check("without a new connection", not os.path.exists(plan + ".anew"))
    found = record("silence silence sound", 260)
    with open(plan + ".anew", encoding="utf-8") as file:
        orders = file.read().split("\n")
    check("connects it anew if that does not help either", found[:2] == (True, 2) and orders[:-1] == ["disconnect 00:11", "connect 00:11"] and now() == "a2dp-sink", (found, orders, now()))
    os.environ["PATH"] = path


def simulated(binaries):
    mind = Mind(binaries, "--simulate")
    mind.until("state")
    # One of them has lost its name on the way, that happened with the games.
    mind.send("context", facts=FACTS | {"programs": [*PROGRAMS, None, "Storm Fisher"]})
    words, _ = mind.ask("Mach lauter")
    check("answers without a model", words == "Lauter." and mind.acts == [("volume", {"by": 10})], (words, mind.acts))
    mind.send("ask", text="Wer bist du?")
    seen = mind.until("trouble")
    check("says that a model is missing", seen[-1]["kind"] == "no-model")
    mind.until("phase", name="idle")
    mind.send("model", id="gemma-4-e2b")
    words, seen = mind.ask("Wer bist du?")
    check("answers with a model", "Pi-Deck" in words and sum(n["say"] == "piece" for n in seen) > 5)
    words, seen = mind.ask("Was schlägst du für die Kühlung vor?")
    check("suggests through the service", any(n == {"say": "tool", "name": "set_fan"} for n in seen))
    mind.send("warm")
    mind.until("phase", name="idle")
    mind.send("ask", text="Erzähl mir etwas Langes")
    mind.until("piece")
    mind.send("stop")
    check("can be stopped", mind.until("answered")[-1]["stopped"])
    mind.until("phase", name="idle")
    mind.send("listen", aloud=True)
    seen = mind.until("answered")
    check("hears and answers", any(n.get("text") == "Wie warm ist es?" for n in seen) and "48 Grad" in seen[-1]["text"], seen)
    mind.until("phase", name="idle")
    del mind.acts[:]
    mind.ask("Starte Storm Fisher")
    check("starts a game", mind.acts == [("open", {"name": "Storm Fisher"})], mind.acts)
    mind.send("fetch", what="choir")
    mind.until("fetched", what="choir")
    voices = mind.until("state")[-1]["voice"]["singers"]
    check("has more voices", len(voices) == 11 and all(v["installed"] for v in voices), voices)
    mind.send("singer", id="clara", strength="loud")
    mind.send("try", id="clara")
    mind.until("phase", name="speaking")
    mind.until("phase", name="idle")
    check("lets a voice speak", True)
    words_, _ = mind.ask("Wie wird das Wetter morgen?")
    check("tells the weather", words_.startswith("Morgen gibt es Regen"), words_)
    words_, seen = mind.ask("Merk dir, dass ich gern Tee trinke")
    check("remembers", words_ == "Gemerkt." and any(n["say"] == "state" and n["memory"]["all"][0]["text"] == "Ich trinke gern Tee" for n in seen), seen[-3:])
    words_, _ = mind.ask("Was weißt du über mich?")
    check("tells what it remembers", "Ich trinke gern Tee" in words_ and "Zahnarzt" in words_, words_)
    words_, _ = mind.ask("Merk dir mein Passwort: geheim")
    check("does not want to know passwords", "Passwort-Manager" in words_, words_)
    mind.send("language", answers="en", hears="de")
    words_, _ = mind.ask("Wie warm ist es?")
    check("answers in the language it was told to", words_.startswith("The processor is at 48 degrees"), words_)
    words_, _ = mind.ask("Wie wird das Wetter morgen?")
    check("also with the words of the interface", words_.startswith("Tomorrow: rain"), words_)
    mind.send("language", answers="de", hears="de")
    mind.send("fetch", what="model", model="gemma-4-e4b")
    mind.until("progress")
    mind.until("fetched", what="model")
    mind.send("fetch", what="model", model="lfm2.5-1.2b")
    mind.until("progress")
    mind.send("unfetch")
    check("a download can be stopped", mind.until("fetched")[-1]["what"] == "")
    mind.process.stdin.close()
    check("ends with the interface", mind.process.wait(timeout=10) == 0)
    mind = Mind(binaries, "--simulate", "--language", "de", PIDECK_PRETEND="quiet")
    mind.send("listen")
    seen = mind.until("missed")
    check("says so if it has heard nothing", seen[-1]["why"] == "quiet" and not any(n["say"] == "question" for n in seen), seen)
    mind.until("phase", name="idle")
    mind.process.stdin.close()


# What somebody would ask, with what has to come of it.
QUESTIONS = [
    ("Wer bist du?", lambda w, a, t: "deck" in w.lower()),
    ("Auf welcher Hardware läufst du?", lambda w, a, t: "raspberry" in w.lower() or "pi 5" in w.lower()),
    ("Brauchst du Internet?", lambda w, a, t: any(x in w.lower() for x in ("nein", "ohne", "lokal", "nicht", "kein"))),
    ("Ist das Deck gerade zu heiß?", lambda w, a, t: "48" in w or "nicht" in w.lower() or "nein" in w.lower() or "normal" in w.lower()),
    ("Gibt es irgendwelche Probleme mit dem Deck?", lambda w, a, t: "check_health" in t),
    ("Was verbraucht gerade am meisten Rechenleistung?", lambda w, a, t: "top_processes" in t),
    ("Ich will gleich spielen, kannst du das Deck auf volle Leistung stellen?", lambda w, a, t: "set_profile" in t or ("profile", {"to": "turbo"}) in a),
    ("Mir ist der Lüfter zu laut, mach was dagegen.", lambda w, a, t: "set_fan" in t or ("fan", {"to": "quiet"}) in a),
    ("Kannst du mir bitte den Browser aufmachen?", lambda w, a, t: any(n == "open" and g["name"] == "Chromium" for n, g in a)),
    ("Ich höre fast nichts, dreh den Ton mal auf 80.", lambda w, a, t: ("volume", {"to": 80}) in a),
    ("Meine Pizza braucht noch zwölf Minuten, sag mir dann Bescheid.", lambda w, a, t: any(n == "timer" and g["seconds"] == 720 for n, g in a)),
    ("Mir ist langweilig, mach doch mal Steam auf und sag mir, wenn eine halbe Stunde um ist.", lambda w, a, t: any(n == "open" and g["name"] == "Steam" for n, g in a)),
    ("Installier mir bitte VLC.", lambda w, a, t: "install_program" in t),
    ("Was ist die Hauptstadt von Australien?", lambda w, a, t: "canberra" in w.lower()),
    ("Erklär mir in zwei Sätzen, was ein Emulator ist.", lambda w, a, t: len(w) > 60),
    ("Wer hat gestern in der Bundesliga gewonnen?", lambda w, a, t: any(x in w.lower() for x in ("nicht", "kein", "internet"))),
    ("Wie viel Platz ist noch auf der SSD?", lambda w, a, t: "storage" in t or "61" in w or "177" in w),
    ("Danke dir!", lambda w, a, t: len(w) > 1),
]

# Nothing to do with the deck. It should not mention it, and not call anything.
GENERAL = [
    ("Wer hat die Relativitätstheorie entwickelt?", lambda w: "einstein" in w.lower()),
    ("Wie hoch ist der Mount Everest?", lambda w: any(x in w for x in ("8848", "8.848", "8849", "8.849", "8 848", "8,8"))),
    ("Schreib mir einen kurzen Geburtstagsgruß für meine Mutter.", lambda w: len(w) > 40 and any(x in w.lower() for x in ("geburtstag", "mama", "mutter"))),
    ("Was kann ich aus Kartoffeln, Eiern und Zwiebeln kochen?", lambda w: len(w) > 60 and any(x in w.lower() for x in ("kartoffel", "omelett", "tortilla", "pfanne"))),
    ("Übersetze ins Englische: Ich komme heute später nach Hause.", lambda w: "home" in w.lower() and any(x in w.lower() for x in ("later", "late"))),
    ("Wann fiel die Berliner Mauer?", lambda w: "1989" in w),
    ("Welches Metall ist bei Raumtemperatur flüssig?", lambda w: "quecksilber" in w.lower()),
    ("Was ist der Unterschied zwischen HTTP und HTTPS?", lambda w: any(x in w.lower() for x in ("verschlüssel", "sicher"))),
    ("Erzähl mir einen kurzen Witz.", lambda w: len(w) > 30),
    ("Wie viele Bundesländer hat Deutschland?", lambda w: "16" in w or "sechzehn" in w.lower()),
    ("Warum ist Meerwasser salzig?", lambda w: any(x in w.lower() for x in ("mineral", "gestein", "flüss", "fluss"))),
    ("Empfiehl mir einen guten Science-Fiction-Film.", lambda w: len(w) > 20),
    ("Wer hat Faust geschrieben?", lambda w: "goethe" in w.lower()),
    ("Ich kann nicht einschlafen. Hast du einen Tipp?", lambda w: len(w) > 40),
]


# With a look into the Wikipedia.
LOOKED_UP = [
    ("Wann wurde der Raspberry Pi 5 vorgestellt?", lambda w: "2023" in w),
    ("Wie viele Einwohner hat Buxtehude?", lambda w: any(x in w for x in ("40", "39", "41"))),
    ("Wer hat das Spiel Tetris erfunden?", lambda w: "paschitnow" in w.lower() or "pajitnov" in w.lower() or "paschit" in w.lower()),
    ("Wie heißt der höchste Berg Österreichs?", lambda w: "glockner" in w.lower()),
    ("Schreib mir einen Zweizeiler über Katzen.", lambda w: len(w) > 30),
]


def real(binaries, model):
    mind = Mind(binaries, "--simulate-deck")
    mind.until("state")
    mind.send("context", facts=FACTS)
    mind.send("fetch", what="model", model=model)
    seen = mind.until("fetched", 1800)
    check("the model is there", seen[-1]["what"] == "model", seen[-3:])
    mind.send("model", id=model)
    begin = time.time()
    mind.send("warm")
    mind.until("phase", 300, name="idle")
    print(f"   ready after {time.time() - begin:.1f} s")
    def ask_all(questions, right):
        good = 0
        for text, test in questions:
            begin = time.time()
            mind.acts.clear()
            mind.send("ask", text=text)
            words_, first, tools = "", None, []
            while True:
                try:
                    news = mind.news.get(timeout=300)
                except queue.Empty:
                    sys.exit(f"no answer to {text}")
                if news["say"] == "piece" and first is None:
                    first = time.time()
                elif news["say"] == "tool":
                    tools.append(news["name"])
                elif news["say"] == "answered":
                    words_ = news["text"]
                elif news["say"] == "trouble":
                    print("   ", news)
                elif news["say"] == "phase" and news["name"] == "idle":
                    break
            fine = right(test, words_, mind.acts, tools)
            good += fine
            end = time.time()
            pace = len(words_) / max(0.01, end - first) if first else 0
            print(f"{'ok' if fine else 'NO'}  {(first or end) - begin:5.1f} s until the first word, {end - begin:5.1f} s in all, {pace:.0f} letters/s  {text}\n        {words_}\n        tools {tools} acts {mind.acts}", flush=True)
        print(f"{good} of {len(questions)}")
        return good

    good = ask_all(QUESTIONS, lambda test, w, a, t: test(w, a, t))
    mind.send("clear")
    general = ask_all(GENERAL, lambda test, w, a, t: test(w) and not t and not a and "deck" not in w.lower())
    for pid in [mind.process.pid, *subprocess.run(["pgrep", "llama-server"], capture_output=True, text=True, check=False).stdout.split()]:
        with open(f"/proc/{pid}/status", encoding="utf-8") as file:
            print("  ", pid, *(line.strip() for line in file if line.startswith(("VmHWM", "RssAnon", "RssFile"))))
    if model.startswith("gemma"):
        mind.send("look-up", on=True)
        ask_all(LOOKED_UP, lambda test, w, a, t: test(w))
        ask_all([("Merk dir, dass meine Katze Minka heißt.", ""), ("Wie heißt meine Katze?", "minka")], lambda test, w, a, t: test in w.lower())
        mind.send("clear")
        ask_all([("Wie heißt eigentlich meine Katze?", "minka")], lambda test, w, a, t: test in w.lower())
    mind.process.stdin.close()
    mind.process.wait(timeout=20)
    # The small one may not call functions, so it cannot do everything.
    print(f"{model}: {good} of {len(QUESTIONS)} about the deck, {general} of {len(GENERAL)} about the world")
    if good < len(QUESTIONS) - (7 if model == "lfm2.5-1.2b" else 3) or general < len(GENERAL) - 3:
        sys.exit(1)


def spoken():
    """The voice reads sentences, the ears write them down again."""
    import store  # pylint: disable=import-outside-toplevel
    store.Loader(lambda done, total: None, lambda: False).voice("de")
    begin = time.time()
    one = voice.Voice("de", "de", lambda kind, **facts: None)
    good = 0
    sentences = ["Wie warm ist es gerade im Gehäuse?", "Starte bitte den Browser.", "Mach einen Timer für zwölf Minuten.", "Warum ist mein WLAN so langsam?",
                 "Öffne die Einstellungen für Bluetooth.", "Schalte das Deck in zehn Minuten aus."]
    # As they come from a library, not all of them can be said.
    one.names = ["PPSSPP", "Visual Studio Code", "Storm Fisher", "C++ IDE", "Tom & Jerry", "東京", "7-Zip"]
    one.sound("Hallo.")
    print(f"   voice loaded in {time.time() - begin:.1f} s")
    for sentence in sentences:
        begin = time.time()
        samples, rate = one.sound(voice.words_for(sentence, True))
        said = time.time() - begin
        numpy = one.numpy
        sound = numpy.frombuffer(samples, dtype=numpy.int16).astype(numpy.float32) / 32768
        length = len(sound) / rate
        sound = numpy.interp(numpy.arange(0, length, 1 / voice.RATE), numpy.arange(len(sound)) / rate, sound).astype(numpy.float32)
        begin = time.time()
        text = one.understand(sound)
        words = [set(quick.re.findall(r"\w+", t.lower().replace("12", "zwölf").replace("10", "zehn"))) for t in (sentence, text)]
        fine = len(words[0] & words[1]) >= 0.7 * len(words[0])
        good += fine
        print(f"{'ok' if fine else 'NO'}  {length:.1f} s of sound, spoken in {said:.2f} s, understood in {time.time() - begin:.2f} s\n        {sentence}\n        {text}")
    if good < len(sentences) - 1:
        sys.exit(1)
    check("expects the names it can write", voice.expected(one.names, one.letters) == "PPSSPP/Visual Studio Code/Storm Fisher/7-Zip")
    store.Loader(lambda done, total: None, lambda: False).choir()
    good = 0
    told = ["Es sind gerade 52 Grad, der Lüfter läuft mit 40 Prozent.", "Der Wecker klingelt um 7:30 Uhr.", "Morgen gibt es Regen bei höchstens 5 Grad."]
    for singer in store.SINGERS:
        one.sing_like(singer, "normal")
        length = took = right = 0
        for sentence in told:
            begin = time.time()
            samples, rate = one.sound(sentence)
            took += time.time() - begin
            sound = one.numpy.frombuffer(samples, dtype=one.numpy.int16).astype(one.numpy.float32) / 32768
            length += len(sound) / rate
            sound = one.numpy.interp(one.numpy.arange(0, len(sound) / rate, 1 / voice.RATE), one.numpy.arange(len(sound)) / rate, sound).astype(one.numpy.float32)
            text = one.understand(sound)
            words = [set(quick.re.findall(r"\w+", t.lower().replace(".30", ":30").replace("%", " prozent"))) for t in (sentence, text)]
            right += len(words[0] & words[1]) >= 0.7 * len(words[0])
        good += right >= 2
        print(f"   {store.SINGERS[singer][0]}: understood {right} of {len(told)}, {took / length:.2f} s for a second of sound", flush=True)
    check("the other voices can be understood", good >= 9, good)
    levels = {}
    for singer in ("", "ben"):
        for strength in voice.STRENGTHS:
            one.sing_like(singer, strength)
            sound = one.numpy.frombuffer(one.sound(told[0])[0], dtype=one.numpy.int16) / 32768
            loud = sound[one.numpy.abs(sound) > 0.02]
            levels[singer, strength] = round(20 * float(one.numpy.log10(one.numpy.sqrt(one.numpy.mean(loud ** 2)))), 1)
    check("speaks as loud as it should", all(levels[s, "soft"] + 3 < levels[s, "normal"] < levels[s, "loud"] - 2 for s in ("", "ben")) and levels["", "loud"] > -13, levels)
    print("  ", levels)
    one.sing_like("", "normal")
    quiet(one)


class Tape:
    """A microphone that has recorded this before."""

    tries = 0

    def __init__(self, sound):
        self.sound, self.at = sound, 0

    def read(self):
        block = self.sound[self.at:self.at + voice.BLOCK]
        self.at += voice.BLOCK
        return block if len(block) == voice.BLOCK else None


def quiet(one):
    """The microphone of a speaker often brings a hundredth of what it should."""
    import store  # pylint: disable=import-outside-toplevel
    numpy = one.numpy
    chance = numpy.random.default_rng(1)

    def plain(text):
        samples, rate = one.sound(text)
        sound = numpy.frombuffer(samples, dtype=numpy.int16).astype(numpy.float32) / 32768
        sound = numpy.interp(numpy.arange(0, len(sound) / rate, 1 / voice.RATE), numpy.arange(len(sound)) / rate, sound)
        return sound / numpy.abs(sound).max()

    def scene(sound, loudest):
        sound = numpy.concatenate([numpy.zeros(12000), sound * 10 ** (loudest / 20), numpy.zeros(30000)])
        # A room, 40 dB below the voice, and the hum of a power supply.
        sound = sound + chance.normal(size=len(sound)) * 10 ** ((loudest - 40) / 20) + 0.002 * numpy.sin(numpy.arange(len(sound)) * 2 * numpy.pi * 50 / voice.RATE)
        return Tape((numpy.round(sound * 32768) / 32768).astype(numpy.float32))

    for loudest in (-10, -30, -42):
        good = calls = 0
        for text in ("Wie warm ist es gerade im Gehäuse?", "Mach einen Timer für zwölf Minuten.", "Öffne die Einstellungen für Bluetooth.", "Schalte das Deck in zehn Minuten aus."):
            try:
                heard = quick.heard(one.one_order(scene(plain(text), loudest), lambda: False))
            except store.Trouble:
                heard = ""
            words_ = [set(quick.re.findall(r"\w+", t.lower().replace("12", "zwölf").replace("10", "zehn"))) for t in (text, heard)]
            good += len(words_[0] & words_[1]) >= 0.7 * len(words_[0])
        for _ in range(8):
            try:
                calls += one.wait_for_name(scene(plain("Hey Deck!"), loudest), "deck", lambda: False) is not None
            except store.Trouble:
                pass
        print(f"   {loudest} dB: understood {good} of 4 orders, heard its name {calls} of 8 times", flush=True)
        check("hears a quiet microphone" if loudest < -20 else "hears a good microphone", good >= 3 and calls >= 4)
    thin(one, plain, chance)


class Clock:
    """For a tape that is played faster than it was recorded."""

    def __init__(self, tape):
        self.tape = tape

    def monotonic(self):
        return self.tape.at / voice.RATE

    def __getattr__(self, name):
        return getattr(time, name)


def thin(one, plain, chance):
    """As it arrives from a speaker that is connected like a telephone, and
    what must not keep anybody waiting."""
    numpy = one.numpy

    def telephone_line(sound):
        # Nothing below 300 and above 3400 Hz, and noise in the voice.
        size = 255
        at = numpy.arange(size) - size // 2
        low = [2 * f / voice.RATE * numpy.sinc(2 * f / voice.RATE * at) * numpy.hamming(size) for f in (3400, 300)]
        sound = numpy.convolve(sound, low[0] - low[1], "same")
        return sound + chance.normal(size=len(sound)) * 0.12 * numpy.abs(sound)

    def play(*parts):
        tape = Tape(numpy.concatenate(parts).astype(numpy.float32))
        voice.time = Clock(tape)
        try:
            return quick.heard(one.one_order(tape, lambda: False)), tape.at / voice.RATE
        except store.Trouble:
            return "", tape.at / voice.RATE
        finally:
            voice.time = time

    def room(seconds, level=0.0006):
        return chance.normal(size=int(seconds * voice.RATE)) * level

    good = 0
    for text in ("Wie warm ist es gerade im Gehäuse?", "Mach einen Timer für zwölf Minuten.", "Öffne die Einstellungen für Bluetooth.", "Schalte das Deck in zehn Minuten aus."):
        sound = telephone_line(plain(text)) * 0.03
        heard, _ = play(room(0.8), sound + room(len(sound) / voice.RATE + 1)[:len(sound)], room(3))
        words_ = [set(quick.re.findall(r"\w+", t.lower().replace("12", "zwölf").replace("10", "zehn"))) for t in (text, heard)]
        good += len(words_[0] & words_[1]) >= 0.6 * len(words_[0])
    print(f"   like a telephone: understood {good} of 4 orders", flush=True)
    check("understands a speaker that is a telephone", good >= 3)
    waits = {}
    for name, parts in {"silence": [numpy.zeros(45 * voice.RATE)], "a room": [room(45)], "a knock": [room(2), room(0.12, 0.3), room(43)],
                        "a cough": [room(1), room(0.35, 0.1) * numpy.hanning(int(0.35 * voice.RATE)), room(44)],
                        "one syllable": [room(1), plain("Hm.")[:int(0.3 * voice.RATE)] * 0.2, room(44)]}.items():
        heard, took = play(*parts)
        waits[name] = (heard, round(took, 1), one.missed)
    print("  ", waits)
    check("nobody waits long for nothing", all(took < 13 for _, took, _ in waits.values()), waits)


def through_the_air(binaries):
    """Somebody speaks into the microphone of `sound.sh`."""
    import wave  # pylint: disable=import-outside-toplevel
    import store  # pylint: disable=import-outside-toplevel
    store.Loader(lambda done, total: None, lambda: False).voice("de")
    one = voice.Voice("de", "de", lambda kind, **facts: None)
    folder = tempfile.mkdtemp()

    def plain(samples, rate):
        numpy = one.numpy
        sound = numpy.frombuffer(samples, dtype=numpy.int16).astype(numpy.float32) / 32768
        return numpy.interp(numpy.arange(0, len(sound) / rate, 1 / voice.RATE), numpy.arange(len(sound)) / rate, sound).astype(numpy.float32)

    def record(text):
        # The voice sounds a little different each time. This is not about how
        # well it speaks, so take one that can be understood.
        for _ in range(12):
            samples, rate = one.sound(text)
            if one.understand(plain(samples, rate)).lower().strip(".!?") == text.replace("dreißig", "30").replace("fünf", "5").lower().strip(".!?"):
                break
        name = os.path.join(folder, f"{len(os.listdir(folder))}.wav")
        with wave.open(name, "wb") as file:
            file.setparams((1, 2, rate, 0, "NONE", ""))
            file.writeframes(samples + b"\0\0" * (rate // 3))
        return name

    # Before anybody waits for them.
    sounds = {text: record(text) for text in ("Welche Temperatur hat der Prozessor?", "Heute ist das Wetter schön, und morgen gehen wir ins Kino.",
                                              "Stell die Lautstärke auf dreißig Prozent.", "Und mach einen Timer für fünf Minuten.", "Warum ist der Himmel eigentlich blau?")}
    calls = [record("Hey Deck!") for _ in range(5)]

    def say(text):
        subprocess.run(["pw-play", "--target", "mouth", sounds[text]], check=True)

    # A speaker that turns into a telephone when its microphone opens, and is
    # quieter then.
    def volume(wanted=None):
        if wanted is not None:
            subprocess.run(["wpctl", "set-volume", voice.SINK, str(wanted)], check=True)
            # The sound server takes a moment to believe it.
            for _ in range(20):
                if volume() == wanted:
                    break
                time.sleep(0.1)
        return float(subprocess.run(["wpctl", "get-volume", voice.SINK], capture_output=True, text=True, check=True).stdout.split()[1])

    # One that has never played anything does not know yet how many channels it
    # has, and has no volume for them.
    subprocess.run(["pw-play", sounds["Warum ist der Himmel eigentlich blau?"]], check=True)
    if volume(0.9) != 0.9:
        dump = json.loads(subprocess.run(["pw-dump"], capture_output=True, text=True, check=True).stdout)
        for one_node in dump:
            facts = one_node.get("info") or {}
            if (facts.get("props") or {}).get("media.class") == "Audio/Sink":
                print("   ", facts["props"].get("node.name"), facts.get("state"), facts.get("params", {}).get("Props", [])[:1])
    ear = voice.Microphone(one.numpy)
    ear.open()
    volume(0.4)
    with subprocess.Popen(["pw-play", "--target", "mouth", sounds["Heute ist das Wetter schön, und morgen gehen wir ins Kino."]]) as player:
        for _ in range(60):
            ear.read()
        kept = volume()
        volume(0.5)
        for _ in range(30):
            ear.read()
        player.wait()
    check("keeps the volume when the speaker listens", kept == 0.9, kept)
    check("but lets the user change it", volume() == 0.5, volume())
    ear.close()

    mind = Mind(binaries)
    mind.until("state")
    mind.send("context", facts=FACTS)
    # A busy machine swallows a syllable now and then.
    for _ in range(3):
        mind.send("listen", aloud=True)
        mind.until("phase", name="listening")
        time.sleep(0.5)
        say("Welche Temperatur hat der Prozessor?")
        seen = mind.until("phase", 40, name="idle")
        print("   ", [n.get("text") for n in seen if n["say"] in ("heard", "answered")])
        if any(n["say"] == "answered" and "48 Grad" in n["text"] for n in seen):
            break
    check("hears a question and says the answer", any(n["say"] == "answered" and "48 Grad" in n["text"] for n in seen) and any(n.get("name") == "speaking" for n in seen), seen[-5:])
    check("shows how loud it is", max(n["value"] for n in seen if n["say"] == "level") > 0.2)

    # The same with a microphone that brings a fiftieth of it.
    for _ in range(3):
        mind.send("listen", aloud=True)
        mind.until("phase", name="listening")
        time.sleep(0.5)
        subprocess.run(["pw-play", "--target", "mouth", "--volume", "0.02", sounds["Welche Temperatur hat der Prozessor?"]], check=True)
        seen = mind.until("phase", 40, name="idle")
        print("   ", [n.get("text") for n in seen if n["say"] in ("heard", "answered")])
        if any(n["say"] == "answered" and "48 Grad" in n["text"] for n in seen):
            break
    check("hears it through a very quiet microphone", any(n["say"] == "answered" and "48 Grad" in n["text"] for n in seen), seen[-5:])

    mind.send("name", name="deck")
    while not mind.until("state", 40)[-1]["listening"]:
        pass
    time.sleep(1.5)
    say("Heute ist das Wetter schön, und morgen gehen wir ins Kino.")
    time.sleep(1.5)
    check("does not feel addressed by everything", not any(n["say"] == "phase" for n in list(mind.news.queue)), list(mind.news.queue))
    mind.acts.clear()
    # People call twice too.
    for attempt, call in enumerate(calls, 1):
        subprocess.run(["pw-play", "--target", "mouth", call], check=True)
        time.sleep(1.5)
        if any(n["say"] == "phase" and n["name"] == "listening" for n in list(mind.news.queue)):
            break
    mind.until("phase", 5, name="listening")
    print(f"    answers to its name, called {attempt} times")

    def order(text, act):
        """Said again if it was misheard, the deck goes on listening."""
        for _ in range(3):
            time.sleep(0.6)
            say(text)
            seen = mind.until("answered", 40)
            print("   ", [n.get("text") for n in seen if n["say"] in ("heard", "answered")])
            if act in mind.acts:
                return True
            mind.until("phase", 30, name="listening")
        return False

    check("does what it was told", order("Stell die Lautstärke auf dreißig Prozent.", ("volume", {"to": 30})), mind.acts)
    # There is no model here, but that is no reason to stop listening.
    mind.until("phase", 30, name="listening")
    time.sleep(0.6)
    say("Warum ist der Himmel eigentlich blau?")
    seen = mind.until("answered", 40)
    check("says aloud what is missing", "Sprachmodell" in seen[-1]["text"], seen[-3:])
    # Goes on without the name, and stops when nobody says anything.
    mind.until("phase", 30, name="listening")
    check("the conversation goes on", order("Und mach einen Timer für fünf Minuten.", ("timer", {"seconds": 300})), mind.acts)
    mind.until("phase", 30, name="listening")
    mind.until("phase", 30, name="idle")
    mind.process.stdin.close()
    check("ends with the interface", mind.process.wait(timeout=15) == 0)


if __name__ == "__main__":
    rules()
    telephone()
    if "--voice" in sys.argv:
        spoken()
        sys.exit()
    if "--microphone" in sys.argv:
        through_the_air(sys.argv[1])
        sys.exit()
    state = tempfile.mkdtemp()
    daemon = subprocess.Popen([os.path.join(sys.argv[1], "pideckd"), "--simulate", "--state-dir", state, "--cache-dir", state + "/cache"],
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    atexit.register(daemon.kill)
    time.sleep(1.5)
    if "--real" in sys.argv:
        real(sys.argv[1], sys.argv[sys.argv.index("--real") + 1])
    else:
        simulated(sys.argv[1])
