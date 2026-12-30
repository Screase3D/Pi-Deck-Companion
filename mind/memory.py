"""What the user has asked the assistant to remember. A file on the deck that
only the user can read, nothing else sees it."""

import json
import os
import re
import time

import store
import words

MOST = 100
LONGEST = 240
SMALL = {"ich", "du", "er", "sie", "es", "wir", "ihr", "mein", "meine", "meinen", "meiner", "der", "die", "das", "den", "dem", "ein", "eine", "einen", "und", "oder", "am",
         "im", "um", "zu", "zum", "zur", "in", "an", "auf", "mit", "von", "für", "ist", "bin", "hat", "habe", "dass", "nicht", "was", "wie", "wer", "wann", "wo", "muss",
         "the", "a", "an", "is", "am", "i", "my", "of", "to", "on", "at", "for", "and", "that", "what", "when", "where", "who", "have", "has"}
SECRETS = r"passw[oö]rt|kennwort|\bpin\b|\btan\b|password|passcode|kreditkarte|credit card|\biban\b|geheimzahl"


def _marks(text):
    """The words that say what it is about, without their endings."""
    return {w[:6] for w in re.findall(r"[a-zäöüß0-9]+", text.lower()) if w not in SMALL and len(w) > 1}


def sentence(text):
    """«ich am Freitag zum Zahnarzt muss» came after «dass», on its own it reads
    better as «ich muss am Freitag zum Zahnarzt»."""
    parts = text.split(" ")
    if len(parts) < 3:
        return text
    if parts[0].lower() in ("ich", "wir", "er", "sie", "es", "man", "du"):
        head = 1
    elif parts[0].lower() in ("mein", "meine", "unser", "unsere", "der", "die", "das", "dein", "deine") and len(parts) > 3:
        head = 2
    else:
        return text
    return " ".join([*parts[:head], parts[-1], *parts[head:-1]])


class Memory:
    def __init__(self):
        self.path = os.path.join(store.base(), "memory.json")
        self.all = []
        self.on = True
        try:
            with open(self.path, encoding="utf-8") as file:
                known = json.load(file)
            self.on = bool(known.get("on", True))
            self.all = [{"id": int(m["id"]), "text": str(m["text"])[:LONGEST], "day": str(m.get("day", ""))} for m in known.get("all", [])][:MOST]
        except (OSError, ValueError, TypeError, KeyError, AttributeError):
            pass

    def _save(self):
        os.makedirs(os.path.dirname(self.path), exist_ok=True)
        with open(os.open(self.path + ".new", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w", encoding="utf-8") as file:
            json.dump({"on": self.on, "all": self.all}, file, ensure_ascii=False)
        os.replace(self.path + ".new", self.path)

    def turn(self, on):
        self.on = on
        self._save()

    def add(self, text):
        """Why not, or nothing if it is remembered."""
        text = re.sub(r"\s+", " ", text).strip(" .!,;:")[:LONGEST]
        if not self.on:
            return "memory-off"
        if len(text) < 3:
            return "memory-empty"
        if re.search(SECRETS, text.lower()):
            return "memory-secret"
        if any(m["text"].lower() == text.lower() for m in self.all):
            return ""
        if len(self.all) >= MOST:
            return "memory-full"
        self.all.append({"id": max((m["id"] for m in self.all), default=0) + 1, "text": text, "day": time.strftime("%Y-%m-%d")})
        self._save()
        return ""

    def drop(self, number):
        self.all = [m for m in self.all if m["id"] != number]
        self._save()

    def clear(self):
        self.all = []
        self._save()

    def about(self, text, most=12):
        """What has to do with it, the best first."""
        wanted = _marks(text)
        found = [(len(wanted & _marks(m["text"])), m["id"], m) for m in self.all]
        return [m for score, _, m in sorted(found, key=lambda f: f[:2], reverse=True) if score][:most]

    def forget(self, text):
        """The one that is meant, or nothing if that is not clear."""
        found = self.about(text)
        if not found:
            return None
        self.drop(found[0]["id"])
        return found[0]["text"]

    def for_model(self, text, known, german):
        """What the model has not heard in this conversation yet: everything if
        it is little, otherwise what fits the question."""
        if not self.on:
            return ""
        news = [m for m in (self.all if len(self.all) <= 12 else self.about(text, 8)) if m["id"] not in known]
        known.update(m["id"] for m in news)
        return "; ".join(f"«{m['text']}» (told on {words.date(m['day'], german)})" for m in news)


class Pretended(Memory):
    """For the simulation: begins with a few things and writes nothing."""

    def __init__(self):  # pylint: disable=super-init-not-called
        self.on = True
        self.all = [{"id": 1, "text": "Mein Lieblingsspiel ist God of War", "day": "2026-12-28"}, {"id": 2, "text": "Ich trinke Kaffee ohne Zucker", "day": "2026-12-29"},
                    {"id": 3, "text": "Ich muss am Freitag zum Zahnarzt", "day": "2026-12-30"}]

    def _save(self):
        pass
