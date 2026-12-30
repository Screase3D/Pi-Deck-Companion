"""Numbers and abbreviations the way they are said. espeak-ng knows that for the
voices of Piper, those of Supertonic guess and get it wrong."""

import re

GERMAN = ["null", "ein", "zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun", "zehn", "elf", "zwölf", "dreizehn", "vierzehn", "fünfzehn", "sechzehn",
          "siebzehn", "achtzehn", "neunzehn"]
GERMAN_TENS = ["", "", "zwanzig", "dreißig", "vierzig", "fünfzig", "sechzig", "siebzig", "achtzig", "neunzig"]
ENGLISH = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen",
           "seventeen", "eighteen", "nineteen"]
ENGLISH_TENS = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
ENGLISH_ORDINALS = {"one": "first", "two": "second", "three": "third", "five": "fifth", "eight": "eighth", "nine": "ninth", "twelve": "twelfth"}
MONTHS = "Januar|Februar|März|April|Mai|Juni|Juli|August|September|Oktober|November|Dezember"
LETTERS = dict(zip("ABCDEFGHIJKLMNOPQRSTUVWXYZ", ("Ah", "Be", "Ce", "De", "Eh", "Ef", "Ge", "Ha", "Ih", "Jot", "Ka", "El", "Em", "En", "Oh", "Pe", "Ku", "Er", "Es", "Te", "Uh",
                                                      "Vau", "Weh", "Ix", "Ypsilon", "Zet")))
# Abbreviations that can be read as a word.
WORDS = {"RAM", "ROM", "NAS", "LED", "OLED", "LAN", "HATS", "TURBO"}


def german(number, one="eins"):
    def below(n, last):
        if n == 1:
            return last
        if n < 20:
            return GERMAN[n]
        if n < 100:
            return (GERMAN[n % 10] + "und" if n % 10 else "") + GERMAN_TENS[n // 10]
        return GERMAN[n // 100] + "hundert" + (below(n % 100, last) if n % 100 else "")
    if number < 1000:
        return below(number, one) if number else "null"
    if number < 10 ** 6:
        return below(number // 1000, "ein") + "tausend" + (below(number % 1000, one) if number % 1000 else "")
    millions, rest = divmod(number, 10 ** 6)
    return ("eine Million" if millions == 1 else german(millions) + " Millionen") + (" " + german(rest, one) if rest else "")


def english(number):
    def below(n):
        if n < 20:
            return ENGLISH[n]
        if n < 100:
            return ENGLISH_TENS[n // 10] + ("-" + ENGLISH[n % 10] if n % 10 else "")
        return ENGLISH[n // 100] + " hundred" + (" and " + below(n % 100) if n % 100 else "")
    if number < 1000:
        return below(number)
    for size, name in ((10 ** 6, "million"), (1000, "thousand")):
        if number >= size:
            return english(number // size) + " " + name + (" " + english(number % size) if number % size else "")
    return ""


def _german_day(number, ending):
    if number in (1, 3, 7, 8):
        return {1: "erst", 3: "dritt", 7: "siebt", 8: "acht"}[number] + ending
    return german(number) + ("t" if number < 20 else "st") + ending


def _english_day(number):
    head, dash, last = english(number).rpartition("-")
    last = ENGLISH_ORDINALS.get(last) or (last[:-1] + "ieth" if last.endswith("y") else last + "th")
    return head + dash + last


def _year(number, is_german):
    if 1100 <= number < 2000:
        head, rest = divmod(number, 100)
        if is_german:
            return german(head) + "hundert" + (german(rest) if rest else "")
        return english(head) + " " + (english(rest) if rest > 9 else "oh " + english(rest) if rest else "hundred")
    if not is_german and 2010 <= number < 2100:
        return "twenty " + english(number - 2000)
    return german(number) if is_german else english(number)


def spell(text, is_german):
    """The text without digits and without capitals nobody can read."""
    say = german if is_german else english
    single = (lambda n: german(n, "ein")) if is_german else english

    def clock(found):
        hour, minute = int(found[1]), int(found[2])
        if is_german:
            return single(hour) + " Uhr" + (" " + say(minute) if minute else "")
        return say(hour) + (" " + ("oh " if minute < 10 else "") + say(minute) if minute else " o'clock")

    text = re.sub(r"\b(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})\b", lambda m: (" Punkt " if is_german else " dot ").join(say(int(m[i])) for i in range(1, 5)), text)
    text = re.sub(r"\b([01]?\d|2[0-4]):([0-5]\d)\b(?: Uhr)?", clock, text)
    if is_german:
        text = re.sub(r"\b1 (?=(?:Minute|Stunde|Sekunde|Woche|Datei|Meldung|Frage)\b)", "eine ", text)
        text = re.sub(r"\b1 (?=[A-ZÄÖÜ])", "ein ", text)
        text = re.sub(r"\b([12]?\d|3[01]) ?Uhr\b", lambda m: single(int(m[1])) + " Uhr", text)
        # «der 30. Dezember», but «am 30. Dezember».
        text = re.sub(rf"\b(\w+ )?([12]?\d|3[01])\. ?(?=(?:{MONTHS})\b)",
                      lambda m: (m[1] or "") + _german_day(int(m[2]), "e" if (m[1] or "").strip().lower() in ("der", "die", "das") else "er" if not m[1] else "en") + " ", text)
    else:
        text = re.sub(r"\b([12]?\d|3[01])(?:st|nd|rd|th)\b", lambda m: _english_day(int(m[1])), text)
    # A year stands alone or behind a month.
    text = re.sub(r"\b(1[1-9]\d\d|20\d\d)\b(?![.,]\d|\s*(?:MB|GB|MHz|Meg|Gig|RPM|U/min))", lambda m: _year(int(m[1]), is_german), text)
    # 1.500 and 1,500 are the same, 2,4 and 2.4 as well.
    text = re.sub(r"\b(\d{1,3})((?:%s\d{3})+)\b" % (r"\." if is_german else ","), lambda m: m[1] + re.sub(r"\D", "", m[2]), text)
    text = re.sub(r"\b(\d+)[.,](\d+)\b", lambda m: say(int(m[1])) + (" Komma " if is_german else " point ") + " ".join(say(int(d)) for d in m[2]), text)
    text = re.sub(r"(?<![\w-])[-−](?=\d)", "minus ", text)
    text = re.sub(r"\d+", lambda m: " " + say(int(m[0])) + " " if len(m[0]) < 10 else " " + " ".join(say(int(d)) for d in m[0]) + " ", text)

    def letters(found):
        word = found[0]
        if word in WORDS or (len(word) > 3 and re.search("[AEIOUY]", word)):
            return word.capitalize()
        return "-".join(LETTERS[c] for c in word) if is_german else " ".join(word)
    text = re.sub(r"\b[A-Z]{2,6}\b", letters, text)
    return re.sub(r"\s+([.,!?;:])", r"\1", re.sub(r"[ \t]+", " ", text)).strip()
