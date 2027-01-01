"""What needs no thinking: a few plain orders and questions, in German and
English. They are answered at once, with or without a language model."""

import ast
import operator
import random
import re

import memory
import words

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


def _clean(text, sums=False):
    text = text.lower().strip().strip(".!?,;: ")
    text = re.sub(r"^(?:hey|hi|hallo|okay|ok)?[ ,]*(?:deck|dek|computer|pi-?deck)\b[ ,.!?:]*", "", text)
    text = re.sub(r"^(?:bitte|kannst du|könntest du|kannst du mal|please|can you|could you)[ ,]+", "", text)
    text = re.sub(r"[ ,]+(?:bitte|please|für mich|for me)(?=$|[ ,])" if sums else r"[ ,]+(?:bitte|mal|please|für mich|for me)(?=$|[ ,])", "", text)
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
    "network": r"netzwerk|network", "updates": r"updates?|aktualisierungen", "check": r"befunde|findings|diagnose|diagnostics", "monitor": r"monitor|messwerte|readings", "system": r"system(?:übersicht)?|system ?overview",
    "bluetooth": r"bluetooth", "sound": r"ton(?:einstellungen)?|sound", "display": r"anzeige|bildschirmeinstellungen|display",
    "catalog": r"app-?zentrale|store|katalog", "start": r"startseite|home|start ?page", "tidy": r"aufräumen|clean ?up", "selftest": r"selbsttest|self ?test",
    "power": r"strom(?:verbrauch)?|power", "storage": r"speicher(?:platz)?|laufwerke|storage|drives", "processes": r"prozesse|task ?manager|processes",
    "history": r"verlauf|history", "look": r"aussehen|design|hintergr(?:und|ünde)|look|wallpapers?", "controller": r"controller", "transfer": r"austausch|handy|transfer",
    "remote": r"fernzugriff|remote", "today": r"tag|kalender|calendar|today", "memory": r"(?:dein )?gedächtnis|(?:your )?memory", "commands": r"befehle|commands",
    "tools": r"tools|werkzeuge", "air": r"wlan-?(?:scanner|analyse)|netze in der (?:nähe|umgebung)|wi-?fi (?:scanner|analy[sz]er)", "channels": r"(?:wlan-?)?kan(?:al|äle)|(?:wi-?fi )?channels?",
    "signal": r"(?:wlan-?)?(?:signal(?:stärke)?|empfang)|signal(?: strength)?", "guard": r"wlan-?(?:prüfung|sicherheit)|wi-?fi (?:check|security)", "blue": r"bluetooth-?(?:scanner|radar|umgebung)|(?:bluetooth )?radar",
    "seek": r"(?:bluetooth-?)?finder", "trackers": r"trackers?|airtags?", "sensors": r"sensoren|sensors?", "lan": r"(?:geräte im )?(?:heimnetz(?:werk)?|netzwerk-?scanner)|home network|network scanner",
    "route": r"verbindungs-?test|speed-?test|connection(?: test)?",
}


