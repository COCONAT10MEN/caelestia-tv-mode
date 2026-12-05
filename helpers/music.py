#!/usr/bin/env python3
"""Music library for Caelestia TV Mode.

  music.py scan FOLDER [FOLDER ...]
      One JSON line: {"tracks": [{id, path, title, artist, album, albumArtist, track,
      disc, year, duration, cover}]}

Tags come from ffprobe; covers from the file's embedded picture or a cover.jpg /
folder.jpg next to it, saved small in ~/.cache/caelestia-tv-mode/music/. What was read
before is kept in an index (by path, size and modified time), so a rescan only reads
new or changed files.
"""

import hashlib
import json
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

AUDIO = {".mp3", ".flac", ".m4a", ".aac", ".ogg", ".oga", ".opus", ".wav", ".wma", ".alac", ".aiff", ".aif", ".ape", ".wv", ".mka"}
FOLDER_ART = ["cover.jpg", "cover.png", "folder.jpg", "folder.png", "front.jpg", "front.png", "album.jpg", "album.png", "artwork.jpg"]
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "caelestia-tv-mode", "music")
INDEX = os.path.join(CACHE, "index.json")
VERSION = 1


def h(s):
    return hashlib.sha1(s.encode("utf-8", "surrogateescape")).hexdigest()[:16]


def clean(s):
    s = (s or "").replace("﻿", "").replace("​", "").strip()
    return re.sub(r"\s+", " ", s)


JUNK = re.compile(r"\s*[\(\[]\s*(mp3|m4a|flac|aac|opus|\d{2,4}\s*k(bps)?|mp3[_ ]\d+k|official( music)? (video|audio|visualizer|lyric video)|lyrics?|audio|hq|hd|\d{3,4}p[^\)\]]*)\s*[\)\]]", re.I)


def title_from_name(path):
    name = os.path.splitext(os.path.basename(path))[0]
    name = JUNK.sub("", name)
    name = re.sub(r"^\s*\[[^\]]*\]\s*", "", name)          # "[NA] ..."
    name = re.sub(r"[_]+", " ", name)
    return clean(name)


def num(v):
    m = re.match(r"\s*(\d+)", str(v or ""))
    return int(m.group(1)) if m else 0


def probe(path):
    try:
        r = subprocess.run(
            ["ffprobe", "-v", "error", "-show_entries",
             "format=duration:format_tags:stream=index,codec_type:stream_disposition=attached_pic:stream_tags",
             "-of", "json", path],
            capture_output=True, text=True, timeout=20)
        j = json.loads(r.stdout or "{}")
    except (OSError, subprocess.TimeoutExpired, ValueError):
        return None
    fmt = j.get("format", {})
    tags = {k.lower(): v for k, v in (fmt.get("tags") or {}).items()}
    # Ogg/Opus keep their tags on the audio stream.
    pic = None
    for s in j.get("streams", []):
        if s.get("codec_type") == "audio":
            for k, v in (s.get("tags") or {}).items():
                tags.setdefault(k.lower(), v)
        elif s.get("codec_type") == "video" and (s.get("disposition") or {}).get("attached_pic"):
            pic = s.get("index")
    try:
        dur = float(fmt.get("duration") or 0)
    except ValueError:
        dur = 0
    return tags, dur, pic


def cover_for(path, pic, key):
    os.makedirs(CACHE, exist_ok=True)
    out = os.path.join(CACHE, key + ".jpg")
    if os.path.isfile(out):
        return out
    d = os.path.dirname(path)
    src = None
    if pic is None:
        try:
            names = {n.lower(): n for n in os.listdir(d)}
        except OSError:
            names = {}
        for n in FOLDER_ART:
            if n in names:
                src = os.path.join(d, names[n])
                break
        if not src:
            return ""
    cmd = ["ffmpeg", "-v", "error", "-y", "-i", src or path]
    if pic is not None and not src:
        cmd += ["-map", f"0:{pic}"]
    cmd += ["-frames:v", "1", "-vf", "scale='min(600,iw)':-2", "-q:v", "3", out]
    try:
        subprocess.run(cmd, capture_output=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired):
        return ""
    return out if os.path.isfile(out) else ""


def read_track(path, st):
    p = probe(path)
    if p is None:
        return None
    tags, dur, pic = p
    title = clean(tags.get("title")) or title_from_name(path)
    artist = clean(tags.get("artist"))
    album = clean(tags.get("album"))
    album_artist = clean(tags.get("album_artist") or tags.get("albumartist") or tags.get("album artist")) or artist
    # Singles often carry the artist or the title as their "album": not a real album.
    if album and (album.lower() == artist.lower() or album.lower() == title.lower()):
        album = ""
    year = num(tags.get("date") or tags.get("year"))
    if year > 9999:
        year = int(str(year)[:4])
    # Covers are shared per album, so one picture serves the whole album.
    art_key = h(f"{album_artist}|{album}") if album else h(path)
    return {
        "id": h(path),
        "path": path,
        "title": title,
        "artist": artist,
        "album": album,
        "albumArtist": album_artist,
        "track": num(tags.get("track")),
        "disc": num(tags.get("disc")),
        "year": year,
        "duration": round(dur, 2),
        "cover": cover_for(path, pic, art_key),
        "_m": [st.st_size, int(st.st_mtime)],
    }


def walk(folders):
    seen = set()
    for top in folders:
        top = os.path.realpath(os.path.expanduser(top))
        for d, dirs, files in os.walk(top, followlinks=True):
            dirs[:] = [x for x in dirs if not x.startswith(".")]
            for f in files:
                if os.path.splitext(f)[1].lower() in AUDIO and not f.startswith("."):
                    p = os.path.join(d, f)
                    if p not in seen:
                        seen.add(p)
                        yield p


def cmd_scan(folders):
    try:
        with open(INDEX, encoding="utf-8") as f:
            idx = json.load(f)
        if idx.get("v") != VERSION:
            idx = {}
    except (OSError, ValueError):
        idx = {}
    old = idx.get("tracks", {})
    out, todo = {}, []
    for p in walk(folders):
        try:
            st = os.stat(p)
        except OSError:
            continue
        t = old.get(p)
        if t and t.get("_m") == [st.st_size, int(st.st_mtime)] and (not t.get("cover") or os.path.isfile(t["cover"])):
            out[p] = t
        else:
            todo.append((p, st))
    with ThreadPoolExecutor(max_workers=min(8, (os.cpu_count() or 4))) as ex:
        for t in ex.map(lambda a: read_track(*a), todo):
            if t:
                out[t["path"]] = t
    os.makedirs(CACHE, exist_ok=True)
    tmp = INDEX + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump({"v": VERSION, "tracks": out}, f)
    os.replace(tmp, INDEX)
    tracks = sorted(out.values(), key=lambda t: (t["title"].lower(), t["artist"].lower()))
    print(json.dumps({"tracks": [{k: v for k, v in t.items() if k != "_m"} for t in tracks]},
                     ensure_ascii=False), flush=True)


def main():
    a = sys.argv[1:]
    if a[:1] == ["scan"]:
        cmd_scan([x for x in a[1:] if x])
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
