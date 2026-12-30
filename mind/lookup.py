"""Looks something up in the Wikipedia, only if the user has allowed it. Nothing
but the search term leaves the deck."""

import html
import json
import re
import urllib.error
import urllib.parse
import urllib.request

import store

LONGEST = 900


def _plain(text):
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", "", text or ""))).strip()


def wikipedia(term, german):
    """The beginning of the article that fits best, and the places where others
    mention the term, for the model to read."""
    term = re.sub(r"\s+", " ", term).strip()[:100]
    if not term:
        return "The search term is missing."
    query = {"action": "query", "format": "json", "formatversion": 2, "redirects": 1,
             "list": "search", "srsearch": term, "srlimit": 3, "srprop": "snippet",
             "generator": "search", "gsrsearch": term, "gsrlimit": 1, "prop": "extracts", "exintro": 1, "explaintext": 1}
    url = f"https://{'de' if german else 'en'}.wikipedia.org/w/api.php?{urllib.parse.urlencode(query)}"
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": store.AGENT}), timeout=8) as answer:
            return read(json.loads(answer.read(400_000)).get("query", {}))
    except (urllib.error.URLError, TimeoutError, OSError):
        return "The Wikipedia cannot be reached right now. Answer from what you know and say that you could not look it up."
    except (ValueError, AttributeError):
        return "Nothing useful came back."


def read(found):
    """What is worth reading of an answer."""
    lines = [f"… {_plain(hit.get('snippet'))} … ({hit.get('title')})" for hit in found.get("search", []) if hit.get("snippet")]
    begin = next((f"{page.get('title')}: {_plain(page.get('extract'))[:LONGEST]}" for page in found.get("pages", []) if page.get("extract")), "")
    return "\n".join([begin, *lines]).strip() or "The Wikipedia has nothing about it."
