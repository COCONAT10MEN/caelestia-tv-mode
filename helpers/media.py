#!/usr/bin/env python3
"""Builds Watch library entries for Caelestia TV Mode.

    media.py build   (JSON request on stdin, JSON entry on stdout)

Request: { "kind": "movie" | "show" | "", "title": "", "source": "file" | "link",
           "value": "<path or URL>", "fetch": true, "key": "<TMDB key>",
           "cover": "", "backdrop": "", "id": "" }

* Local file -> a movie (or a one-episode show).
* Local folder -> a show: episodes found by SxxEyy / 1x02 / "Season N" names,
  or a movie when it holds a single video.
* Link -> played through mpv (yt-dlp for sites); a playlist link becomes a show
  when yt-dlp is installed.
* Thumbnails come from the videos themselves (ffmpegthumbnailer); covers,
  backdrops, descriptions and episode names from TMDB when a key is set.

Nothing here is required: every step that fails just leaves its field empty.
"""

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import urllib.parse
import urllib.request

CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "caelestia-tv-mode", "media")
VIDEO = {".mkv", ".mp4", ".m4v", ".avi", ".mov", ".webm", ".wmv", ".flv", ".ts", ".m2ts", ".mpg", ".mpeg", ".ogv"}
UA = "caelestia-tv-mode/1.1"


def h(s):
    return hashlib.sha1(s.encode()).hexdigest()[:16]


def run(cmd, timeout=60):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.SubprocessError):
        return None


def duration(path):
    if not shutil.which("ffprobe"):
        return 0
    r = run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path], 20)
    try:
        return int(float(r.stdout.strip()))
    except (AttributeError, ValueError):
        return 0


def thumb(path, size, at="18%"):
    """A frame from the video, cached by path, size and file time."""
    if not shutil.which("ffmpegthumbnailer"):
        return ""
    try:
        st = os.stat(path)
    except OSError:
        return ""
    out = os.path.join(CACHE, "thumbs", f"{h(path + str(st.st_mtime))}-{size}.jpg")
    if os.path.exists(out):
        return out
    os.makedirs(os.path.dirname(out), exist_ok=True)
    run(["ffmpegthumbnailer", "-i", path, "-o", out, "-s", str(size), "-t", at, "-q", "8"], 60)
    return out if os.path.exists(out) else ""


def download(url, name):
    if not url:
        return ""
    out = os.path.join(CACHE, "art", name)
    if os.path.exists(out):
        return out
    os.makedirs(os.path.dirname(out), exist_ok=True)
    try:
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        with urllib.request.urlopen(req, timeout=20) as r, open(out + ".part", "wb") as f:
            shutil.copyfileobj(r, f)
        os.replace(out + ".part", out)
        return out
    except OSError:
        return ""


# ---------------------------------------------------------------- names

SXE = [
    re.compile(r"[Ss](\d{1,2})[ ._-]?[Ee](\d{1,3})"),
    re.compile(r"\b(\d{1,2})x(\d{2,3})\b"),
]
YEAR = re.compile(r"[\[(. _-]((?:19|20)\d{2})[\]). _-]?")


def clean(name):
    """'Harbor.Lights.2019.1080p.WEB' -> 'Harbor Lights'."""
    name = os.path.splitext(name)[0] if os.path.splitext(name)[1].lower() in VIDEO else name
    name = re.sub(r"\[[^\]]*\]", " ", name)
    m = YEAR.search(" " + name + " ")
    if m:
        name = (" " + name + " ")[: m.start()]
    name = re.split(r"\b(?:2160p|1080p|720p|480p|4k|uhd|bluray|blu-ray|web-?dl|webrip|hdtv|x264|x265|h264|h265|hevc|remux)\b", name, flags=re.I)[0]
    name = re.sub(r"[._]+", " ", name)
    return re.sub(r"\s+", " ", name).strip(" -")


def year_of(name):
    m = YEAR.search(" " + name + " ")
    return int(m.group(1)) if m else 0


def episode_of(path, root):
    rel = os.path.relpath(path, root)
    base = os.path.basename(path)
    for rx in SXE:
        m = rx.search(base)
        if m:
            title = base[m.end():]
            title = clean(title) if title else ""
            return int(m.group(1)), int(m.group(2)), title
    season = 1
    for part in rel.split(os.sep)[:-1]:
        m = re.search(r"(?:season|series|s)\s*(\d{1,2})", part, re.I)
        if m:
            season = int(m.group(1))
    m = re.search(r"(?:^|\D)(?:e|ep|episode)?\s*(\d{1,3})(?:\D|$)", os.path.splitext(base)[0], re.I)
    return season, int(m.group(1)) if m else 0, ""


def videos(folder):
    out = []
    for d, dirs, files in os.walk(folder):
        dirs[:] = sorted(x for x in dirs if not x.startswith(".") and x.lower() not in ("sample", "samples", "extras", "featurettes"))
        for f in files:
            if os.path.splitext(f)[1].lower() in VIDEO and "sample" not in f.lower():
                out.append(os.path.join(d, f))
    return sorted(out)


