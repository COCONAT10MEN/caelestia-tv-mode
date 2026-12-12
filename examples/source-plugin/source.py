#!/usr/bin/env python3
"""An example TV mode source plugin: a small library read from catalog.json.

To make your own, keep the commands and change where the data comes from: call your
server's API instead of reading catalog.json. Movies and shows each have their own
commands and their own ids (a movie and a show may both be "1"). TV mode runs:
    python3 source.py movies [<page>]      -> {"items": [movie, ...], "next": <page> | null}
    python3 source.py shows [<page>]       -> {"items": [show, ...], "next": <page> | null}
    python3 source.py movie <id>           -> one movie
    python3 source.py show <id>            -> one show, with its seasons and episodes
    python3 source.py stream movie <id>    -> {"url": ..., "headers": {}, "subtitles": []}
    python3 source.py stream episode <id>  -> the same, for an episode
and reads one JSON object from stdout. Errors: {"error": {"code": ..., "message": ...}}.
It only gets asked for the kinds its source.json lists. The full protocol is in
docs/source-plugins.md in TV mode's repository.
"""

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PAGE = 20


def answer(obj):
    print(json.dumps(obj))
    sys.exit(0)


def fail(code, message):
    answer({"error": {"code": code, "message": message}})


def load():
    try:
        with open(os.path.join(HERE, "catalog.json"), encoding="utf-8") as f:
            data = json.load(f)
        return data["movies"], data["shows"]
    except (OSError, ValueError, KeyError) as e:
        fail("failed", f"catalog.json can't be read: {e}")


def summary(item):
    # The list only needs what a cover shows; seasons come with "show".
    return {k: v for k, v in item.items() if k not in ("seasons", "url", "subtitles")}


def page_of(items, arg):
    page = int(arg) if arg and arg.isdigit() else 0
    chunk = items[page * PAGE:(page + 1) * PAGE]
    answer({"items": [summary(i) for i in chunk], "next": page + 1 if (page + 1) * PAGE < len(items) else None})


def video(v):
    if not v or not v.get("url"):
        fail("not_found", "No such video.")
    answer({"url": v["url"], "headers": {}, "subtitles": v.get("subtitles", [])})


def main():
    args = sys.argv[1:] + ["", "", ""]
    cmd, a, b = args[0], args[1], args[2]
    movies, shows = load()
    if cmd == "movies":
        page_of(movies, a)
    if cmd == "shows":
        page_of(shows, a)
    if cmd == "movie":
        found = next((m for m in movies if m["id"] == a), None)
        answer({k: v for k, v in found.items() if k != "url"}) if found else fail("not_found", "No such movie.")
    if cmd == "show":
        found = next((s for s in shows if s["id"] == a), None)
        answer(found) if found else fail("not_found", "No such show.")
    if cmd == "stream" and a == "movie":
        video(next((m for m in movies if m["id"] == b), None))
    if cmd == "stream" and a == "episode":
        video(next((e for s in shows for se in s.get("seasons", []) for e in se["episodes"] if e["id"] == b), None))
    fail("failed", f"Unknown command: {' '.join(sys.argv[1:])}")


if __name__ == "__main__":
    main()
