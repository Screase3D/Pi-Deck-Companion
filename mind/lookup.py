"""Looks something up in the Wikipedia, only if the user has allowed it. Nothing
but the search term leaves the deck."""

import json
import re
import urllib.error
import urllib.parse
import urllib.request

import store

LONGEST = 1400


def wikipedia(term, german):
    """The beginning of the articles that fit best, for the model to read."""
    term = re.sub(r"\s+", " ", term).strip()[:100]
    if not term:
        return "The search term is missing."
    query = {"action": "query", "format": "json", "formatversion": 2, "generator": "search", "gsrsearch": term, "gsrlimit": 2, "prop": "extracts", "exintro": 1,
             "explaintext": 1, "exlimit": 2, "redirects": 1}
    url = f"https://{'de' if german else 'en'}.wikipedia.org/w/api.php?{urllib.parse.urlencode(query)}"
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": store.AGENT}), timeout=8) as answer:
            pages = json.loads(answer.read(400_000)).get("query", {}).get("pages", [])
    except (urllib.error.URLError, TimeoutError, OSError):
        return "The Wikipedia cannot be reached right now. Answer from what you know and say that you could not look it up."
    except ValueError:
        return "Nothing useful came back."
    texts = [f"{p.get('title')}: {re.sub(r'\s+', ' ', p.get('extract') or '')}" for p in sorted(pages, key=lambda p: p.get("index", 9)) if p.get("extract")]
    if not texts:
        return "The Wikipedia has nothing about it."
    best = texts[0][:LONGEST]
    return best + (f"\n{texts[1][:LONGEST - len(best)]}" if len(texts) > 1 and len(best) < LONGEST - 200 else "")