# Questions that one of the tools answers better than words.
TOOLS = (
    ("route", r"(?:(?:mach(?:e)?|starte?|run|do) )?(?:mal |bitte )*(?:einen? |an? |den |the )?(?:speed-?test|internet-?test|verbindungs-?test|connection test)(?: machen| starten)?|wie schnell ist (?:mein|das|unser) (?:internet|wlan|netz)|how fast is (?:my|the|our) (?:internet|wi-?fi|connection)|(?:warum|wieso) ist (?:mein|das|unser) (?:internet|wlan|netz) so langsam|why is (?:my|the) (?:internet|wi-?fi) so slow",
     "Hier siehst du, wo es hakt, und kannst das Tempo messen.", "Here you see where it gets stuck, and can measure the speed."),
    ("seek", r"wo (?:sind|ist|liegen|liegt) (?:nur |bloß )?(?:meine?|die|der|das|mein) (?:\w+ )?(?:kopfhörer|ohrhörer|airpods|airtags?|earbuds|uhr|smartwatch|controller|tracker)|(?:finde|such(?:e)?|hilf mir) (?:mir )?(?:meine?n?|die|den) (?:\w+ )?(?:kopfhörer|ohrhörer|airpods|airtags?|earbuds|uhr|smartwatch|controller|tracker)(?: zu (?:finden|suchen))?|(?:where (?:are|is)|find|help me find) my (?:\w+ )?(?:headphones|earbuds|airpods|airtags?|watch|controller|tracker)",
     "Wähl es aus, dann heißt es wärmer oder kälter.", "Choose it, then it gets warmer or colder."),
    ("lan", r"(?:wer|was) ist (?:gerade |alles )*(?:in|im) (?:meinem |unserem )?(?:wlan|w-lan|netz|netzwerk|heimnetz|heimnetzwerk)|welche geräte sind (?:gerade |alle )?(?:in|im) (?:meinem |unserem )?(?:wlan|w-lan|netz|netzwerk|heimnetz|heimnetzwerk)|who is (?:in|on) my (?:wi-?fi|network)|(?:which|what) devices are (?:in|on) my (?:wi-?fi|network)",
     "Ich sehe nach, wer da ist.", "I look who is there."),
    ("channels", r"welcher (?:wlan-?)?kanal ist (?:am besten|der beste|frei|am ruhigsten|am leersten)|(?:which|what) (?:wi-?fi )?channel is (?:the )?(?:best|free|quietest)",
     "Der ruhigste ist markiert.", "The quietest one is marked."),
    ("guard", r"ist (?:mein|das|unser) (?:wlan|w-lan|netz) (?:eigentlich )?(?:sicher|geschützt)|wie sicher ist (?:mein|das|unser) (?:wlan|w-lan|netz)|(?:is my wi-?fi|how) (?:safe|secure)(?: is my wi-?fi)?",
     "Das sagt der Router über sich.", "This is what the router says about itself."),
    ("trackers", r"(?:verfolgt mich (?:jemand|ein (?:airtag|tracker))|(?:ist|sind) (?:hier |bei mir |in der nähe )?(?:ein |irgendwo )?(?:airtags?|tracker)(?: hier| bei mir| in der nähe)?|is (?:a tracker|an airtag|somebody|someone) (?:following|tracking) me)",
     "Hier erscheinen alle Tracker in Reichweite.", "All trackers in reach appear here."),
)


def understand(text, context, german=True):
    """An answer as `(actions, words)`, or nothing if this needs thinking.

    `context` is what the interface has told: readings, time, programs."""
    kept = _memory(text, german)
    if kept:
        return kept
    # «Mach lauter und öffne Steam»: only if every part is clear.
    parts = re.split(r",? (?:und dann|und danach|und|and then|and|then|dann) ", re.sub(r"^(?:und|and) ", "", text.strip(" .!"), flags=re.I))
    if 2 <= len(parts) <= 4 and len(text) < 200:
        done = [_one(p, context, german) for p in parts]
        if all(d and d[0] for d in done):
            return [a for d in done for a in d[0]], " ".join(d[1] for d in done)
        whole = _one(text, context, german)
        # Half of it would be done and nobody would hear about the rest.
        return None if whole and whole[0] and any(d and d[0] == whole[0] for d in done) else whole
    return _one(text, context, german)


def _memory(text, german):
    """«Merk dir, dass …» keeps the words as they are, also the capitals."""
    t = re.sub(r"^(?:(?:hey|hi|okay|ok) )?(?:deck|computer)[ ,.!:]*|^(?:bitte|please)[ ,]+", "", text.strip(), flags=re.I)
    found = re.match(r"(?:kannst du dir (?:bitte )?merken|merk(?:e)? dir(?: bitte| mal)?|vergiss nicht|denk (?:bitte )?daran|can you remember|remember|don't forget)(?P<that>[ ,:]+(?:dass|that))?[ ,:]+(?P<rest>.{3,})$", t, flags=re.I)
    if found:
        rest = found["rest"].strip(" .!?")
        if found["that"] and german:
            rest = memory.sentence(rest)
        return [("memory-add", {"text": rest[:1].upper() + rest[1:]})], "Gemerkt." if german else "I will remember that."
    if re.fullmatch(r"(?:was|woran) (?:hast du dir|kannst du dich|erinnerst du dich).*(?:gemerkt|erinnern|an)?|was weißt du (?:alles )?über mich|was (?:hast du dir|merkst du dir)(?: alles)? ?(?:gemerkt)?|what do you (?:know about me|remember)(?: about me)?", t.lower().strip(" .!?")):
        return [("memory-tell", {})], ""
    if re.fullmatch(r"vergiss (?:bitte )?(?:alles|dein ganzes gedächtnis)|lösche? (?:dein|das) gedächtnis|forget everything", t.lower().strip(" .!?")):
        return [("page", {"id": "memory"})], "Das löschst du am besten selbst, hier ist die Liste." if german else "You better delete that yourself, here is the list."
    found = re.match(r"(?:vergiss|forget)(?: bitte| wieder)?(?:[ ,]+(?:dass|das mit|den|die|das|that|about|the))?[ ,]+(?P<rest>.{3,})$", t, flags=re.I)
    if found:
        return [("memory-forget", {"text": found["rest"].strip(" .!?")})], ""
    return None


