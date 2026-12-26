#!/usr/bin/env python3
"""Music library for Caelestia TV Mode.

  music.py scan FOLDER [FOLDER ...]
      One JSON line: {"tracks": [{id, path, title, artist, album, albumArtist, track,
      disc, year, genre, duration, cover, lyrics, online}]}
  music.py enrich
      Looks up what the files don't say (cover, album, year, genre) online, for the
      songs of the last scan. One JSON line: {"found": n}. Run scan again to see it.
  music.py lyrics PATH ARTIST TITLE ALBUM DURATION
      {"synced": [[seconds, line], ...] | null, "plain": str | null, "source": ...}
  music.py artist NAME
      {"name", "picture", "bio", "fans", "source"}

Where details come from, first that has it wins:
  1. the file's own tags (ffprobe), and an "Artist - Title" file name
  2. files next to it: cover.jpg / folder.jpg ..., Song.lrc / Song.txt lyrics
  3. free services that need no account or key: Deezer and iTunes (covers, album,
     year, genre, artist pictures), LRCLIB (lyrics, timed when it has them) and
     Wikipedia (about the artist). Only artist, title, album and length are sent.
Everything is cached in ~/.cache/caelestia-tv-mode/music/; misses are retried after two
weeks. What was read from files is kept in an index (by path, size and modified
time), so a rescan only reads new or changed files.
"""

import hashlib
import json
import os
import re
import subprocess
import sys
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

AUDIO = {".mp3", ".flac", ".m4a", ".aac", ".ogg", ".oga", ".opus", ".wav", ".wma", ".alac", ".aiff", ".aif", ".ape", ".wv", ".mka"}
FOLDER_ART = ["cover.jpg", "cover.png", "folder.jpg", "folder.png", "front.jpg", "front.png", "album.jpg", "album.png", "artwork.jpg"]
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "caelestia-tv-mode", "music")
INDEX = os.path.join(CACHE, "index.json")
ONLINE = os.path.join(CACHE, "online.json")
ARTISTS = os.path.join(CACHE, "artists.json")
LYRICS = os.path.join(CACHE, "lyrics")
VERSION = 2
RETRY = 14 * 86400
UA = {"User-Agent": "CaelestiaTVMode/1.7 (https://github.com/COCONAT10MEN/caelestia-tv-mode)",
      "Accept-Language": "en-US,en;q=0.9"}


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


def sidecar_lyrics(path):
    """Song.lrc / Song.txt next to Song.mp3 (any case), else a lyrics/ folder."""
    d, base = os.path.split(path)
    stem = os.path.splitext(base)[0].lower()
    for folder in (d, os.path.join(d, "lyrics"), os.path.join(d, "Lyrics")):
        try:
            names = os.listdir(folder)
        except OSError:
            continue
        for ext in (".lrc", ".txt"):
            for n in names:
                if n.lower() == stem + ext:
                    return os.path.join(folder, n)
    return ""


def tag_lyrics(tags):
    for k, v in tags.items():
        if (k.startswith("lyrics") or k.startswith("unsyncedlyrics") or k == "uslt") and isinstance(v, str) and v.strip():
            return v
    return ""


def read_track(path, st):
    p = probe(path)
    if p is None:
        return None
    tags, dur, pic = p
    title = clean(tags.get("title"))
    artist = clean(tags.get("artist"))
    if not title:
        # "Artist - Title.mp3", "01 - Title.mp3", "01. Artist - Title.mp3"
        name = title_from_name(path)
        name = re.sub(r"^\d{1,3}\s*[-.)_]\s*", "", name)
        m = re.match(r"^(.+?)\s+[-–—]\s+(.+)$", name)
        if m and not artist:
            artist, title = clean(m.group(1)), clean(m.group(2))
        else:
            title = name
    album = clean(tags.get("album"))
    album_artist = clean(tags.get("album_artist") or tags.get("albumartist") or tags.get("album artist")) or artist
    # Singles often carry the artist or the title as their "album": not a real album.
    if album and (album.lower() == artist.lower() or album.lower() == title.lower()):
        album = ""
    genre = clean(tags.get("genre"))
    year = num(tags.get("date") or tags.get("year") or tags.get("originaldate"))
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
        "genre": genre,
        "duration": round(dur, 2),
        "cover": cover_for(path, pic, art_key),
        "lyrics": "file" if sidecar_lyrics(path) else ("tags" if tag_lyrics(tags) else ""),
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
    online = load_json(ONLINE)
    tracks = []
    for t in sorted(out.values(), key=lambda t: (t["title"].lower(), t["artist"].lower())):
        t = {k: v for k, v in t.items() if k != "_m"}
        o = online.get(album_key(t)) or {}
        if o.get("found"):
            t["online"] = True
            if not t["cover"] and o.get("cover") and os.path.isfile(o["cover"]):
                t["cover"] = o["cover"]
            for k in ("album", "year", "genre"):
                if not t.get(k) and o.get(k):
                    t[k] = o[k]
            if not t["artist"] and o.get("artist"):
                t["artist"] = o["artist"]
                t["albumArtist"] = t["albumArtist"] or o["artist"]
        tracks.append(t)
    print(json.dumps({"tracks": tracks}, ensure_ascii=False), flush=True)


