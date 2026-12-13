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
    python3 source.py search <words> [<page>] -> {"items": [movie or show, each with its "kind"], "next": ...}
and reads one JSON object from stdout. Errors: {"error": {"code": ..., "message": ...}}.
It only gets asked for the kinds its source.json lists. The full protocol is in
docs/source-plugins.md in TV mode's repository.

Settings (source.json), the tab's filters and a title's options come in TV_OPTIONS, as
JSON: here the "order" filter sorts the library, "released" narrows lists and search,
and "subtitles" picks a title's subtitles.
"""

import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PAGE = 20
OPTIONS = json.loads(os.environ.get("TV_OPTIONS") or "{}")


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
    return {k: v for k, v in item.items() if k not in ("seasons", "url", "subtitles", "qualities")}


def filtered(items):
    when = OPTIONS.get("released")
    if when == "old":
        return [i for i in items if i.get("year", 0) < 2010]
    if when == "new":
        return [i for i in items if i.get("year", 0) >= 2010]
    return items


def page_of(items, arg):
    items = filtered(items)
    if OPTIONS.get("order") == "new":
        items = sorted(items, key=lambda i: -i.get("year", 0))
    page = int(arg) if arg and arg.isdigit() else 0
    chunk = items[page * PAGE:(page + 1) * PAGE]
    answer({"items": [summary(i) for i in chunk], "next": page + 1 if (page + 1) * PAGE < len(items) else None})


def full(item):
    # A title's own options: TV mode shows them on its page and sends the choice back.
    langs = sorted({s["lang"] for v in [item] + [e for se in item.get("seasons", []) for e in se["episodes"]]
                    for s in v.get("subtitles", [])})
    options = [{"id": "subtitles", "label": "Subtitles",
                "choices": [{"id": "off", "label": "Off"}] + [{"id": l, "label": l.upper()} for l in langs],
                "default": "en" if "en" in langs else langs[0]}] if langs else []
    return dict({k: v for k, v in item.items() if k not in ("url", "subtitles")}, options=options)


def video(v):
    if not v or not v.get("url"):
        fail("not_found", "No such video.")
    pick = OPTIONS.get("subtitles")
    subs = [s for s in v.get("subtitles", []) if pick in (None, s["lang"])]
    # Other resolutions, each its own file (Elephants Dream has three): the player and
    # downloads let you pick one.
    answer({"url": v["url"], "headers": {}, "subtitles": subs, "intro": v.get("intro"),
            "outro": v.get("outro"), "qualities": v.get("qualities", [])})


def search(movies, shows, words, arg):
    words = words.lower().split()
    hits = [dict(summary(i), kind=kind) for kind, items in (("movie", movies), ("show", shows))
            for i in filtered(items) if all(w in i["title"].lower() for w in words)]
    page = int(arg) if arg and arg.isdigit() else 0
    answer({"items": hits[page * PAGE:(page + 1) * PAGE], "next": page + 1 if (page + 1) * PAGE < len(hits) else None})


def rows(movies, shows):
    # The tab's rows, each item with its kind (like search).
    every = [dict(summary(i), kind="movie") for i in movies] + [dict(summary(i), kind="show") for i in shows]
    answer({"rows": [
        {"title": "Newest", "items": sorted(every, key=lambda i: -i.get("year", 0))[:10]},
        {"title": "Series", "items": [i for i in every if i["kind"] == "show"]},
        {"title": "Films", "items": [i for i in every if i["kind"] == "movie"]},
    ]})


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
        answer(full(found)) if found else fail("not_found", "No such movie.")
    if cmd == "show":
        found = next((s for s in shows if s["id"] == a), None)
        answer(full(found)) if found else fail("not_found", "No such show.")
    if cmd == "stream" and a == "movie":
        video(next((m for m in movies if m["id"] == b), None))
    if cmd == "stream" and a == "episode":
        video(next((e for s in shows for se in s.get("seasons", []) for e in se["episodes"] if e["id"] == b), None))
    if cmd == "rows":
        rows(movies, shows)
    if cmd == "search":
        search(movies, shows, a, b)
    fail("failed", f"Unknown command: {' '.join(sys.argv[1:])}")


if __name__ == "__main__":
    main()