# ------------------------------------------------------------------- sums
SIGNS = {ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul, ast.Div: operator.truediv, ast.Pow: operator.pow, ast.USub: operator.neg}


def _sum(node):
    if isinstance(node, ast.Expression):
        return _sum(node.body)
    if isinstance(node, ast.Constant) and isinstance(node.value, (int, float)):
        return node.value
    if isinstance(node, ast.UnaryOp) and type(node.op) in SIGNS:
        return SIGNS[type(node.op)](_sum(node.operand))
    if isinstance(node, ast.BinOp) and type(node.op) in SIGNS:
        left, right = _sum(node.left), _sum(node.right)
        if isinstance(node.op, ast.Pow) and (abs(right) > 20 or abs(left) > 1000):
            raise ValueError
        return SIGNS[type(node.op)](left, right)
    raise ValueError


def reckon(text, german=True):
    """17 mal 23, 15 Prozent von 80 or the root of 144. Models of this size get
    that wrong, and are sure of it."""
    t = re.sub(r"^(?:was (?:ist|sind|ergibt|macht)|wie ?viel (?:ist|sind|ergibt|macht)|rechne|berechne|what(?:'s| is| are)|how much is|calculate)\s+", "", text)
    if t == text and "wurzel" not in t and not re.search(r"\d\s*(?:[-+*/x×:]|mal|plus|minus|geteilt|times|divided)\s*\d", t):
        return None
    t = re.sub(r"(\d+(?:[.,]\d+)?|[a-zäöüß-]+)\s*(?:%|prozent|percent)\s*(?:von|of)\s*(\S+)", r"\1 mal \2 geteilt durch 100", t)
    t = re.sub(r"(?:die )?(?:quadrat)?wurzel (?:aus|von)\s+(\S+)|(?:the )?square root of\s+(\S+)", lambda m: f"{m.group(1) or m.group(2)} hoch 0.5", t)
    for said, sign in ((r"geteilt durch|durch|divided by|over|÷|:", "/"), (r"mal|times|multiplied by|x|×", "*"), (r"plus|und|and", "+"), (r"minus|weniger|less", "-"),
                        (r"hoch|to the power of|\^", "**"), (r"im quadrat|zum quadrat|squared", "**2")):
        t = re.sub(rf"(?<![a-zäöüß])(?:{said})(?![a-zäöüß])", f" {sign} ", t)
    pieces = []
    for piece in t.split():
        if re.fullmatch(r"\*\*2?|[-+*/()]+", piece):
            pieces.append(piece)
            continue
        if re.fullmatch(r"\d{1,3}(?:\.\d{3})+" if german else r"\d{1,3}(?:,\d{3})+", piece):
            piece = re.sub(r"[.,]", "", piece)
        value = float(piece.replace(",", ".")) if re.fullmatch(r"\d+(?:[.,]\d+)?", piece) else number(piece)
        if value is None:
            if re.fullmatch(r"[-+*/().\d,]+", piece):
                pieces.append(piece.replace(",", "."))
                continue
            return None
        pieces.append(repr(value))
    if len(pieces) < 2:
        return None
    try:
        result = _sum(ast.parse(" ".join(pieces), mode="eval"))
        shown = f"{round(result, 4):.10g}" if abs(result) < 1e10 else f"{result:.4g}"
    except (SyntaxError, ValueError, ZeroDivisionError, OverflowError, TypeError):
        return None
    return shown.replace(".", ",") if german else shown


