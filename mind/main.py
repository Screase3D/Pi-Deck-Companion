#!/usr/bin/python3
"""The assistant that needs nobody but the deck: a language model, hearing and
speaking. Works for the interface, one JSON object per line on standard input
and output. It runs as the user of the interface and has no rights of its own,
settings go through the same tools as those of every other assistant."""

import argparse
import json
import math
import os
import queue
import re
import shutil
import signal
import sys
import threading
import time

import brain
import memory
import quick
import store
import voice
import words

# So long after the last word, the memory is given back.
FORGET = 600
# Questions that have to do with the readings, or with time and weather.
FACTS = (r"warm|heiß|heiss|kalt|kühl|temperatur|lüfter|\blast\b|takt|[gm]hz|speicher|\bram\b|ssd|platz|watt|strom|profil|netz|wlan|grad|langsam|schnell|leistung"
         r"|geht es dir|geht’s|geht's|läuft|\bdeck\b|hot|cool|cold|temperature|fan\b|load|clock|memory|space|power|profile|network|wi-?fi|slow|fast|how are you|deck doing")
TIMES = (r"\buhr\b|wie spät|uhrzeit|datum|welche[nr]? tag|wochentag|wie lange|wie viele (?:tage|wochen|monate|jahre)|welches jahr|bis (?:weihnachten|silvester|ostern|zum|zu)|in \w+ (?:tagen|wochen)"
         r"|what time|which day|what day|\bdate\b|how long|how many (?:days|weeks|months|years)|what year")
SKY = r"wetter|\bregn|regen|schnei|schnee|\bsonn(?:e|ig)\b|draußen|jacke|weather|\brain|snow|umbrella|outside|sunny"


PROFILES = {"quiet": ("Leise", "Quiet"), "balanced": ("Balance", "Balanced"), "turbo": ("Turbo", "Turbo")}