# ---------------------------------------------------------------- online

def load_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save_json(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False)
    os.replace(tmp, path)


def get(url, params=None, tries=2):
    if params:
        url += "?" + urllib.parse.urlencode(params)
    for n in range(tries):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=12) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            if e.code == 429:
                time.sleep(2 + n * 3)
                continue
            return None
        except (OSError, ValueError):
            if n + 1 < tries:
                time.sleep(1)
    return None


def download(url, out):
    try:
        req = urllib.request.Request(url, headers=UA)
        with urllib.request.urlopen(req, timeout=15) as r:
            data = r.read(8 * 1024 * 1024)
        if len(data) < 500:
            return ""
        tmp = out + ".part"
        with open(tmp, "wb") as f:
            f.write(data)
        os.replace(tmp, out)
        return out
    except (OSError, ValueError):
        return ""


def norm(s):
    s = (s or "").lower()
    s = re.sub(r"\s*[\(\[][^\)\]]*[\)\]]", "", s)          # (Remastered 2011), [Live]
    s = re.sub(r"\s+-\s+.*$", "", s)                         # " - Radio Edit"
    s = re.sub(r"\b(feat|ft)\.?\b.*$", "", s)
    return re.sub(r"[^\w]+", "", s)


def first_artist(a):
    return re.split(r"\s*(?:,|&|;|\bx\b|\bfeat\.?|\bft\.?)\s*", a or "", flags=re.I)[0].strip()


def album_key(t):
    """One lookup per album (or per loose song)."""
    if t.get("album"):
        return "a:" + h(((t.get("albumArtist") or t.get("artist") or "").lower()) + "|" + t["album"].lower())
    return "t:" + t["id"]


def same(a, b):
    a, b = norm(a), norm(b)
    return bool(a) and bool(b) and (a == b or (len(a) > 3 and (a in b or b in a)))


def deezer(t):
    artist, title, album = first_artist(t.get("artist")), t.get("title"), t.get("album")
    if artist:
        q = f'artist:"{artist}" track:"{title}"'
    else:
        q = title
    j = get("https://api.deezer.com/search", {"q": q, "limit": 10})
    best = None
    for d in (j or {}).get("data") or []:
        if not same(d.get("title"), title) and not same(d.get("title_short"), title):
            continue
        if artist and not same(d.get("artist", {}).get("name"), artist):
            continue
        dur_ok = not t.get("duration") or abs((d.get("duration") or 0) - t["duration"]) <= (4 if artist else 2)
        if not artist and not dur_ok:
            continue
        score = (2 if album and same(d.get("album", {}).get("title"), album) else 0) + (1 if dur_ok else 0)
        if best is None or score > best[0]:
            best = (score, d)
    if not best:
        return None
    d = best[1]
    al = d.get("album") or {}
    r = {"artist": d.get("artist", {}).get("name", ""), "album": al.get("title", ""),
         "coverUrl": al.get("cover_xl") or al.get("cover_big") or "", "source": "Deezer"}
    if al.get("id"):
        a = get(f"https://api.deezer.com/album/{al['id']}") or {}
        r["year"] = num(a.get("release_date"))
        g = ((a.get("genres") or {}).get("data") or [])
        r["genre"] = g[0]["name"] if g else ""
    # A song found on a different album: keep the file's album, still use the picture
    # only if the file has no album of its own.
    if album and not same(r["album"], album):
        r["album"] = ""
        r["year"] = 0
        if best[0] < 1:
            r["coverUrl"] = ""
    return r