def clock_time(text):
    """7 Uhr 30, halb acht, viertel nach sechs or 7:30 pm as 07:30."""
    late = bool(re.search(r"\b(?:abends?|nachmittags?|pm|p\.m\.|evening|afternoon)\b", text))
    minute = 0
    if found := re.search(r"\b(\d{1,2})[:.](\d{2})\b", text):
        hour, minute = int(found.group(1)), int(found.group(2))
    elif found := re.search(r"\bhalb ([a-zäöüß\d]+)", text):
        hour = number(found.group(1))
        hour, minute = (hour - 1 if hour is not None else None), 30
    elif found := re.search(r"\b(?:viertel|quarter) (nach|vor|past|to) ([a-zäöüß\d]+)", text):
        hour = number(found.group(2))
        if hour is not None and found.group(1) in ("vor", "to"):
            hour, minute = hour - 1, 45
        else:
            minute = 15
    elif found := re.search(r"\bhalf past (\w+)", text):
        hour, minute = number(found.group(1)), 30
    elif found := re.search(r"\b(?:um|auf|für|at|for) ([a-zäöüß\d]+)(?: uhr| o'clock)?(?: ([a-zäöüß\d-]+))?", text):
        hour = number(found.group(1))
        minute = number(found.group(2) or "") or 0
    else:
        return None
    if hour is None:
        return None
    hour = hour % 24
    if late and hour < 12:
        hour += 12
    return f"{hour:02d}:{minute:02d}" if minute < 60 else None


def _spoken(seconds, german):
    """A length as somebody would say it."""
    hours, minutes = divmod(round(seconds / 60), 60)
    if seconds < 90:
        return f"{int(seconds)} {'Sekunden' if german else 'seconds'}"
    parts = []
    if hours:
        parts.append(f"{hours} {('Stunde' if hours == 1 else 'Stunden') if german else ('hour' if hours == 1 else 'hours')}")
    if minutes:
        parts.append(f"{minutes} {('Minute' if minutes == 1 else 'Minuten') if german else ('minute' if minutes == 1 else 'minutes')}")
    return (" und " if german else " and ").join(parts)


def _original(part, text):
    """The same words with the capitals the user has written."""
    at = text.lower().find(part)
    return text[at:at + len(part)] if at >= 0 else part


def _sky(t, context, german):
    """The weather of the day somebody asks about. `days` begins with today."""
    names = words.DAYS[0 if german else 1]
    index = 0
    if re.search(r"übermorgen|day after tomorrow", t):
        index = 2
    elif re.search(r"\bmorgen\b|tomorrow", t):
        index = 1
    else:
        for number_, pair in enumerate(zip(*words.DAYS)):
            if any(day.lower() in t for day in pair):
                index = (number_ - context.get("weekday", 0)) % 7
    days = context["days"]
    if re.search(r"wochenende|weekend|woche\b|week\b", t):
        wanted = [i for i in range(len(days)) if (context.get("weekday", 0) + i) % 7 >= 5][:2] if re.search(r"ende|end", t) else range(min(4, len(days)))
        return " ".join(words.weather(days[i], _when(i, context, german), german) for i in wanted)
    if index >= len(days):
        return "So weit reicht die Vorhersage nicht." if german else "The forecast does not reach that far."
    told = words.weather(days[index], _when(index, context, german), german)
    if re.search(r"regn|regen|rain|umbrella", t):
        rain = days[index].get("rain") or 0
        first = ("Ja, wahrscheinlich." if rain >= 60 else "Vielleicht." if rain >= 30 else "Eher nicht.") if german else ("Yes, probably." if rain >= 60 else "Maybe." if rain >= 30 else "Rather not.")
        return f"{first} {told}"
    return told


def _when(index, context, german):
    if index < 2:
        return index == 1
    return words.DAYS[0 if german else 1][(context.get("weekday", 0) + index) % 7]


# What can be switched on and off, with the names of the tiles.
SWITCHES = {
    "wifi": (r"wlan|w-lan|wi-?fi", "WLAN", "Wi-Fi"), "bluetooth": (r"bluetooth", "Bluetooth", "Bluetooth"),
    "night": (r"nachtlicht|nachtmodus|blaulichtfilter|night ?(?:light|mode)", "Nachtlicht", "Night light"),
    "quiet": (r"nicht[- ]stören(?:[- ]modus)?|ruhe(?:modus)?|do not disturb|quiet mode", "Nicht stören", "Do not disturb"),
    "values": (r"messwerte|(?:werte|overlay)(?: über (?:den )?programmen)?|readings", "Messwerte", "Readings"),
    "bar": (r"(?:obere |schmale )?leiste|bar", "Leiste", "Bar"), "keyboard": (r"(?:bildschirm)?tastatur|(?:on-?screen )?keyboard", "Bildschirmtastatur", "Keyboard"),
    "tunnel": (r"tunnel|vpn|wireguard", "Tunnel", "Tunnel"), "remote": (r"fernzugriff|remote(?: access)?", "Fernzugriff", "Remote access"),
}
FOLDERS = {"Downloads": r"downloads?|heruntergeladenes", "Documents": r"dokumente|documents", "Pictures": r"bilder|fotos|pictures|photos", "Music": r"musik|music",
           "Videos": r"videos|filme|movies", "home": r"persönlicher ordner|home(?: folder)?"}


