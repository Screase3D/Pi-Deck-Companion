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
import quick  # noqa: E402
import voice  # noqa: E402

PROGRAMS = ["PPSSPP", "Chromium", "Steam", "Thunar", "Visual Studio Code"]
FACTS = {"now": {"temp": 48, "fan": 30, "load": 12, "mhz": 1500, "memory": "2.1 of 7.9 GB", "disk": "61 of 238 GB", "profile": "balanced", "time": "08:30",
                 "date": "Mittwoch, 30. Dezember 2026", "network": "Wi-Fi, 71 %"}, "programs": PROGRAMS, "owner": "Dennis", "weather": {"today": "3 Grad, bewölkt"}}


class Mind:
    def __init__(self, binaries, *options):
        environment = os.environ | {"PIDECKCTL": str(pathlib.Path(binaries) / "pideckctl"), "PYTHONDONTWRITEBYTECODE": "1"}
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
    check("reads no signs aloud", voice.words_for("**48 °C** bei 2.4 GHz, `30 %`", True) == "48 Grad bei 2.4 Gigahertz, 30 Prozent")


def simulated(binaries):
    mind = Mind(binaries, "--simulate")
    mind.until("state")
    mind.send("context", facts=FACTS)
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
    mind.send("fetch", what="model", model="gemma-4-e4b")
    mind.until("progress")
    mind.until("fetched", what="model")
    mind.send("fetch", what="model", model="lfm2.5-1.2b")
    mind.until("progress")
    mind.send("unfetch")
    check("a download can be stopped", mind.until("fetched")[-1]["what"] == "")
    mind.process.stdin.close()
    check("ends with the interface", mind.process.wait(timeout=10) == 0)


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
    good = 0
    for text, right in QUESTIONS:
        begin = time.time()
        words, seen = mind.ask(text, 300)
        first = next((i for i, n in enumerate(seen) if n["say"] == "piece"), None)
        tools = [n["name"] for n in seen if n["say"] == "tool"]
        fine = right(words, mind.acts, tools)
        good += fine
        print(f"{'ok' if fine else 'NO'}  {time.time() - begin:5.1f} s  {text}\n        {words}\n        tools {tools} acts {mind.acts} {'' if first is not None else 'no words'}", flush=True)
    print(f"{good} of {len(QUESTIONS)}")
    with open(f"/proc/{mind.process.pid}/status", encoding="utf-8") as file:
        print("   " + next(line.strip() for line in file if line.startswith("VmHWM")))
    mind.process.stdin.close()
    mind.process.wait(timeout=20)
    # The small one may not call functions, so it cannot do everything.
    if good < len(QUESTIONS) - (3 if model.startswith("gemma") else 7):
        sys.exit(1)


def spoken():
    """The voice reads sentences, the ears write them down again."""
    import store  # pylint: disable=import-outside-toplevel
    store.Loader(lambda done, total: None, lambda: False).voice("de")
    begin = time.time()
    one = voice.Voice("de", lambda kind, **facts: None)
    good = 0
    sentences = ["Wie warm ist es gerade im Gehäuse?", "Starte bitte den Browser.", "Mach einen Timer für zwölf Minuten.", "Warum ist mein WLAN so langsam?",
                 "Öffne die Einstellungen für Bluetooth.", "Schalte das Deck in zehn Minuten aus."]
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


def through_the_air(binaries):
    """Somebody speaks into the microphone of `sound.sh`."""
    import wave  # pylint: disable=import-outside-toplevel
    import store  # pylint: disable=import-outside-toplevel
    store.Loader(lambda done, total: None, lambda: False).voice("de")
    one = voice.Voice("de", lambda kind, **facts: None)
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