def itunes(t):
    artist, title = first_artist(t.get("artist")), t.get("title")
    j = get("https://itunes.apple.com/search", {"term": f"{artist} {title}".strip(), "media": "music", "entity": "song", "limit": 10})
    for d in (j or {}).get("results") or []:
        if not same(d.get("trackName"), title):
            continue
        if artist and not same(d.get("artistName"), artist):
            continue
        if not artist and t.get("duration") and abs((d.get("trackTimeMillis") or 0) / 1000 - t["duration"]) > 2:
            continue
        art = (d.get("artworkUrl100") or "").replace("100x100bb", "1000x1000bb")
        album = d.get("collectionName", "")
        if t.get("album") and not same(album, t["album"]):
            album = ""
        return {"artist": d.get("artistName", ""), "album": album, "coverUrl": art,
                "year": num(d.get("releaseDate")) if album else 0, "genre": d.get("primaryGenreName", ""), "source": "iTunes"}
    return None


def cmd_enrich(limit=300):
    idx = load_json(INDEX).get("tracks", {})
    online = load_json(ONLINE)
    now = time.time()
    todo = {}
    for t in idx.values():
        t = dict(t, id=t.get("id") or h(t["path"]))
        need = not t.get("cover") or not t.get("album") or not t.get("year") or not t.get("genre") or not t.get("artist")
        if not need or not t.get("title"):
            continue
        k = album_key(t)
        o = online.get(k)
        if o and (o.get("found") or now - o.get("tried", 0) < RETRY):
            continue
        todo.setdefault(k, t)
    found = 0
    os.makedirs(os.path.join(CACHE, "online"), exist_ok=True)
    for n, (k, t) in enumerate(list(todo.items())[:limit]):
        r = deezer(t) or itunes(t)
        entry = {"tried": now, "found": bool(r)}
        if r:
            found += 1
            cover = ""
            if r.get("coverUrl"):
                cover = download(r["coverUrl"], os.path.join(CACHE, "online", k.replace(":", "_") + ".jpg"))
            entry.update({"cover": cover, "album": r.get("album", ""), "year": r.get("year", 0),
                          "genre": r.get("genre", ""), "artist": r.get("artist", ""), "source": r["source"]})
        online[k] = entry
        if n % 10 == 9:
            save_json(ONLINE, online)
        time.sleep(0.25)          # Deezer allows 50 requests in 5 seconds
    save_json(ONLINE, online)
    print(json.dumps({"found": found, "looked": min(len(todo), limit)}), flush=True)


# ---------------------------------------------------------------- lyrics

LRC_TIME = re.compile(r"\[(\d+):(\d+(?:[.:]\d+)?)\]")


def parse_lrc(text):
    """[mm:ss.xx] lines -> [[sec, line], ...] (None when not timed), and plain text."""
    synced, plain = [], []
    offset = 0.0
    for raw in text.replace("\r", "").split("\n"):
        m = re.match(r"^\[offset:\s*([+-]?\d+)\]", raw.strip(), re.I)
        if m:
            offset = int(m.group(1)) / 1000
            continue
        if re.match(r"^\[(ar|ti|al|by|au|length|re|ve|#):", raw.strip(), re.I):
            continue
        times = LRC_TIME.findall(raw)
        line = LRC_TIME.sub("", raw)
        line = re.sub(r"<\d+:\d+(?:\.\d+)?>", "", line).strip()      # word timings
        for mm, ss in times:
            synced.append([round(int(mm) * 60 + float(ss.replace(":", ".")) - offset, 2), line])
        plain.append(line)
    synced.sort(key=lambda x: x[0])
    text_plain = "\n".join(plain).strip()
    text_plain = re.sub(r"\n{3,}", "\n\n", text_plain)
    return (synced or None), (text_plain or None)


def read_text(path):
    raw = open(path, "rb").read(512 * 1024)
    for enc in ("utf-8-sig", "utf-16", "cp1252", "latin-1"):
        try:
            s = raw.decode(enc)
            if enc == "utf-16" and not raw.startswith((b"\xff\xfe", b"\xfe\xff")):
                continue
            return s
        except UnicodeDecodeError:
            continue
    return raw.decode("utf-8", "replace")