def _one(text, context, german):
    """One order or question."""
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

    # --------------------------------------------------------- the end of it
    if re.fullmatch(r"(?:nein )?(?:danke(?:schön)?|vielen dank|das war(?:'s| es| alles)|nichts|egal|vergiss es|abbrechen|abbruch|stopp?|schluss|sei still|ruhe|thanks?|thank you|that's all|nothing|never ?mind|cancel|stop|be quiet)(?: dir| you)?", t):
        if context.get("ringing"):
            return [("hush", {}), ("end", {})], ""
        return [("end", {})], say("Gern.", "You are welcome.") if re.search(r"dank|thank", t) else ""

    if re.fullmatch(r"(?:wiederhol(?:e|en)?(?: das)?|sag das(?: bitte)? (?:noch ?mal|noch einmal)|noch (?:ein)?mal(?: bitte)?|wie bitte|was hast du gesagt|repeat(?: that)?|say that again|pardon)", t):
        return [("again", {})], ""

    # ------------------------------------------------------------- tools
    for page, pattern, de, en in TOOLS:
        if re.fullmatch(pattern, t):
            return [("page", {"id": page})], say(de, en)

    # ---------------------------------------------------------- switches
    for name, (pattern, de, en) in SWITCHES.items():
        found = re.fullmatch(rf"(?:(?:schalte?|mach|stell(?:e)?|dreh|turn|switch|aktiviere|deaktiviere|enable|disable) )?(?:(?P<before>on|off) )?(?:das |den |die |the )?(?:{pattern})(?: bitte| wieder)*(?: (?P<after>an|ein|aus|ab|on|off|einschalten|ausschalten|anschalten|abschalten|aktivieren|deaktivieren))?", t)
        if not found:
            continue
        word = found["after"] or found["before"] or ("aus" if re.match(r"deaktiviere|disable", t) else "an" if re.match(r"aktiviere|enable", t) else "")
        if not word:
            continue
        on = word in ("an", "ein", "on", "einschalten", "anschalten", "aktivieren")
        return [("switch", {"id": name, "on": on})], say(f"{de} {'an' if on else 'aus'}.", f"{en} {'on' if on else 'off'}.")
    found = re.fullmatch(r"(?:mach |schalte? |stell(?:e)? |switch |turn )?(?:es |auf |to |the |das |zum )*(helle?[sm]?|dunkle?[sm]?|light|dark|bright)[ -]?(?:design|modus|mode|aussehen|theme|look)(?: an| ein)?", t)
    if found:
        bright = found.group(1).startswith(("hell", "light", "bright"))
        return [("switch", {"id": "look", "on": bright})], say("Heller Look." if bright else "Dunkler Look.", "Bright look." if bright else "Dark look.")
    if re.search(r"\b(?:verbinde?|connect)\b", t) and re.search(r"lautsprecher|kopfhörer|box|speaker|headphones?|headset|controller|bluetooth", t) and not re.search(r"warum|why|wie |how ", t):
        kind = "controller" if "controller" in t else "sound"
        return [("connect", {"kind": kind})], say("Ich verbinde.", "Connecting.")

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

    # ------------------------------------------------------- timer and alarm
    timers = context.get("timers", [])
    if re.search(r"\b(?:wie ?(?:lange|viel)|how (?:long|much)).*(?:timer|noch|left)|(?:timer|wecker) (?:noch|status)", t) and re.search(r"timer|noch|left", t) and (timers or "timer" in t):
        if not timers:
            return [], say("Es läuft kein Timer.", "There is no timer running.")
        told = [f"{_spoken(one['left'], german)}{say(' für ', ' for ') + one['label'] if one.get('label') else ''}" for one in timers[:3]]
        return [], say("Noch ", "Still ") + say(" und ", " and ").join(told) + "."
    if re.search(r"\btimer\b", t) and re.search(r"\b(?:stopp?e?n?|lösche?n?|abbrechen|brich|beenden?|aus|cancel|delete|stop|off)\b", t):
        return ([("timer-stop", {})], say("Timer gestoppt.", "Timer stopped.")) if timers else ([], say("Es läuft kein Timer.", "There is no timer running."))
    if re.search(r"\b(?:wecker|alarm)\b", t) and re.search(r"\b(?:aus|ab|lösche?|stopp?e?|deaktiviere|off|cancel|delete|stop)\b", t):
        return [("alarm", {"on": False})], say("Wecker aus.", "Alarm off.")
    if re.search(r"\bweck(?:e)? mich\b|\bwecker\b|\bwake me\b|\balarm\b", t) and not re.search(r"minute|stunde|sekunde|hour|second|\bmin\b", t):
        if re.search(r"wann|when|klingelt|gestellt", t):
            alarm = context.get("alarm")
            return [], say(f"Der Wecker klingelt um {alarm}." if alarm else "Es ist kein Wecker gestellt.", f"The alarm rings at {alarm}." if alarm else "No alarm is set.")
        if time := clock_time(t):
            return [("alarm", {"on": True, "time": time})], say(f"Wecker auf {time}.", f"Alarm set for {time}.")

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

    # --------------------------------------------------------- the internet
    found = re.fullmatch(r"(?:such(?:e)?|google|finde?|search|look up)(?: mal| bitte)?(?: (?:im (?:internet|netz|web)|online|bei google|auf google|the web|the internet|online))?(?: nach| for)? (.{2,70}?)(?: (?:im (?:internet|netz|web)|online|bei google|auf (?P<tube>youtube)|on (?P<tube2>youtube)))?", t)
    if found and re.search(r"internet|netz|\bweb\b|online|google|youtube|search|look up", t):
        return [("web", {"text": _original(found.group(1), text), "site": "youtube" if "youtube" in t else ""})], say("Ich suche danach.", "Searching for it.")
    # -------------------------------------------------------------- sums
    if re.search(r"\d|mal|plus|minus|geteilt|prozent|wurzel|times|divided|percent|square root", text.lower()) and (result := reckon(_clean(text, True), german)) is not None:
        return [], say(f"Das ist {result}.", f"That is {result}.")
    if re.fullmatch(r"(?:wirf|wirfst du|werfe)(?: mal)? (?:eine|ne) münze|münzwurf|kopf oder zahl|(?:flip|toss) a coin|heads or tails", t):
        return [], random.choice(say(["Kopf.", "Zahl."], ["Heads.", "Tails."]))
    if re.fullmatch(r"(?:würf(?:el|le|eln)|wirf(?: einen| den)? würfel|roll (?:a|the) dice|roll a die)(?: mal| bitte)?", t):
        return [], f"{random.randint(1, 6)}."

    # ---------------------------------------------------------- readings
    if re.fullmatch(r"(?:was ist |wie (?:lautet|ist) |welche |sag mir )?(?:deine |die |meine )?ip(?:[- ]?adresse)?(?: hast du| hat das deck)?|what(?:'s| is) (?:your|the|my) ip(?: address)?", t) and now.get("ip"):
        return [], say(f"Die Adresse ist {now['ip']}.", f"The address is {now['ip']}.")
    if re.fullmatch(r"wie laut (?:ist es|bist du|ist der ton)(?: gerade| eingestellt)?|how loud (?:is it|are you)|what(?:'s| is) the volume", t) and now.get("volume") is not None:
        return [], say(f"Die Lautstärke steht auf {now['volume']} Prozent.", f"The volume is at {now['volume']} percent.")
    if re.search(r"(?:akku|batterie|battery|charge).*(?:controller|gamepad)|(?:controller|gamepad).*(?:akku|batterie|battery|geladen|charge|voll)", t):
        charge = now.get("charge")
        return [], say(f"Der Controller hat noch {charge} Prozent." if charge is not None else "Es ist kein Controller mit Akkustand verbunden.",
                       f"The controller has {charge} percent left." if charge is not None else "No controller tells its charge.")
    if re.search(r"^(?:gibt es|habe ich|was gibt(?:'s| es)|lies|read|any|are there|do i have|what(?:'s| is)).*(?:mitteilung(?:en)?|benachrichtigung(?:en)?|nachrichten vor|notifications?|messages|neues|new)", t) and not re.search(r"update|version|welt|world|chatgpt|filme?", t):
        notices = context.get("notices", [])
        if not notices:
            return [], say("Keine neuen Mitteilungen.", "No new notifications.")
        return [], " ".join(re.sub(r"[.\s]*$", ".", f"{n.get('title', '')}: {n.get('text', '')}".strip(": ")) for n in notices[:3])
    if re.search(r"^wie (?:warm|heiß) (?:ist|bist|wird) (?:es(?: gerade| jetzt| (?:hier )?drin(?:nen)?| im (?:gehäuse|deck|pi))*$|du|der (?:prozessor|pi|chip)|das deck|die cpu)|^(?:die )?(?:prozessor|cpu)?-?temperatur$|temperatur.*(?:prozessor|cpu|deck|chip|pi\b|du\b)|(?:prozessor|cpu).*temperatur"
                 r"|^how (?:hot|warm) (?:is it(?: right now| now| inside)?$|are you|is the (?:deck|processor|cpu|chip))|^(?:the )?(?:cpu |processor )?temperature$|temperature.*(?:deck|cpu|processor)", t) and not many \
            and not re.search(r"wetter|draußen|morgen|heute|weather|outside|warum|why|zu heiß", t) and now.get("temp"):
        fan = now.get("fan")
        return [], say(f"Der Prozessor hat {now['temp']} Grad" + (f", der Lüfter läuft mit {fan} Prozent." if fan is not None else "."),
                       f"The processor is at {now['temp']} degrees" + (f", the fan at {fan} percent." if fan is not None else "."))
    if re.fullmatch(r"(?:wie (?:wird|ist) (?:das )?wetter(?: heute| morgen| gerade| draußen)?|wetter|(?:what(?:'s| is) the )?weather(?: today| tomorrow| like)?)", t) and context.get("weather") and not context.get("days"):
        tomorrow = "morgen" in t or "tomorrow" in t
        words = context["weather"].get("tomorrow" if tomorrow else "today")
        if words:
            return [], words

    if context.get("days") and re.search(r"wetter|regn|regen|schnei|schnee|sonn|weather|rain|snow|umbrella|jacke|jacket", t) and not re.search(r"warum|why|wie entsteht|was ist|gestern|yesterday|sonnensystem|entfern| in (?!der nacht|the )[a-z]", t):
        if told := _sky(t, context, german):
            return [], told

    # ------------------------------------------------------------ screen
    if re.fullmatch(r"(?:mach |schalte )?(?:den )?bildschirm aus(?:schalten)?|(?:turn (?:off )?the )?screen off|turn off the screen", t):
        return [("screen", {"on": False})], say("Bildschirm aus.", "Screen off.")
    if re.fullmatch(r"(?:sperre?n?|sperr) ?(?:den bildschirm|das deck|dich)?|(?:den )?bildschirm sperren|lock(?: the)?(?: screen| deck)?", t):
        return [("lock", {})], say("Gesperrt.", "Locked.")
    if re.fullmatch(r"(?:mach |nimm )?(?:ein(?:en)? )?(?:screenshot|bildschirmfoto)(?: machen)?|take a screenshot|screenshot", t):
        return [("screenshot", {})], say("Bild ist gemacht.", "Picture taken.")
    if re.fullmatch(r"(?:nimm |zeichne )?(?:den |die )?(?:bildschirm)?(?:aufnahme|aufzeichnung)?(?: ?(?:auf|starten|beginnen|bildschirm auf(?:nehmen|zeichnen)?))|bildschirm aufnehmen|(?:starte?|beginne) (?:die |eine )?(?:bildschirm)?aufnahme|(?:start )?record(?:ing)?(?: the)? screen|start recording", t):
        return [("film", {"on": True})], say("Aufnahme läuft.", "Recording.")
    if re.fullmatch(r"(?:stoppe?|beende|stop) (?:die |the )?(?:bildschirm)?(?:aufnahme|aufzeichnung|recording)|(?:bildschirm)?aufnahme (?:stoppen|beenden|aus)", t):
        return [("film", {"on": False})], say("Aufnahme beendet, sie liegt bei den Videos.", "Recording stopped, you find it among the videos.")
    if re.fullmatch(r"(?:zeig(?:e)?(?: mir)? )?(?:alle )?(?:offenen? )?(?:fenster|programme)(?: übersicht)?(?: zeigen)?|was ist (?:alles )?offen|(?:show )?(?:all )?(?:open )?windows", t) and "programme" != t:
        return [("windows", {"do": "all"})], say("Das ist offen.", "This is open.")
    if re.fullmatch(r"(?:zum |geh zum )?(?:nächste[sn]?|anderen?) (?:fenster|programm)|(?:wechs(?:el|le)|wechseln)(?: das)? (?:fenster|programm)|(?:next|other|switch) (?:window|program|app)", t):
        return [("windows", {"do": "next"})], say("Bitte sehr.", "Here you are.")
    if re.fullmatch(r"(?:zwei |beide |die |stell(?:e)? )*(?:fenster |programme |beide )?nebeneinander|(?:windows |both )?side by side|split screen", t):
        return [("windows", {"do": "split"})], say("Nebeneinander.", "Side by side.")
    if re.fullmatch(r"(?:schalte? )?(?:das deck |dich |deck )?(?:aus(?:schalten)?|ab|herunterfahren|runterfahren|fahr(?: das deck)? (?:runter|herunter))|(?:shut|power) (?:down|off)", t):
        return [("power", {"do": "off"})], say("Bestätige es auf dem Bildschirm.", "Confirm it on the screen.")
    if re.fullmatch(r"(?:starte? )?(?:das deck |dich |deck )?neu(?:start(?:en)?)?|(?:restart|reboot)(?: the deck)?|starte (?:das deck |dich )?neu", t):
        return [("power", {"do": "restart"})], say("Bestätige es auf dem Bildschirm.", "Confirm it on the screen.")

    # ---------------------------------------------------------- profiles
    found = re.fullmatch(r"(?:profile? |modus |schalte? (?:auf|in den) |stell(?:e)? (?:das profil )?auf |mach |switch to |set (?:the )?profile to )?(leise|ruhig|balance|ausgewogen|normal|turbo|quiet|balanced)(?:[ -]?(?:profil|modus|mode))?(?: an| ein)?", t)
    if found and found.group(1) != "normal":
        profile = {"leise": "quiet", "ruhig": "quiet", "quiet": "quiet", "turbo": "turbo"}.get(found.group(1), "balanced")
        name = {"quiet": say("Leise", "Quiet"), "balanced": say("Balance", "Balanced"), "turbo": "Turbo"}[profile]
        return [("profile", {"to": profile})], say(f"Profil {name}.", f"Profile {name}.")

    if re.search(r"(?:auf|mit|mehr|gib) .*(?:volle[rn]?|maximale[rn]?|höchste[rn]?|mehr) (?:leistung|power)|^(?:volle|maximale|mehr) (?:leistung|power)|(?:full|maximum|more) (?:power|performance)", t) \
            and not re.search(r"warum|wieso|why|bringt|does", t):
        return [("profile", {"to": "turbo"})], say("Profil Turbo.", "Profile Turbo.")

    # ----------------------------------------------------------- folders
    found = re.fullmatch(r"(?:öffne|zeig(?:e)?(?: mir)?|open|show(?: me)?) (?:den |die |das |the |my |meine[nr]? )?(?:ordner |folder )?(.+?)(?:-?ordner| folder)?", t)
    if found:
        for folder, pattern in FOLDERS.items():
            if re.fullmatch(pattern, found.group(1)):
                return [("folder", {"name": folder})], say("Bitte sehr.", "Here you are.")

    # ----------------------------------------------------------- opening
    if re.fullmatch(r"(?:schließe?|beende|close|quit)(?: das| the)? (?:programm|fenster|app|program|window|spiel|game)", t):
        return [("close", {})], say("Geschlossen.", "Closed.")
    # «mir den Browser aufmachen», after «kannst du».
    turned = re.fullmatch(r"(?:mir )?(.+?) (?:aufmachen|öffnen|starten|anmachen|zeigen)", t)
    if turned:
        t = "öffne " + turned.group(1)
    found = re.fullmatch(r"(?:öffne?|starte?|spiel(?:e|en)?|play|wechsle zu|switch to|zeig(?:e)?(?: mir)?|geh(?:e)? (?:zu|zur|auf)|mach|open|start|launch|show(?: me)?|go to)\s+(?:die |den |das |the |my |meine |mein )?(.+?)(?: auf| an| öffnen)?", t)
    if found:
        name = found.group(1)
        for page, pattern in PAGES.items():
            if re.fullmatch(rf"(?:{pattern})(?:[ -]?(?:seite|page|einstellungen|settings))?|(?:einstellungen (?:für|zu) |settings for )(?:{pattern})", name):
                return [("page", {"id": page})], say("Bitte sehr.", "Here you are.")
        found = program(name, context.get("programs", []))
        if found:
            return [("open", {"name": found})], say(f"{found} startet.", f"Starting {found}.")
    return None