# ---------------------------------------------------------------- TMDB

def tmdb(path, key, **params):
    if not key:
        return None
    headers = {"User-Agent": UA, "Accept": "application/json"}
    if len(key) > 40:  # a v4 read access token
        headers["Authorization"] = "Bearer " + key
    else:
        params["api_key"] = key
    url = "https://api.themoviedb.org/3/" + path + "?" + urllib.parse.urlencode(params)
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=15) as r:
            return json.load(r)
    except (OSError, ValueError):
        return None


IMG = "https://image.tmdb.org/t/p/"


def fetch(entry, key):
    kind = "tv" if entry["kind"] == "show" else "movie"
    params = {"query": entry["title"], "include_adult": "false"}
    if entry.get("year"):
        params["year" if kind == "movie" else "first_air_date_year"] = entry["year"]
    res = tmdb(f"search/{kind}", key, **params)
    hits = (res or {}).get("results") or []
    if not hits and entry.get("year"):
        params.pop("year", None)
        params.pop("first_air_date_year", None)
        hits = (tmdb(f"search/{kind}", key, **params) or {}).get("results") or []
    if not hits:
        return
    hit = hits[0]
    info = tmdb(f"{kind}/{hit['id']}", key) or hit
    entry["tmdb"] = hit["id"]
    entry["title"] = info.get("title") or info.get("name") or entry["title"]
    date = info.get("release_date") or info.get("first_air_date") or ""
    if date[:4].isdigit():
        entry["year"] = int(date[:4])
    entry["description"] = info.get("overview") or entry.get("description", "")
    entry["genres"] = [g["name"] for g in info.get("genres", [])][:3]
    if kind == "movie" and info.get("runtime"):
        entry["runtime"] = info["runtime"] * 60
    if info.get("poster_path") and not entry.get("coverSet"):
        entry["cover"] = download(IMG + "w500" + info["poster_path"], f"{kind}-{hit['id']}-cover.jpg") or entry.get("cover", "")
    if info.get("backdrop_path") and not entry.get("backdropSet"):
        entry["backdrop"] = download(IMG + "w1280" + info["backdrop_path"], f"{kind}-{hit['id']}-backdrop.jpg") or entry.get("backdrop", "")
    if kind == "tv":
        for season in entry.get("seasons", []):
            data = tmdb(f"tv/{hit['id']}/season/{season['number']}", key)
            if not data:
                continue
            names = {e["episode_number"]: e for e in data.get("episodes", [])}
            sname = (data.get("name") or "").strip()
            if sname and not re.fullmatch(r"(Season|Series|Part)\s*\d+", sname, re.I) and sname.lower() != "specials":
                season["name"] = sname
            if data.get("poster_path"):
                season["poster"] = download(IMG + "w342" + data["poster_path"], f"tv-{hit['id']}-s{season['number']}-poster.jpg")
            for ep in season["episodes"]:
                e = names.get(ep["number"])
                if not e:
                    continue
                if e.get("name"):
                    ep["title"] = e["name"]
                if e.get("overview"):
                    ep["description"] = e["overview"]
                if e.get("still_path") and not ep.get("thumb"):
                    ep["thumb"] = download(IMG + "w300" + e["still_path"], f"tv-{hit['id']}-{season['number']}-{ep['number']}.jpg")
                if e.get("runtime") and not ep.get("runtime"):
                    ep["runtime"] = e["runtime"] * 60


# ---------------------------------------------------------------- sources

def from_folder(entry, folder):
    files = videos(folder)
    if not files:
        raise SystemExit(json.dumps({"error": "No videos in that folder."}))
    name = os.path.basename(folder.rstrip("/"))
    # "Harbor.Lights.S01E01.mkv": the part before SxxEyy names the show.
    prefixes = set()
    for f in files:
        m = SXE[0].search(os.path.basename(f))
        if m and m.start() > 1:
            prefixes.add(clean(os.path.basename(f)[: m.start()]).lower())
    if len(prefixes) == 1:
        first = next(os.path.basename(f) for f in files if SXE[0].search(os.path.basename(f)))
        name = first[: SXE[0].search(first).start()]
    entry["title"] = entry["title"] or clean(name)
    entry["year"] = entry.get("year") or year_of(name)
    if entry["kind"] == "movie" or (not entry["kind"] and len(files) == 1):
        biggest = max(files, key=lambda p: os.path.getsize(p))
        return from_file(entry, biggest, keep_title=True)
    entry["kind"] = "show"
    seasons = {}
    for i, f in enumerate(files):
        s, e, t = episode_of(f, folder)
        seasons.setdefault(s, []).append({"number": e or i + 1, "title": t, "path": f})
    entry["seasons"] = []
    for s in sorted(seasons):
        eps = sorted(seasons[s], key=lambda x: x["number"])
        for ep in eps:
            ep["id"] = f"{entry['id']}:{s}:{ep['number']}"
            ep["source"] = "local"
            ep["runtime"] = duration(ep["path"])
            ep["thumb"] = thumb(ep["path"], 640)
            ep["title"] = ep["title"] or f"Episode {ep['number']}"
        entry["seasons"].append({"number": s, "episodes": eps})
    first = entry["seasons"][0]["episodes"][0]["path"]
    entry["backdrop"] = entry.get("backdrop") or thumb(first, 1920, "30%")
    return entry


