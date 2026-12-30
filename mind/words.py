"""Words in the language of the assistant, which may be another one than that of
the interface. So the interface only sends numbers and keys."""

import datetime

DAYS = (["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"],
        ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"])
MONTHS = (["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"],
          ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"])

# Up to which code of the World Meteorological Organization, the same as in
# Fmt.qml.
SKY = [(0, "klar", "clear"), (1, "überwiegend klar", "mostly clear"), (2, "teils bewölkt", "partly cloudy"), (3, "bedeckt", "overcast"), (48, "neblig", "foggy"),
       (55, "etwas Nieselregen", "drizzle"), (57, "gefrierender Regen", "freezing rain"), (64, "Regen", "rain"), (65, "starker Regen", "heavy rain"),
       (67, "gefrierender Regen", "freezing rain"), (74, "Schnee", "snow"), (75, "starker Schneefall", "heavy snow"), (77, "Schnee", "snow"),
       (82, "Schauer", "showers"), (86, "Schneeschauer", "snow showers"), (999, "Gewitter", "thunderstorms")]

# Why the interface has not done something. The last one is for the model, which
# puts it into words of its own.
REASONS = {
    "locked": ("Das Deck ist gesperrt.", "The deck is locked.", "The deck is locked."),
    "read-only": ("Ich darf gerade nur nachsehen, nichts ändern.", "I may only look at things right now, not change them.", "The user only allows looking, not doing."),
    "no-sound": ("Es gibt gerade kein Gerät für den Ton.", "There is no sound device.", "There is no sound device."),
    "no-brightness": ("Die Helligkeit dieses Bildschirms lässt sich nicht ändern.", "The brightness of this screen cannot be changed.", "The brightness of this screen cannot be changed."),
    "nothing-playing": ("Es läuft gerade nichts.", "Nothing is playing.", "Nothing is playing."),
    "no-lock": ("Das Deck lässt sich nicht sperren.", "The deck cannot be locked.", "The deck cannot be locked."),
    "lock-first": ("Sperre das Deck einmal über das Ausschaltmenü, dann kann ich es auch.", "Lock it once from the power menu, then I can do it as well.", "The user has to lock it once from the power menu."),
    "nothing-open": ("Es ist kein Programm offen.", "No program is open.", "No program is open."),
    "no-program": ("Dieses Programm finde ich nicht.", "I cannot find this program.", "There is no program with this name."),
    "no-answer": ("Die Oberfläche antwortet nicht.", "The interface does not answer.", "No answer from the interface."),
    "memory-off": ("Mein Gedächtnis ist ausgeschaltet.", "My memory is switched off.", "The memory is switched off."),
    "memory-empty": ("Was soll ich mir merken?", "What shall I remember?", "There is nothing to remember."),
    "memory-secret": ("Passwörter und PINs merke ich mir nicht. Die gehören in einen Passwort-Manager.", "I do not remember passwords and PINs. They belong in a password manager.",
                      "Passwords and PINs are not remembered."),
    "memory-full": ("Mein Gedächtnis ist voll. Lösche erst etwas auf der Seite.", "My memory is full. Delete something on the page first.", "The memory is full."),
    "no-bluetooth": ("Dafür finde ich kein bekanntes Gerät.", "I do not find a known device for that.", "There is no known device for that."),
    "one-window": ("Dafür müssen zwei Programme offen sein.", "That takes two open programs.", "That takes two open programs."),
    "impossible": ("Das geht nicht.", "That is not possible.", "This is not possible."),
}


def reason(key, german):
    """For the user, whatever the interface has said."""
    known = REASONS.get(key)
    return key if known is None else known[0 if german else 1]


def date(text, german):
    """2026-12-30 as somebody would say it."""
    try:
        day = datetime.date.fromisoformat(text)
    except (TypeError, ValueError):
        return text or ""
    name, month = DAYS[0 if german else 1][day.weekday()], MONTHS[0 if german else 1][day.month - 1]
    return f"{name}, {day.day}. {month} {day.year}" if german else f"{name}, {month} {day.day}, {day.year}"


def weather(day, tomorrow, german):
    """`day` has `code`, `low`, `high` and `rain`. `tomorrow` is true, false or
    the name of another day."""
    if not isinstance(day, dict) or "code" not in day:
        return day if isinstance(day, str) else ""
    sky = next((de if german else en) for code, de, en in SKY if day["code"] <= code)
    low, high, rain = (round(day.get(k) or 0) for k in ("low", "high", "rain"))
    if german:
        # «bewölkt» is an adjective, «Regen» is not.
        verb = ("wird" if tomorrow else "ist") if sky.islower() else "gibt"
        when = f"Am {tomorrow}" if isinstance(tomorrow, str) else "Morgen" if tomorrow else "Heute"
        return f"{when} {verb} es {sky}, {low} bis {high} Grad, Regenwahrscheinlichkeit {rain} Prozent."
    return f"{tomorrow if isinstance(tomorrow, str) else 'Tomorrow' if tomorrow else 'Today'}: {sky}, {low} to {high} degrees, {rain} percent chance of rain."