class Mind:
    def __init__(self, options):
        self.simulated = options.simulate
        self.pretended_deck = options.simulate_deck
        # What it speaks and what it hears. Nothing for the second one means
        # that it finds out by itself.
        self.language = options.language
        self.hears = options.hears
        self.german = options.language == "de"
        self.out = threading.Lock()
        self.jobs = queue.Queue()
        self.context = {}
        self.told = {}
        self.memory = memory.Memory() if not options.simulate else memory.Pretended()
        # What the model has heard of it in this conversation.
        self.reminded = set()
        self.over = False
        self.last = ""
        self.model = ""
        self.brain = None
        self.voice = None
        self.deck = None
        self.stop = threading.Event()
        self.quit = threading.Event()
        self.answers = {}
        self.number = 0
        self.answered = threading.Condition()
        self.name = ""
        self.calls = None
        self.used = time.monotonic()
        # So many seconds after the last word the memory is given back, 0 for never.
        self.keep = FORGET
        # May ask the Wikipedia.
        self.looks_up = False
        # One of `store.SINGERS`, or nothing for the voice that is always there.
        self.singer = ""
        self.strength = "normal"
        self.fetching = threading.Event()
        self.unwanted = threading.Event()

    # ------------------------------------------------------------- talking
    def tell(self, _say, **facts):
        with self.out:
            sys.stdout.write(json.dumps({"say": _say, **facts}, ensure_ascii=False) + "\n")
            sys.stdout.flush()

    def tell_state(self):
        if self.simulated:
            facts = store.state(self.language)
            for model in facts["models"]:
                model["installed"] = model["id"] == "gemma-4-e2b" or model["id"] in self.context.get("pretend", [])
            facts["voice"].update(installed=True, possible=True, parts=True)
            choir = "choir" in self.context.get("pretend", [])
            facts["voice"]["choir"]["installed"] = choir
            for singer in facts["voice"]["singers"]:
                singer["installed"] = choir or not singer["id"]
            facts["possible"] = True
        else:
            facts = store.state(self.language)
        self.tell("state", **facts, loaded=self.brain.model if self.brain else "", listening=bool(self.name),
                  memory={"on": self.memory.on, "all": self.memory.all[::-1]})

    def trouble(self, error):
        if isinstance(error, store.Trouble):
            self.tell("trouble", kind=error.kind, text=str(error))
        else:
            print(repr(error), file=sys.stderr)
            self.tell("trouble", kind="broken", text=f"{type(error).__name__}: {error}"[:200])

    def settle(self):
        """The facts of the interface, in the language of the answers."""
        self.context = {k: v for k, v in self.told.items() if k not in ("now", "weather")} | {"pretend": self.context.get("pretend", [])}
        now = dict(self.told.get("now", {}))
        if now.get("date"):
            now["date"] = words.date(now["date"], self.german)
        if now.get("profile") in PROFILES:
            now["profile"] = PROFILES[now["profile"]][0 if self.german else 1]
        self.context["now"] = now
        # One without a name must not keep anybody from talking to the deck.
        self.context["programs"] = [name for name in self.told.get("programs", []) if isinstance(name, str) and name.strip()]
        self.context["weather"] = {day: text for day, facts in self.told.get("weather", {}).items() if (text := words.weather(facts, day == "tomorrow", self.german))}

    # ------------------------------------------------- what only the interface can do
    def act(self, action, value="", args=None):
        """Asks the interface and waits for what has become of it."""
        if args is None:
            args = self._arguments(action, value)
            if isinstance(args, str):
                return args
            action, args = args
        done = self._ask_interface(action, args)
        # A model gets it in English.
        return words.REASONS[done][2] if args.get("model") and done in words.REASONS else done

    def _ask_interface(self, action, args):
        with self.answered:
            self.number += 1
            number = self.number
        self.tell("act", id=number, action=action, args=args)
        with self.answered:
            self.answered.wait_for(lambda: number in self.answers or self.stop.is_set(), timeout=8)
            return self.answers.pop(number, "no-answer")

    def _arguments(self, action, value):
        """From the few words of a model to an order of the interface, which is
        told that it was the idea of the model."""
        count = quick.number(re.sub(r"[^\w-]", "", value.split(" ")[0].split(".")[0])) if value else None
        own = {"model": True}
        if action == "open":
            name = quick.program(value, self.context.get("programs", []))
            return ("open", {"name": name} | own) if name else f"There is no program called {value}."
        if action == "page":
            return ("page", {"id": value} | own) if value in quick.PAGES else "There is no such page."
        if action in ("volume", "brightness"):
            return (action, {"to": min(100, max(0, count))} | own) if count is not None else "percent has to be a number from 0 to 100"
        if action == "timer":
            return ("timer", {"seconds": count * 60} | own) if count else "minutes has to be a number"
        if action == "switch":
            what, _, state = value.partition(" ")
            known = {"wifi": "wifi", "bluetooth": "bluetooth", "night_light": "night", "do_not_disturb": "quiet"}.get(what)
            return ("switch", {"id": known, "on": state.strip().lower() in ("on", "true", "an")} | own) if known else "There is no such switch."
        if action == "alarm":
            at = quick.clock_time("at " + value.lower())
            return ("alarm", {"on": True, "time": at} | own) if at else "time has to look like 07:30"
        if action == "web":
            return ("web", {"text": value[:100], "site": ""} | own) if value else "words are missing"
        if action == "music" and value in ("play", "pause", "next"):
            return "media", {"do": value} | own
        if action == "close":
            return "close", own
        return "This is not possible."

    # ------------------------------------------------------------- the model
    def _tools(self):
        if self.deck is None or self.deck.process.poll() is not None:
            self.deck = brain.Deck(self.simulated or self.pretended_deck)
        return self.deck

    def think(self):
        """The model that was chosen, loaded if it is not."""
        if self.brain and self.brain.model != self.model:
            self.forget()
        if self.brain is None:
            if not self.model or (not self.simulated and not store.has_model(self.model)):
                raise store.Trouble("no-model")
            self.tell("phase", name="loading")
            make = brain.Pretended if self.simulated else brain.Brain
            self.brain = make(self.model, self._tools(), self.act, "German" if self.german else "English", self.context.get("owner", ""), self.looks_up)
            self.brain.on_tool = lambda name: self.tell("tool", name=name)
            self.brain.on_memory = self.model_remembers
            self.reminded.clear()
            self.tell_state()
        return self.brain

    def forget(self):
        if self.brain:
            self.brain.close()
            self.brain = None
            self.tell_state()

    def _facts(self, text):
        """The readings, if the question has to do with them. Otherwise a small
        model talks about nothing else."""
        now = self.context.get("now", {})
        parts = []
        if re.search(FACTS, text.lower()):
            for key, words in (("temp", "processor {} °C"), ("fan", "fan {} %"), ("load", "load {} %"), ("mhz", "clock {} MHz"), ("memory", "RAM used {}"),
                               ("disk", "SSD used {}"), ("profile", "profile {}"), ("network", "network {}"), ("program", "program in front: {}"),
                               ("watts", "power {} W")):
                if now.get(key) not in (None, ""):
                    parts.append(words.format(now[key]))
        if re.search(TIMES, text.lower()):
            parts.append(f"{now.get('date', '')} {now.get('time', '')}".strip())
        if re.search(SKY, text.lower()):
            parts += [w for w in self.context.get("weather", {}).values() if w]
        return ", ".join(p for p in parts if p)

    def _remember(self, action, text, said):
        """Looks after the memory, and says what has become of it."""
        if action == "memory-add":
            why = self.memory.add(text)
            said = words.reason(why, self.german) if why else said
        elif action == "memory-forget":
            gone = self.memory.forget(text)
            if gone:
                said = f"Vergessen: {gone}." if self.german else f"Forgotten: {gone}."
            else:
                said = "Dazu habe ich mir nichts gemerkt." if self.german else "I have not remembered anything about that."
        elif not self.memory.all:
            said = "Noch nichts. Sag einfach: Merk dir, dass …" if self.german else "Nothing yet. Just say: Remember that …"
        else:
            some = [m["text"].rstrip(".") for m in self.memory.all[::-1][:6]]
            said = ("Das hast du mir gesagt: " if self.german else "This is what you told me: ") + ". ".join(some) + "."
            if len(self.memory.all) > len(some):
                said += f" Und {len(self.memory.all) - len(some)} weitere." if self.german else f" And {len(self.memory.all) - len(some)} more."
        self.tell_state()
        return said

    def model_remembers(self, text):
        """The model wants to keep something, or has been asked to."""
        why = self.memory.add(text)
        self.tell_state()
        return words.REASONS[why][2] if why else "Remembered."

    def _words(self, text, aloud):
        """The answer in pieces, from the rules or from the model."""
        known = quick.understand(text, self.context, self.german)
        if known:
            actions, said = known
            for action, args in actions:
                if action.startswith("memory-"):
                    said = self._remember(action, args.get("text", ""), said)
                    continue
                if action == "end":
                    self.over = True
                    continue
                if action == "again":
                    said = self.last
                    continue
                done = self.act(action, args=args)
                if done != "ok":
                    said = words.reason(done, self.german)
            yield said
            return
        if aloud and not self.simulated and not store.has_model(self.model):
            # Whoever speaks may not be looking at the screen.
            yield ("Dafür brauche ich ein Sprachmodell. Du kannst es auf der Seite der lokalen KI laden." if self.german
                   else "I need a language model for that. You find one on the page of the local AI.")
            return
        model = self.think()
        if model.full():
            model.clear()
            self.reminded.clear()
        yield from model.answer(text, self._facts(text), self.memory.for_model(text, self.reminded, self.german))

    def answer(self, text, aloud):
        """Answers in writing, and aloud if that is wanted."""
        self.stop.clear()
        self.over = False
        self.tell("question", text=text)
        self.tell("phase", name="thinking")
        whole = []
        sentences = queue.Queue()

        def spoken():
            while (sentence := sentences.get()) is not None:
                yield sentence

        speaker = None
        if aloud:
            mouth = self._voice()
            speaker = threading.Thread(target=mouth.speak, args=(spoken(), self.stop.is_set), daemon=True)
            speaker.start()
        rest = ""
        try:
            for piece in self._words(text, aloud):
                if self.stop.is_set():
                    break
                whole.append(piece)
                self.tell("piece", text=piece)
                rest += piece
                # A sentence is over when the next one has begun. «2.4 GHz» and
                # «z. B.» are none.
                while speaker and (end := re.search(r"(?<=[^\d.][.!?…:])\s+(?=[A-ZÄÖÜ0-9„\"])", rest)):
                    sentences.put(rest[:end.start()])
                    rest = rest[end.end():]
            if rest.strip():
                sentences.put(rest)
        finally:
            sentences.put(None)
            self.last = "".join(whole).strip() or self.last
            self.tell("answered", text="".join(whole).strip(), stopped=self.stop.is_set())
            if speaker:
                speaker.join()
            self.used = time.monotonic()
            self.tell("phase", name="idle")

    # ---------------------------------------------------------------- voice
    def _voice(self):
        if self.voice is None:
            if not self.simulated and not store.has_voice(self.language):
                raise store.Trouble("no-voice")
            if not self.simulated and not shutil.which("espeak-ng"):
                raise store.Trouble("parts")
            make = voice.PretendedVoice if self.simulated else voice.Voice
            self.voice = make(self.language, self.hears, self.tell, self._who(self.singer), self.strength)
        self.voice.names = self.context.get("programs", [])[:60]
        return self.voice

    def _who(self, singer):
        """This one, or the first one as long as the others are not there."""
        return singer if singer in store.SINGERS and (self.simulated or store.has_choir()) else ""

    def try_out(self, singer):
        """Somebody wants to know how it sounds."""
        self.stop.clear()
        mouth = self._voice()
        name = store.SINGERS[singer][0] if singer in store.SINGERS else store.FIRST[self.language][0]
        mouth.sing_like(self._who(singer), self.strength)
        try:
            mouth.speak([f"Hallo, ich bin {name}. So klinge ich auf deinem Deck." if self.german else f"Hello, I am {name}. This is how I sound on your deck."],
                        self.stop.is_set)
        finally:
            mouth.sing_like(self._who(self.singer), self.strength)
            self.tell("phase", name="idle")

    def _microphone(self, stopped):
        if self.simulated:
            return voice.PretendedMicrophone()
        return voice.Microphone(self._voice().numpy, stopped, self.tell)

    def heard(self, text):
        return text if self.hears == "en" else quick.heard(text)

    def listen(self, aloud):
        """One order, after a touch."""
        self.stop.clear()
        ears = self._voice()
        ear = self._microphone(self.stop.is_set)
        self.tell("phase", name="opening")
        try:
            ear.open()
            text = self.heard(ears.one_order(ear, self.stop.is_set))
            self.tell("heard", text=text)
            if text and not self.stop.is_set():
                ear.pause()
                self.answer(text, aloud)
            else:
                if not self.stop.is_set():
                    self.missed(ears, ear)
                self.tell("phase", name="idle")
        finally:
            ear.close()

    def missed(self, ears, ear):
        """Nobody shall wonder why nothing happens."""
        peak = getattr(getattr(ears, "loudness", None), "peak", 0.0)
        loudest = round(20 * math.log10(peak)) if peak > 0 else None
        self.tell("missed", why=ears.missed or "quiet", loudest=loudest, first=getattr(ear, "first", None), wireless=voice.SPEAKER.hears)
        print(f"microphone: {ears.missed}, loudest {loudest} dB, first sound after {getattr(ear, 'first', None)} s, "
              f"{'Bluetooth' if voice.SPEAKER.hears else 'cable'}", file=sys.stderr, flush=True)

    def wait_for_calls(self, name, over):
        """Runs in a thread of its own until `over` is set."""
        ears = self._voice()
        while not over.is_set():
            ear = self._microphone(over.is_set)
            try:
                ear.open()
                if ears.wait_for_name(ear, name, lambda: over.is_set() or self.busy()) is None:
                    ear.close()
                    while self.busy() and not over.is_set():
                        time.sleep(0.1)
                    continue
                self.stop.clear()
                ears.chime()
                while text := self.heard(ears.one_order(ear, lambda: over.is_set() or self.stop.is_set())):
                    self.tell("heard", text=text)
                    ear.pause()
                    self.answer(text, True)
                    if self.over or self.stop.is_set() or over.is_set():
                        break
                    if ear.resume():
                        self.tell("phase", name="opening")
                self.tell("phase", name="idle")
            except store.Trouble as error:
                self.tell("phase", name="idle")
                if error.kind != "microphone":
                    self.trouble(error)
                    self._deaf()
                    return
                # Right after the start there may be no sound yet, and a
                # speaker with a microphone comes and goes.
                over.wait(10)
            except Exception as error:  # pylint: disable=broad-exception-caught
                self.trouble(error)
                self.tell("phase", name="idle")
                self._deaf()
                return
            finally:
                ear.close()

    def _deaf(self):
        self.name = ""
        self.tell_state()

    def busy(self):
        return not self.jobs.empty() or self.working

    working = False

    def call_me(self, name):
        """Listens for its name from now on, or not any more."""
        if self.calls:
            thread, over = self.calls
            over.set()
            self.stop.set()
            thread.join(timeout=5)
            self.calls = None
            self.stop.clear()
        self.name = name if name in voice.NAMES else ""
        if self.name:
            self._voice()
            over = threading.Event()
            thread = threading.Thread(target=self.wait_for_calls, args=(self.name, over), daemon=True)
            self.calls = (thread, over)
            thread.start()
        self.tell_state()

    def speak_like(self, language, hears):
        """Another language, which means other rules and another voice."""
        if (language, hears) == (self.language, self.hears):
            return
        name = self.name
        self.call_me("")
        if language != self.language:
            self.forget()
        self.language, self.hears, self.german = language, hears, language == "de"
        self.voice = None
        self.settle()
        if name and (self.simulated or store.has_voice(language)):
            self.call_me(name)
        else:
            self.tell_state()

    # ------------------------------------------------------------- download
    def fetch(self, what, model):
        if self.fetching.is_set():
            return
        self.fetching.set()
        self.unwanted.clear()

        def work():
            last = [0.0]

            def progress(done, total):
                if time.monotonic() - last[0] > 0.3 or done == total:
                    last[0] = time.monotonic()
                    self.tell("progress", what=what, model=model, done=done, total=total)

            try:
                if self.simulated:
                    for part in range(0, 21):
                        if self.unwanted.is_set():
                            raise store.Stopped
                        progress(part * 5, 100)
                        time.sleep(0.35 if part % 7 == 0 else 0.05)
                    self.context.setdefault("pretend", []).append(model or what)
                else:
                    loader = store.Loader(progress, self.unwanted.is_set)
                    if what == "voice":
                        loader.voice(self.language)
                    elif what == "choir":
                        loader.choir()
                    else:
                        loader.model(model)
                self.tell("fetched", what=what, model=model)
            except store.Stopped:
                self.tell("fetched", what="", model="")
            except Exception as error:  # pylint: disable=broad-exception-caught
                self.trouble(error)
            finally:
                self.fetching.clear()
                self.tell_state()

        threading.Thread(target=work, daemon=True).start()

    # ---------------------------------------------------------------- orders
    def obey(self, order):
        """At once, whatever else is going on. The rest waits its turn."""
        kind = order.get("do")
        if kind == "stop":
            self.stop.set()
            with self.answered:
                self.answered.notify_all()
            if self.brain:
                self.brain.stop()
            if self.voice:
                self.voice.hush()
        elif kind == "context":
            self.told.update(order.get("facts", {}))
            self.settle()
        elif kind == "did":
            with self.answered:
                self.answers[order.get("id")] = order.get("text", "ok")
                self.answered.notify_all()
        elif kind == "unfetch":
            self.unwanted.set()
        elif kind == "fetch":
            self.fetch(order.get("what", "model"), order.get("model", ""))
        elif kind == "state":
            self.tell_state()
        else:
            self.jobs.put(order)

    def work(self, order):
        kind = order.get("do")
        if kind == "model":
            self.model = order.get("id", "")
            if self.brain and self.brain.model != self.model:
                self.forget()
        elif kind == "language":
            self.speak_like(order.get("answers", "de"), order.get("hears", ""))
        elif kind == "ask":
            self.answer(order.get("text", ""), order.get("aloud", False))
        elif kind == "listen":
            self.listen(order.get("aloud", True))
        elif kind == "speak":
            self._voice().speak([order.get("text", "")], self.stop.is_set)
            self.tell("phase", name="idle")
        elif kind == "try":
            self.try_out(order.get("id", ""))
        elif kind == "singer":
            self.singer = order.get("id", "")
            self.strength = order.get("strength") if order.get("strength") in voice.STRENGTHS else "normal"
            if self.voice:
                self.voice.sing_like(self._who(self.singer), self.strength)
        elif kind == "speaker":
            voice.SPEAKER.clear = bool(order.get("clear", True))
        elif kind == "name":
            self.call_me(order.get("name", ""))
        elif kind == "clear":
            self.reminded.clear()
            if self.brain:
                self.brain.clear()
        elif kind == "remember":
            why = self.memory.add(order.get("text", ""))
            if why:
                self.tell("trouble", kind=why)
            self.tell_state()
        elif kind == "drop":
            self.memory.drop(order.get("id"))
            self.tell_state()
        elif kind == "drop-all":
            self.memory.clear()
            self.tell_state()
        elif kind == "memory":
            self.memory.turn(bool(order.get("on", True)))
            self.tell_state()
        elif kind == "warm":
            # So that the first answer does not have to wait for it.
            if self.model and (self.simulated or store.has_model(self.model)):
                self.think()
                self.used = time.monotonic()
                if self.jobs.empty():
                    self.tell("phase", name="idle")
        elif kind == "forget":
            self.forget()
        elif kind == "look-up":
            # The rules are different then, so it has to read them again.
            if self.looks_up != bool(order.get("on")):
                self.looks_up = bool(order.get("on"))
                self.forget()
        elif kind == "keep":
            self.keep = max(0, int(order.get("seconds", FORGET)))
        elif kind == "remove":
            if order.get("what") == "voice":
                self.call_me("")
                self.voice = None
                store.remove_voice()
            elif order.get("model") in store.MODELS:
                if self.brain and self.brain.model == order["model"]:
                    self.forget()
                store.remove_model(order["model"])
            self.tell_state()

    def run(self):
        def hear():
            for line in sys.stdin:
                try:
                    self.obey(json.loads(line))
                except ValueError:
                    print("an order was not understood", file=sys.stderr)
            self.quit.set()
            self.stop.set()
            self.jobs.put({})

        threading.Thread(target=hear, daemon=True).start()
        self.tell_state()
        while not self.quit.is_set():
            try:
                order = self.jobs.get(timeout=30)
            except queue.Empty:
                if self.keep and time.monotonic() - self.used > self.keep:
                    self.forget()
                    if self.voice:
                        self.voice.rest()
                continue
            self.working = True
            try:
                self.work(order)
            except Exception as error:  # pylint: disable=broad-exception-caught
                self.trouble(error)
                self.tell("phase", name="idle")
            finally:
                self.working = False
        if self.calls:
            self.calls[1].set()
        if self.voice:
            self.voice.hush()
        if self.brain:
            self.brain.close()
        if self.deck:
            self.deck.close()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--simulate", action="store_true")
    parser.add_argument("--simulate-deck", action="store_true", help="a real model on a deck that does not exist")
    parser.add_argument("--language", choices=["de", "en"], default="de", help="of the answers")
    parser.add_argument("--hears", choices=["", "de", "en"], default="", help="what is spoken to it, if that is known")
    mind = Mind(parser.parse_args())
    # The interface ends it by closing the line.
    signal.signal(signal.SIGINT, signal.SIG_IGN)
    # Games come first.
    os.nice(5)
    mind.run()


if __name__ == "__main__":
    main()