def from_file(entry, path, keep_title=False):
    name = os.path.basename(path)
    if not keep_title:
        entry["title"] = entry["title"] or clean(name)
        entry["year"] = entry.get("year") or year_of(name)
    if entry["kind"] == "show":
        s, e, t = episode_of(path, os.path.dirname(path))
        ep = {"id": f"{entry['id']}:{s}:{e or 1}", "number": e or 1, "title": t or entry["title"], "path": path,
              "source": "local", "runtime": duration(path), "thumb": thumb(path, 640)}
        entry["seasons"] = [{"number": s, "episodes": [ep]}]
        entry["backdrop"] = entry.get("backdrop") or thumb(path, 1920, "30%")
        return entry
    entry["kind"] = "movie"
    entry["path"] = path
    entry["source"] = "local"
    entry["runtime"] = duration(path)
    entry["backdrop"] = entry.get("backdrop") or thumb(path, 1920, "25%")
    return entry


def from_link(entry, url):
    entry["source"] = "link"
    info = None
    if shutil.which("yt-dlp"):
        r = run(["yt-dlp", "-J", "--flat-playlist", "--no-warnings", url], 60)
        try:
            info = json.loads(r.stdout) if r and r.returncode == 0 else None
        except ValueError:
            info = None
    if info and info.get("_type") == "playlist" and info.get("entries") and entry["kind"] != "movie":
        entry["kind"] = "show"
        entry["title"] = entry["title"] or info.get("title") or url
        eps = []
        for i, e in enumerate(info["entries"], 1):
            link = e.get("url") or e.get("webpage_url") or ""
            if link and not link.startswith("http"):
                link = f"https://www.youtube.com/watch?v={link}"
            thumbs = e.get("thumbnails") or []
            eps.append({"id": f"{entry['id']}:1:{i}", "number": i, "title": e.get("title") or f"Episode {i}",
                        "url": link, "source": "link", "runtime": int(e.get("duration") or 0),
                        "thumb": download(thumbs[-1]["url"], f"yt-{h(link)}.jpg") if thumbs else ""})
        entry["seasons"] = [{"number": 1, "episodes": eps}]
        return entry
    if info:
        entry["title"] = entry["title"] or info.get("title") or url
        entry["description"] = entry.get("description") or (info.get("description") or "")[:600]
        entry["runtime"] = int(info.get("duration") or 0)
        if info.get("thumbnail") and not entry.get("backdrop"):
            entry["backdrop"] = download(info["thumbnail"], f"yt-{h(url)}.jpg")
        if info.get("upload_date", "")[:4].isdigit():
            entry["year"] = int(info["upload_date"][:4])
    entry["title"] = entry["title"] or urllib.parse.urlparse(url).netloc or url
    if entry["kind"] == "show":
        entry["seasons"] = [{"number": 1, "episodes": [{"id": f"{entry['id']}:1:1", "number": 1, "title": entry["title"],
                                                        "url": url, "source": "link", "runtime": entry.get("runtime", 0),
                                                        "thumb": entry.get("backdrop", "")}]}]
    else:
        entry["kind"] = "movie"
        entry["url"] = url
    return entry


def build(req):
    value = os.path.expanduser((req.get("value") or "").strip())
    entry = {
        "id": req.get("id") or ("m:" if req.get("kind") == "movie" else "s:") + h(value + str(req.get("kind"))),
        "kind": req.get("kind") or "",
        "title": (req.get("title") or "").strip(),
        "year": 0,
        "description": "",
        "cover": req.get("cover") or "",
        "backdrop": req.get("backdrop") or "",
        "coverSet": bool(req.get("cover")),
        "backdropSet": bool(req.get("backdrop")),
    }
    if req.get("source") == "link":
        from_link(entry, value)
    elif os.path.isdir(value):
        from_folder(entry, value)
    elif os.path.isfile(value):
        from_file(entry, value)
    else:
        raise SystemExit(json.dumps({"error": "That file or folder doesn't exist."}))
    if not entry["id"].startswith(("m:", "s:")) or entry["id"][0] != entry["kind"][0]:
        old = entry["id"]
        entry["id"] = ("m:" if entry["kind"] == "movie" else "s:") + old.split(":", 1)[-1]
        for s in entry.get("seasons", []):
            for ep in s["episodes"]:
                ep["id"] = ep["id"].replace(old, entry["id"], 1)
    if req.get("fetch") and req.get("key"):
        fetch(entry, req["key"])
    entry.pop("coverSet", None)
    entry.pop("backdropSet", None)
    entry["added"] = int(__import__("time").time())
    return entry


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "build":
        print(json.dumps(build(json.load(sys.stdin))))
    else:
        print(__doc__)