def cmd_lyrics(path, artist, title, album, duration):
    os.makedirs(LYRICS, exist_ok=True)
    side = sidecar_lyrics(path)
    if side:
        synced, plain = parse_lrc(read_text(side))
        return {"synced": synced, "plain": plain, "source": os.path.basename(side)}
    p = probe(path)
    if p:
        text = tag_lyrics(p[0])
        if text:
            synced, plain = parse_lrc(text)
            return {"synced": synced, "plain": plain, "source": "tags"}
    cache = os.path.join(LYRICS, h(f"{artist}|{title}|{album}".lower()) + ".json")
    c = load_json(cache)
    if c and (c.get("synced") or c.get("plain") or time.time() - c.get("tried", 0) < RETRY):
        return c
    if not title or os.environ.get("TV_MUSIC_OFFLINE") == "1":
        return {"synced": None, "plain": None, "source": ""}
    a = first_artist(artist)
    d = float(duration or 0)
    j = None
    if a:
        q = {"artist_name": a, "track_name": title}
        if album:
            q["album_name"] = album
        if d:
            q["duration"] = round(d)
        j = get("https://lrclib.net/api/get", q)
        if not j and album:
            q.pop("album_name")
            j = get("https://lrclib.net/api/get", q)
    if not j:
        res = get("https://lrclib.net/api/search", {"track_name": title, **({"artist_name": a} if a else {})}) or []
        res = [r for r in res if same(r.get("trackName"), title) and (not a or same(r.get("artistName"), a))
               and (not d or abs((r.get("duration") or 0) - d) <= 3)]
        res.sort(key=lambda r: (not r.get("syncedLyrics"), abs((r.get("duration") or 0) - d)))
        j = res[0] if res else None
    out = {"synced": None, "plain": None, "source": "LRCLIB" if j else "", "tried": time.time()}
    if j:
        if j.get("instrumental"):
            out["instrumental"] = True
        if j.get("syncedLyrics"):
            out["synced"], out["plain"] = parse_lrc(j["syncedLyrics"])
        if j.get("plainLyrics"):
            out["plain"] = j["plainLyrics"].strip()
    save_json(cache, out)
    return out


# ---------------------------------------------------------------- artists

MUSICAL = re.compile(r"\b(band|singer|rapper|musician|duo|trio|group|dj|producer|composer|songwriter|"
                     r"vocalist|guitarist|pianist|orchestra|ensemble|artist|record producer|music)\b", re.I)


def wikipedia(name):
    for title in (name, f"{name} (band)", f"{name} (musician)", f"{name} (singer)", f"{name} (rapper)"):
        j = get("https://en.wikipedia.org/api/rest_v1/page/summary/" + urllib.parse.quote(title.replace(" ", "_")), tries=1)
        # (a singer without a page can lead to the page of a song)
        if not j or j.get("type") == "disambiguation" or not same(re.sub(r"\s*\(.*", "", j.get("title") or ""), name):
            continue
        if MUSICAL.search(j.get("description") or "") or MUSICAL.search((j.get("extract") or "")[:200]):
            return {"bio": j.get("extract", ""), "about": j.get("description", ""),
                    "image": (j.get("originalimage") or j.get("thumbnail") or {}).get("source", "")}
    return None


def cmd_artist(name):
    cache = load_json(ARTISTS)
    k = name.lower().strip()
    c = cache.get(k)
    if c and (c.get("picture") or c.get("bio") or time.time() - c.get("tried", 0) < RETRY):
        return c
    out = {"name": name, "picture": "", "bio": "", "about": "", "fans": 0, "source": "", "tried": time.time()}
    if os.environ.get("TV_MUSIC_OFFLINE") != "1":
        os.makedirs(os.path.join(CACHE, "artists"), exist_ok=True)
        j = get("https://api.deezer.com/search/artist", {"q": name, "limit": 5}) or {}
        for d in j.get("data") or []:
            if same(d.get("name"), name):
                url = d.get("picture_xl") or d.get("picture_big") or ""
                # Deezer's stand-in picture for artists without one.
                if url and "/artist//" not in url:
                    out["picture"] = download(url, os.path.join(CACHE, "artists", h(k) + ".jpg"))
                out["fans"] = d.get("nb_fan") or 0
                out["source"] = "Deezer"
                break
        w = wikipedia(name)
        if w:
            out["bio"], out["about"] = w["bio"], w["about"]
            if not out["picture"] and w["image"]:
                out["picture"] = download(w["image"], os.path.join(CACHE, "artists", h(k) + ".jpg"))
            out["source"] = (out["source"] + " · Wikipedia").strip(" ·")
    cache[k] = out
    save_json(ARTISTS, cache)
    return out


def main():
    a = sys.argv[1:]
    if a[:1] == ["scan"]:
        cmd_scan([x for x in a[1:] if x])
        return 0
    if a[:1] == ["enrich"]:
        cmd_enrich()
        return 0
    if a[:1] == ["lyrics"] and len(a) >= 3:
        a += [""] * 6
        print(json.dumps(cmd_lyrics(a[1], a[2], a[3], a[4], a[5] or 0), ensure_ascii=False), flush=True)
        return 0
    if a[:1] == ["artist"] and len(a) >= 2:
        print(json.dumps(cmd_artist(a[1]), ensure_ascii=False), flush=True)
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
