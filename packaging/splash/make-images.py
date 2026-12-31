#!/usr/bin/env python3
"""Draws the pictures of the start screen. Needs Pillow and rsvg-convert, run
it from anywhere.

They are part of the repository, so nobody has to run this for a package."""

import string
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
FONTS = HERE.parent.parent / "ui/shell/fonts"
TEXT, ACCENT, EMPTY = "#FAF9F5", "#E8703A", "#3A3631"
# Leaning by twenty degrees, like everything in the logo.
LEAN = 0.364


def draw(name: str, width: float, height: float, content: str) -> None:
    text = f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}">{content}</svg>'
    file = HERE / name
    file.parent.mkdir(exist_ok=True)
    subprocess.run(["rsvg-convert", "-o", str(file)], input=text.encode(), check=True)


def slant(x: float, y: float, w: float, h: float, r: float) -> str:
    """A bar that leans to the right, with round corners."""
    return f'<g transform="translate({x + LEAN * h} {y}) skewX(-20)"><rect width="{w}" height="{h}" rx="{r}" ry="{r}" FILL/></g>'


def words(name: str, text: str, size: int, colour: str, closer: int = 3, font: str = "JetBrainsMono-ExtraBold.ttf") -> None:
    face = ImageFont.truetype(str(FONTS / font), size)
    steps = [face.getlength(letter) - closer for letter in text]
    picture = Image.new("RGBA", (int(sum(steps)) + 14, size * 2), (0, 0, 0, 0))
    x = 4.0
    for letter, step in zip(text, steps):
        ImageDraw.Draw(picture).text((x, 4), letter, font=face, fill=colour)
        x += step
    picture.crop(picture.getbbox()).save(HERE / name)


def strokes() -> None:
    w, h, r = 30, 128, 8
    fill = ('<defs><linearGradient id="g" x2="0" y2="1"><stop offset="0" stop-color="#FF9A66"/><stop offset="0.45" stop-color="#E8703A"/><stop offset="1" stop-color="#A9441C"/></linearGradient>'
            '<linearGradient id="e" x2="0" y2="1"><stop offset="0" stop-color="#FFE3D2" stop-opacity="0.9"/><stop offset="1" stop-color="#FFE3D2" stop-opacity="0"/></linearGradient></defs>')
    bar = slant(2, 2, w, h, r)
    draw("stroke.png", w + LEAN * h + 5, h + 4, fill + bar.replace("FILL", 'fill="url(#g)"') + bar.replace("FILL", 'fill="none" stroke="url(#e)" stroke-width="1.5"'))
    draw("glow.png", 460, 460, '<defs><radialGradient id="g"><stop offset="0" stop-color="#E8703A" stop-opacity="0.42"/><stop offset="0.4" stop-color="#E8703A" stop-opacity="0.15"/>'
         '<stop offset="1" stop-color="#E8703A" stop-opacity="0"/></radialGradient></defs><circle cx="230" cy="230" r="230" fill="url(#g)"/>')
    words("pi.png", "PI", 128, TEXT, 4)
    words("deck.png", "DECK", 128, TEXT, 4)
    for name, colour in [("tick-on.png", ACCENT), ("tick-off.png", EMPTY), ("tick-hot.png", "#FFD9C2")]:
        draw(name, 13, 16, slant(0.5, 0.5, 6, 15, 1.5).replace("FILL", f'fill="{colour}"'))


def bars() -> None:
    # Made larger, the round corners would not stay round.
    for name, colour in [("on", ACCENT), ("off", EMPTY)]:
        for k in range(1, 13):
            h = 14 + 12 * k
            draw(f"bar-{name}-{k}.png", 80, h + 2, slant(LEAN * (158 - h) / 2, 1, 11, h, 3).replace("FILL", f'fill="{colour}"'))


def letters() -> None:
    """One picture for each letter, the start screen has no fonts."""
    face = ImageFont.truetype(str(FONTS / "JetBrainsMono-Bold.ttf"), 17)
    for letter in string.ascii_letters + string.digits + "-_.@:/%~$[]()+,\\'!?=":
        picture = Image.new("RGBA", (10, 24), (0, 0, 0, 0))
        ImageDraw.Draw(picture).text((0, 1), letter, font=face, fill="#CDC7BB")
        (HERE / "letters").mkdir(exist_ok=True)
        picture.save(HERE / f"letters/{ord(letter)}.png")
    for name, text, colour in [("ok.png", "//", ACCENT), ("prompt.png", "deck:~$", ACCENT)]:
        picture = Image.new("RGBA", (int(face.getlength(text)) + 2, 24), (0, 0, 0, 0))
        ImageDraw.Draw(picture).text((0, 1), text, font=face, fill=colour)
        picture.save(HERE / name)
    draw("cursor.png", 10, 20, f'<rect width="10" height="20" fill="{ACCENT}"/>')


strokes()
bars()
letters()
