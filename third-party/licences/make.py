#!/usr/bin/env python3
"""Writes rust.txt, the licences of all Rust libraries inside the package.

usage: make.py [--check]

Most of them want their text to go along with the program. Where one can be
chosen, it is MIT. Libraries with the same text share it.
"""

import json
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
MIT = (HERE / "../../LICENSE").read_text().split("\n\n", 2)[2].strip()


def libraries():
    command = ["cargo", "metadata", "--format-version", "1", "--locked", "--filter-platform", "aarch64-unknown-linux-gnu"]
    data = json.loads(subprocess.run(command, cwd=HERE, check=True, stdout=subprocess.PIPE, text=True).stdout)
    packages = {p["id"]: p for p in data["packages"]}
    nodes = {n["id"]: n for n in data["resolve"]["nodes"]}
    own = set(data["workspace_members"])
    todo, seen = list(own), set()
    while todo:
        one = todo.pop()
        if one in seen:
            continue
        seen.add(one)
        # What is only used to build or to test does not go into the package.
        todo += [d["pkg"] for d in nodes[one]["deps"] if any(k["kind"] is None for k in d["dep_kinds"])]
    return sorted((packages[i] for i in seen - own), key=lambda p: (p["name"], p["version"]))


def tidy(text):
    lines = [line.rstrip() for line in text.replace("\r", "").replace("\f", "").split("\n")]
    return re.sub(r"\n{3,}", "\n\n", "\n".join(lines)).strip()


def texts(package):
    folder = Path(package["manifest_path"]).parent
    files = sorted(f for f in folder.iterdir() if f.is_file() and re.match(r"(?i)(licen[sc]e|copying|copyright|notice|unlicense)", f.name))
    licence = package["license"] or ""
    if re.search(r" OR |/", licence) and "MIT" in licence:
        files = [f for f in files if "mit" in f.name.lower()] or files
    if files:
        return [tidy(f.read_text(errors="replace")) for f in files]
    if "MIT" in licence:
        people = ", ".join(re.sub(r" *<.*?>", "", a) for a in package["authors"]) or f"the authors of {package['name']}"
        return [tidy(f"MIT License\n\nCopyright (c) {people}\n\n{MIT}")]
    sys.exit(f"{package['name']} {package['version']} ({licence}) has no text")


def main():
    shared = defaultdict(list)
    for package in libraries():
        for text in texts(package):
            shared[text].append(f"{package['name']} {package['version']} ({package['license']})")
    parts = [f"{chr(10).join(names)}\n\n{text}" for text, names in sorted(shared.items(), key=lambda e: e[1][0])]
    result = ("\n\n" + "//" * 20 + "\n\n").join(parts) + "\n"
    target = HERE / "rust.txt"
    if "--check" in sys.argv:
        if not target.exists() or target.read_text() != result:
            sys.exit("third-party/licences/rust.txt is not up to date, run make.py next to it")
        return
    target.write_text(result)
    print(f"{len(result)} bytes, {len(parts)} texts")


main()
