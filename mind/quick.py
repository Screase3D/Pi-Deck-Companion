"""What needs no thinking: a few plain orders and questions, in German and
English. They are answered at once, with or without a language model."""

import re

ONES = {"null": 0, "ein": 1, "eins": 1, "eine": 1, "einen": 1, "einer": 1, "zwei": 2, "zwo": 2, "drei": 3, "vier": 4, "fünf": 5, "sechs": 6,
        "sieben": 7, "acht": 8, "neun": 9, "zehn": 10, "elf": 11, "zwölf": 12, "dreizehn": 13, "vierzehn": 14, "fünfzehn": 15, "sechzehn": 16,
        "siebzehn": 17, "achtzehn": 18, "neunzehn": 19, "hundert": 100,
        "zero": 0, "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
        "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19,
        "hundred": 100}
TENS = {"zwanzig": 20, "dreißig": 30, "dreissig": 30, "vierzig": 40, "fünfzig": 50, "sechzig": 60, "siebzig": 70, "achtzig": 80, "neunzig": 90,
        "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90}


def number(word):
    """30, dreißig, fünfunddreißig or thirty-five."""
    word = word.strip().lower()
    if word.isdigit():
        return int(word)
    if word in ONES or word in TENS:
        return ONES.get(word, TENS.get(word))
    for ten, value in TENS.items():
        if word.endswith("und" + ten) and word[:-len(ten) - 3] in ONES:
            return value + ONES[word[:-len(ten) - 3]]
        if word.startswith(ten + "-") and word[len(ten) + 1:] in ONES:
            return value + ONES[word[len(ten) + 1:]]
    return None


# What the ears take for something else, in German.
MISHEARD = [
    (r"\b([Ww]ie) (?:warnt?|wahn|wann|wan|wam|arm)(?= ist| bist| wird)", r"\1 warm"),
    (r"^[Ww]ar[mn] (?=ist es|ist der|ist das|bist du)", "Wie warm "),
    (r"^(?:[Hh]alte|[Aa]lte) (?=das Deck|den Bildschirm|dich)", "Schalte "),
    (r"^(?:[Dd]azu|[Dd]at[ae]|[Ww]arte|[Dd]art[ae]?) (?=bitte (?:den|die|das|mal) )", "Starte "),
    (r"^(?:[Ss]tell(?:en)?|[Dd]enn) (?=(?:die|den|das) (?:Lautstärke|Helligkeit|Ton|Lüfter))", "Stell "),
    (r"^[Mm]er[kt](?:e|t)? ?(?:ihr|dir|dia|mir),? dass ihr ", "Merk dir, dass ich "),
    (r"^[Mm]er[kt](?:e|t)? ?(?:ihr|dia),? ", "Merk dir, "),
    (r"\bW(?:äh|eh|e)ler(?: ?ein|in)\b|\b[Ww]e(?:he?|e)?[ -]?[Ll]a[hiy]?n\b", "WLAN"),
    (r"\b(?:Melan|[VBW][ei]lan)\b", "WLAN"),
    (r"\b[Hh]ey,? (?:Dick|Deck|Dec|Tag|Jack)\b[,.!]?", "Hey Deck,"),
    (r"\bBluetooths?\b|\bBlue[ -]?[Tt]ooth\b|\bBlutu(?:th|s|f)\b", "Bluetooth"),
]


def heard(text):
    """Puts right what speech recognition usually gets wrong."""
    for pattern, right in MISHEARD:
        text = re.sub(pattern, right, text)
    return text


def _clean(text):
    text = text.lower().strip().strip(".!?,;: ")
    text = re.sub(r"^(?:hey|hi|hallo|okay|ok)?[ ,]*(?:deck|dek|computer|pi-?deck)\b[ ,.!?:]*", "", text)
    text = re.sub(r"^(?:bitte|kannst du|könntest du|kannst du mal|please|can you|could you)[ ,]+", "", text)
    text = re.sub(r"[ ,]+(?:bitte|mal|please|für mich|for me)(?=$|[ ,])", "", text)
    return text.strip(" ,.!?")


def _share(text):
    found = re.search(r"([\wäöüß-]+)\s*(?:%|prozent|percent)|(?:auf|to)\s+([\wäöüß-]+)$", text)
    value = number(found.group(1) or found.group(2)) if found else None
    return value if value is not None and 0 <= value <= 100 else None


def _length(text):
    """Seconds in «fünf Minuten», «1 Stunde 30 Minuten» or «an hour and a half»."""
    total = 0
    for amount, unit in re.findall(r"\b(\d+(?:[,.]\d+)?|[a-zäöüß-]+(?=\s))\s*(sekunden?|minuten?|stunden?|seconds?|minutes?|hours?|min|std|h)\b", text):
        if amount in ("halbe", "half"):
            value = 0.5
        elif amount in ("anderthalb", "eineinhalb"):
            value = 1.5
        else:
            value = float(amount.replace(",", ".")) if amount[0].isdigit() else number(amount)
        if value is None:
            return None
        total += value * (1 if unit.startswith("s") and not unit.startswith("st") else 3600 if unit[0] in "sh" else 60)
    return int(total) or None


# What programs are for, if somebody does not know their names.
KINDS = {"browser": ("chromium", "chrome", "firefox"), "webbrowser": ("chromium", "chrome", "firefox"), "internet": ("chromium", "chrome", "firefox"),
         "terminal": ("foot", "terminal", "konsole"), "texteditor": ("mousepad", "kate", "gedit"), "editor": ("mousepad", "kate", "gedit"),
         "psp": ("ppsspp",), "emulator": ("retroarch", "ppsspp"), "videoplayer": ("vlc", "mpv"), "taschenrechner": ("calculator", "rechner"),
         "dateimanager": ("dolphin", "dateimanager", "pcmanfm"), "file manager": ("dolphin", "pcmanfm")}


def program(name, programs):
    """The one somebody means, spoken names are never quite right."""
    def plain(text):
        return re.sub(r"[^a-z0-9äöüß]", "", text.lower())
    wanted = plain(name)
    if len(wanted) < 2:
        return None
    exact = [p for p in programs if plain(p) == wanted]
    begins = [p for p in programs if plain(p).startswith(wanted)]
    inside = [p for p in programs if wanted in plain(p) or (len(plain(p)) > 3 and plain(p) in wanted)]
    for found in (exact, begins, inside):
        if found:
            return min(found, key=len)
    for kind in KINDS.get(re.sub(r"^(?:den|die|das|the|a|einen?) ", "", name.lower().strip()), ()):
        for p in programs:
            if kind in plain(p):
                return p
    return None


PAGES = {
    "settings": r"einstellungen|settings", "files": r"dateien|dateimanager|files?|file manager", "games": r"spiele|games?|spielebibliothek",
    "apps": r"programme|apps?|programs", "clock": r"leistung|tuning|performance", "fan": r"lüfter(?:kurve)?|fan(?: curve)?",
    "network": r"netzwerk|network", "updates": r"updates?|aktualisierungen", "check": r"befunde|findings", "monitor": r"monitor|messwerte|readings",
    "bluetooth": r"bluetooth", "sound": r"ton(?:einstellungen)?|sound", "display": r"anzeige|bildschirmeinstellungen|display",
    "catalog": r"app-?zentrale|store|katalog", "start": r"startseite|home|start ?page",
}


def understand(text, context, german=True):
    """An answer as `(actions, words)`, or nothing if this needs thinking.

    `context` is what the interface has told: readings, time, programs."""
    def say(de, en):
        return de if german else en
    t = _clean(text)
    if not t or len(t) > 90:
        return None
    many = " und " in f" {t} " or " and " in f" {t} "
    now = context.get("now", {})

    # --------------------------------------------------------------- fan
    if re.search(r"\b(?:lüfter|lüftung|fan)\b", t) and not re.search(r"warum|wieso|why|\?$|wie |how |zeig|öffne|show|open|einstellung|settings|kurve|curve", t):
        if re.search(r"leiser|zu laut|ruhiger|weniger|langsamer|quiet|too loud|slower|less", t):
            return [("fan", {"to": "quiet"})], say("Der Lüfter läuft jetzt leiser.", "The fan is quieter now.")
        if re.search(r"stärker|schneller|mehr|kühler|voll|aufdrehen|faster|more|stronger|cooler|full", t):
            return [("fan", {"to": "cool"})], say("Der Lüfter kühlt jetzt stärker.", "The fan cools more now.")
        if re.search(r"normal|zurück|automatisch|automatic|back", t):
            return [("fan", {"to": "normal"})], say("Der Lüfter folgt wieder dem Profil.", "The fan follows the profile again.")
        return None

    # ------------------------------------------------------------- sound
    if re.search(r"laut(?:stärke|er)|leiser|volume|louder|quieter|\bton\b|stumm|mute", t) and not re.search(r"warum|why|wie laut|how loud|einstellung|settings", t):
        share = _share(t)
        if re.search(r"stumm|ton aus|ohne ton|\bmute\b|sound off", t) and "unmute" not in t:
            return [("mute", {"on": True})], say("Ton aus.", "Muted.")
        if re.search(r"ton (?:wieder )?an|unmute|sound on", t):
            return [("mute", {"on": False})], say("Ton an.", "Sound on.")
        if share is not None:
            return [("volume", {"to": share})], say(f"Lautstärke {share} Prozent.", f"Volume {share} percent.")
        if re.search(r"lauter|louder|volume up|erhöhe|turn up", t):
            return [("volume", {"by": 10})], say("Lauter.", "Louder.")
        if re.search(r"leiser|quieter|volume down|verringere|turn down", t):
            return [("volume", {"by": -10})], say("Leiser.", "Quieter.")
    if re.search(r"heller|dunkler|helligkeit|brighter|darker|brightness|dimmer", t) and not re.search(r"warum|why|einstellung", t):
        share = _share(t)
        if share is not None:
            return [("brightness", {"to": max(5, share)})], say(f"Helligkeit {share} Prozent.", f"Brightness {share} percent.")
        if re.search(r"heller|brighter|erhöhe", t):
            return [("brightness", {"by": 15})], say("Heller.", "Brighter.")
        if re.search(r"dunkler|darker|dimmer|verringere", t):
            return [("brightness", {"by": -15})], say("Dunkler.", "Darker.")

    # ------------------------------------------------------------- music
    if re.fullmatch(r"(?:musik |das video |video )?(?:pause|pausiere(?: die musik)?|anhalten|stopp?(?: die musik)?|halt an|(?:mach |schalte )?(?:die )?musik aus|stop(?: the)? music|pause(?: the)? music)", t):
        return [("media", {"do": "pause"})], say("Pause.", "Paused.")
    if re.fullmatch(r"(?:musik )?(?:weiter|abspielen|spiel weiter|play|resume|continue|musik an)", t):
        return [("media", {"do": "play"})], say("Weiter geht’s.", "Playing.")
    if re.search(r"nächste[rs]? (?:titel|lied|song)|next (?:track|song|title)", t):
        return [("media", {"do": "next"})], say("Nächster Titel.", "Next title.")
    if re.search(r"(?:vorherige[rs]?|letzte[rs]?) (?:titel|lied|song)|previous (?:track|song|title)", t):
        return [("media", {"do": "previous"})], say("Vorheriger Titel.", "Previous title.")

    # -------------------------------------------------------------- time
    if re.search(r"(?:schalte?|fahr|mach).*(?:deck|dich|gerät).* in .*(?:aus|ab|runter|herunter)$|(?:switch|turn|shut) .*(?:off|down) in ", t) and (length := _length(t)):
        minutes = max(1, round(length / 60))
        return [("power-later", {"minutes": minutes})], say(f"Das Deck geht in {minutes} Minuten aus." if minutes > 1 else "Das Deck geht in einer Minute aus.",
                                                            f"The deck switches off in {minutes} minutes." if minutes > 1 else "The deck switches off in a minute.")
    if re.search(r"\b(?:timer|wecker|erinner|remind|stell.*uhr|weck mich|wake me|melde? dich)|bescheid|let me know|tell me when", t) and re.search(r"minute|stunde|sekunde|hour|second|\bmin\b", t):
        length = _length(t)
        if length and not re.search(r"\b(?:lösch|stopp|abbrech|cancel|delete)", t):
            spoken = f"{length // 60}" if length % 60 == 0 else None
            words = say(f"Timer läuft, {spoken} Minuten." if spoken and spoken != "1" else "Timer läuft.",
                        f"Timer set for {spoken} minutes." if spoken and spoken != "1" else "Timer set.")
            return [("timer", {"seconds": length})], words
    if re.fullmatch(r"(?:wie ?viel uhr ist es|wie spät (?:ist es|haben wir es)|what(?:'s| is) the time|what time is it|uhrzeit)(?: jetzt| gerade| now)?", t) and now.get("time"):
        return [], say(f"Es ist {now['time']} Uhr.", f"It is {now['time']}.")
    if re.search(r"(?:welche[rsn]? (?:tag|datum)|welchen tag haben wir|what(?:'s| is) the date|what day is)", t) and now.get("date"):
        return [], say(f"Heute ist {now['date']}.", f"Today is {now['date']}.")

    # ---------------------------------------------------------- readings
    if re.search(r"wie (?:warm|heiß) (?:ist|bist|wird)|temperat|how (?:hot|warm) (?:is|are)|\btemperature\b", t) and not many \
            and not re.search(r"wetter|draußen|morgen|heute|weather|outside|warum|why|zu heiß", t) and now.get("temp"):
        fan = now.get("fan")
        return [], say(f"Der Prozessor hat {now['temp']} Grad" + (f", der Lüfter läuft mit {fan} Prozent." if fan is not None else "."),
                       f"The processor is at {now['temp']} degrees" + (f", the fan at {fan} percent." if fan is not None else "."))
    if re.fullmatch(r"(?:wie (?:wird|ist) (?:das )?wetter(?: heute| morgen| gerade| draußen)?|wetter|(?:what(?:'s| is) the )?weather(?: today| tomorrow| like)?)", t) and context.get("weather"):
        tomorrow = "morgen" in t or "tomorrow" in t
        words = context["weather"].get("tomorrow" if tomorrow else "today")
        if words:
            return [], words

    # ------------------------------------------------------------ screen
    if re.fullmatch(r"(?:mach |schalte )?(?:den )?bildschirm aus(?:schalten)?|(?:turn (?:off )?the )?screen off|turn off the screen", t):
        return [("screen", {"on": False})], say("Bildschirm aus.", "Screen off.")
    if re.fullmatch(r"(?:sperre?n?|sperr) ?(?:den bildschirm|das deck|dich)?|(?:den )?bildschirm sperren|lock(?: the)?(?: screen| deck)?", t):
        return [("lock", {})], say("Gesperrt.", "Locked.")
    if re.fullmatch(r"(?:mach |nimm )?(?:ein(?:en)? )?(?:screenshot|bildschirmfoto)(?: machen)?|take a screenshot|screenshot", t):
        return [("screenshot", {})], say("Bild ist gemacht.", "Picture taken.")
    if re.fullmatch(r"(?:schalte? )?(?:das deck |dich |deck )?(?:aus(?:schalten)?|ab|herunterfahren|runterfahren|fahr(?: das deck)? (?:runter|herunter))|(?:shut|power) (?:down|off)", t):
        return [("power", {"do": "off"})], say("Bestätige es auf dem Bildschirm.", "Confirm it on the screen.")
    if re.fullmatch(r"(?:starte? )?(?:das deck |dich |deck )?neu(?:start(?:en)?)?|(?:restart|reboot)(?: the deck)?|starte (?:das deck |dich )?neu", t):
        return [("power", {"do": "restart"})], say("Bestätige es auf dem Bildschirm.", "Confirm it on the screen.")

    # ---------------------------------------------------------- profiles
    found = re.fullmatch(r"(?:profil |modus |schalte? (?:auf|in den) |stell(?:e)? (?:das profil )?auf |mach |switch to |set (?:the )?profile to )?(leise|ruhig|balance|ausgewogen|normal|turbo|quiet|balanced)(?:[ -]?(?:profil|modus|mode))?(?: an| ein)?", t)
    if found and found.group(1) != "normal":
        profile = {"leise": "quiet", "ruhig": "quiet", "quiet": "quiet", "turbo": "turbo"}.get(found.group(1), "balanced")
        name = {"quiet": say("Leise", "Quiet"), "balanced": say("Balance", "Balanced"), "turbo": "Turbo"}[profile]
        return [("profile", {"to": profile})], say(f"Profil {name}.", f"Profile {name}.")

    if re.search(r"(?:auf|mit|mehr|gib) .*(?:volle[rn]?|maximale[rn]?|höchste[rn]?|mehr) (?:leistung|power)|^(?:volle|maximale|mehr) (?:leistung|power)|(?:full|maximum|more) (?:power|performance)", t) \
            and not re.search(r"warum|wieso|why|bringt|does", t):
        return [("profile", {"to": "turbo"})], say("Profil Turbo.", "Profile Turbo.")

    # ----------------------------------------------------------- opening
    if re.fullmatch(r"(?:schließe?|beende|close|quit)(?: das| the)? (?:programm|fenster|app|program|window|spiel|game)", t):
        return [("close", {})], say("Geschlossen.", "Closed.")
    # «mir den Browser aufmachen», after «kannst du».
    turned = re.fullmatch(r"(?:mir )?(.+?) (?:aufmachen|öffnen|starten|anmachen|zeigen)", t)
    if turned:
        t = "öffne " + turned.group(1)
    found = re.fullmatch(r"(?:öffne?|starte?|zeig(?:e)?(?: mir)?|geh(?:e)? (?:zu|zur|auf)|mach|open|start|launch|show(?: me)?|go to)\s+(?:die |den |das |the |my |meine |mein )?(.+?)(?: auf| an| öffnen)?", t)
    if found:
        name = found.group(1)
        for page, pattern in PAGES.items():
            if re.fullmatch(rf"(?:{pattern})(?:[ -]?(?:seite|page|einstellungen|settings))?|(?:einstellungen (?:für|zu) |settings for )(?:{pattern})", name):
                return [("page", {"id": page})], say("Bitte sehr.", "Here you are.")
        found = program(name, context.get("programs", []))
        if found:
            return [("open", {"name": found})], say(f"{found} startet.", f"Starting {found}.")
    return None
