#!/usr/bin/env python3
"""Finds movies and shows in folders for Caelestia TV Mode, matches them with TMDB,
and turns what the user confirmed into Watch library entries.

    scan.py scan      request on stdin -> progress lines, then {"e": "result", "items": [...]}
    scan.py search    {"kind", "query", "year", "key"} -> {"results": [...]}
    scan.py match     {"item", "tmdb", "key"} -> {"item": ...}   (re-match one candidate)
    scan.py finalize  {"items": [...], "key"} -> progress lines, then {"e": "done", "entries": [...]}
    scan.py seasons   {"shows": [{"id", "tmdb", "numbers"}], "key"} -> {"shows": {id: {n: {"name", "poster"}}}}

Scan request:
    {"kind": "movie" | "show" | "auto", "paths": [folder or file, ...], "key": "<TMDB key>",
     "known": [paths already in the library], "ignore": [paths to leave out],
     "exclude": [folders to skip, e.g. the movies folder inside the shows folder]}

A candidate is a library entry plus what the review screen needs:
    confidence "sure" | "likely" | "unsure", notes [str], alternatives [{id, title, year,
    poster}], guess {title, year} (what the files said), include (bool).

How shows are read (what a person would look at):
  * the season: "S01E02", "1x02", "Season 2", "S2", "S.2" in the file or any folder;
  * "Part 2" / "Cour 2" folders or files continue the same season's numbering;
  * the show's name: a folder that also names a season ("Ben 10 Alien Force S1" ->
    "Ben 10 Alien Force", season 1), else the part of the file name before the episode
    marker, else the nearest folder that isn't a generic one ("Season 1", "TV Shows");
  * a file with no episode marker in a show folder that looks like a film is offered
    as a movie instead; files with no numbers at all are kept in name order.
Nothing needs network: without a TMDB key everything comes from the files and frames
of the videos, and the confidence says how sure the file names were.
"""

import concurrent.futures as cf
import difflib
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
import unicodedata
import urllib.parse
import urllib.request

CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "caelestia-tv-mode", "media")
VIDEO = {".mkv", ".mp4", ".m4v", ".avi", ".mov", ".webm", ".wmv", ".flv", ".ts", ".m2ts", ".mpg", ".mpeg", ".ogv"}
SUBS = {".srt", ".ass", ".ssa", ".vtt", ".sub"}
UA = "caelestia-tv-mode/1.3"
TMDB_API = os.environ.get("TV_TMDB_API", "https://api.themoviedb.org/3/")
TMDB_IMG = os.environ.get("TV_TMDB_IMG", "https://image.tmdb.org/t/p/")
SKIP_DIRS = {"sample", "samples", "extras", "featurettes", "behind the scenes", "deleted scenes", "trailers", "@eadir"}
GENERIC = {"tv", "tv shows", "shows", "series", "tv series", "anime", "cartoons", "videos", "video", "movies", "films",
           "downloads", "download", "media", "season", "seasons", "episodes", "complete", "new folder", "library"}


def out(obj):
    try:
        sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        os._exit(0)


def progress(text, done=0, total=0):
    out({"e": "progress", "text": text, "done": done, "total": total})


def h(s):
    return hashlib.sha1(s.encode()).hexdigest()[:16]


def run(cmd, timeout=60):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.SubprocessError):
        return None


# ===================================================================== names

QUALITY = re.compile(
    r"\b(?:2160p|1080p|1080i|720p|576p|480p|360p|4k|uhd|hdr10?\+?|hdr|dv|dolby\s?vision|sdr|bluray|blu-ray|bdrip|brrip|"
    r"web-?dl|web-?rip|webrip|web|hdtv|dvdrip|dvd|remux|x264|x265|h\.?264|h\.?265|hevc|avc|10bit|8bit|aac\d?(?:\.\d)?|"
    r"ddp?\d?(?:\.\d)?|dd\+?\d?(?:\.\d)?|atmos|truehd|dts(?:-hd)?|flac|6ch|2ch|5\.1|7\.1|nf|amzn|dsnp|hmax|atvp|"
    r"proper|repack|extended|remastered|unrated|directors\.?cut|imax|multi|dual|subbed|dubbed|pahe(?:\.\w+)?|"
    r"yts(?:\.\w+)?|rarbg|eztv|ettv|psa|tgx|galaxyrg)\b", re.I)
YEAR = re.compile(r"(?<![0-9])((?:19|20)\d{2})(?![0-9])")
SXE = re.compile(r"(?<![a-z0-9])s(\d{1,2})[ ._-]?e(\d{1,3})(?:[ ._-]?e?\d{1,3})*(?![0-9])", re.I)
NXN = re.compile(r"(?<![0-9])(\d{1,2})x(\d{2,3})(?![0-9])")
EP_ONLY = re.compile(r"(?:(?<=[ ._\-\[(])|^)(?:e|ep|episode)[ ._]?(\d{1,4})(?![0-9])", re.I)
SEASON = re.compile(r"(?:(?<=[ ._\-\[(])|^)(?:season|series|saison|staffel|s)[ ._]?(\d{1,2})(?![0-9])", re.I)
PART = re.compile(r"(?:(?<=[ ._\-\[(,])|^)(?:part|pt|cour)[ ._]?(\d{1,2})(?![0-9])", re.I)
TRAIL_NUM = re.compile(r"(?:^|[ ._-])(\d{1,3})(?:[ ._-]*(?:v\d)?)?$")


def strip_ext(name):
    base, ext = os.path.splitext(name)
    return base if ext.lower() in VIDEO | SUBS else name


def spaced(name):
    """Separators to spaces, brackets and site tags out."""
    name = unicodedata.normalize("NFKC", name)
    name = re.sub(r"\[[^\]]*\]|\{[^}]*\}", " ", name)
    name = re.sub(r"[._]+", " ", name)
    name = re.sub(r"\s*[｜|]\s*", " | ", name)
    return re.sub(r"\s+", " ", name).strip()


GLUED_RES = re.compile(r"(?<=[A-Za-z])(?:2160|1080|720|576|480|360)p\b", re.I)


def cut_quality(name):
    name = GLUED_RES.split(name)[0]
    m = QUALITY.search(name)
    return name[: m.start()] if m else name


def tidy(name):
    """Trim leftovers and fix SHOUTING words: 'Bruce ALMIGHTY' -> 'Bruce Almighty'."""
    name = re.sub(r"[\s,;:+\-(]+$", "", name)
    name = re.sub(r"^[\s,;:+\-)]+", "", name)
    name = re.sub(r"\s+", " ", name).strip()
    words = name.split(" ")
    letters = [w for w in words if re.search(r"[A-Za-z]{2}", w)]
    all_caps = letters and all(w.isupper() for w in letters)

    def fix(w):
        if not re.search(r"[A-Za-z]{2}", w):
            return w
        if (all_caps or (w.isupper() and len(re.sub(r"[^A-Za-z]", "", w)) >= 3)) and not re.fullmatch(r"[IVX]+", w):
            return "-".join(p[:1].upper() + p[1:].lower() for p in w.split("-"))
        return w
    return " ".join(fix(w) for w in words)


def norm(name):
    """For comparing names: lower case, letters and digits only, '&' as 'and'."""
    name = unicodedata.normalize("NFKD", name or "").encode("ascii", "ignore").decode()
    name = name.lower().replace("&", " and ")
    name = re.sub(r"\b(the|a|an)\b", " ", name)
    return re.sub(r"[^a-z0-9]+", "", name)


def similarity(a, b):
    a, b = norm(a), norm(b)
    if not a or not b:
        return 0.0
    if a == b:
        return 1.0
    r = difflib.SequenceMatcher(None, a, b).ratio()
    if a in b or b in a:
        r = max(r, 0.55 + 0.4 * min(len(a), len(b)) / max(len(a), len(b)))
    return r


def year_of(text):
    """The release year in a name, ignoring a year that starts it ('2001 A Space Odyssey 1968')."""
    found = [m for m in YEAR.finditer(text) if m.start() > 0 or len(text) <= 4]
    return int(found[0].group(1)) if found else 0


def title_and_year(raw):
    """'Deadpool.2.2018.EXTENDED.1080P' -> ('Deadpool 2', 2018)."""
    s = spaced(strip_ext(raw))
    year = year_of(s)
    if year:
        i = [m for m in YEAR.finditer(s) if int(m.group(1)) == year and m.start() > 0][0].start()
        s = s[:i]
    s = cut_quality(s)
    s = re.sub(r"\(\s*$", "", s)
    return tidy(s), year


MOVIE_DIRS = {"movies", "movie", "films", "film"}


def generic(name):
    n = re.sub(r"[^a-z ]", "", spaced(name).lower()).strip()
    return n in GENERIC or not norm(name)


def folder_info(name):
    """A folder's own season / part marker and the show name left around it."""
    s = spaced(name)
    season = part = 0
    rest = s
    m = SEASON.search(s)
    if m:
        season = int(m.group(1))
        rest = s[: m.start()] + " " + s[m.end():]
    m2 = PART.search(rest)
    if m2:
        part = int(m2.group(1))
        rest = rest[: m2.start()] + " " + rest[m2.end():]
    rest = cut_quality(rest)
    rest = re.sub(r"\b(?:complete|full|collection|pack)\b.*$", "", rest, flags=re.I)
    y = year_of(rest)
    if y:
        rest = rest[: [m for m in YEAR.finditer(rest) if int(m.group(1)) == y][0].start()]
    return season, part, tidy(rest), y


def file_info(name):
    """What a video's own name says: show name, season, part, episode, episode title."""
    s = spaced(strip_ext(name))
    info = {"show": "", "season": 0, "part": 0, "episode": None, "title": "", "explicit": False}
    m = SXE.search(s) or NXN.search(s)
    if m:
        info.update(season=int(m.group(1)), episode=int(m.group(2)), explicit=True)
        before, after = s[: m.start()], s[m.end():]
    else:
        m = EP_ONLY.search(s)
        if m:
            info["episode"] = int(m.group(1))
            before, after = s[: m.start()], s[m.end():]
        else:
            before, after = s, ""
    # "Show Season 2 Subtitle" / "Show, Part 2" in the part before the episode.
    ms = SEASON.search(before)
    if ms and not info["explicit"]:
        info["season"] = int(ms.group(1))
        before = before[: ms.start()]
    mp = PART.search(before)
    if mp:
        info["part"] = int(mp.group(1))
        before = before[: mp.start()]
    if info["episode"] is None:
        # "Show - 07.mkv", "07 - Title.mkv"
        bare = cut_quality(before)
        mt = TRAIL_NUM.search(bare.strip())
        lead = re.match(r"^(\d{1,3})(?:\s*[-.)]\s+|\s+-\s*)(.+)$", bare.strip())
        if lead and not YEAR.fullmatch(lead.group(1)):
            info["episode"] = int(lead.group(1))
            info["title"] = tidy(cut_quality(lead.group(2)))
            before = ""
        elif mt and not YEAR.fullmatch(mt.group(1)) and len(bare.strip()) > len(mt.group(0)):
            info["episode"] = int(mt.group(1))
            before = bare.strip()[: mt.start()]
    y = year_of(before)
    if y:
        before = before[: [m for m in YEAR.finditer(before) if int(m.group(1)) == y][0].start()]
    info["show"] = tidy(cut_quality(before))
    if after and not info["title"]:
        t = cut_quality(after)
        t = re.sub(r"\s*-\s*[A-Za-z0-9]+$", "", t) if QUALITY.search(after) is None else t
        info["title"] = tidy(t)
    return info


# ===================================================================== files

def walk(paths, exclude=(), settle=0):
    exclude = [os.path.realpath(e) for e in exclude if e]
    newest = time.time() - settle if settle else None
    vids, subs = [], []
    for root in paths:
        root = os.path.expanduser(root)
        if os.path.isfile(root):
            (vids if os.path.splitext(root)[1].lower() in VIDEO else subs).append(root)
            continue
        for d, dirs, files in os.walk(root):
            rd = os.path.realpath(d)
            if any(rd == e or rd.startswith(e + os.sep) for e in exclude):
                dirs[:] = []
                continue
            dirs[:] = sorted(x for x in dirs if not x.startswith(".") and x.lower() not in SKIP_DIRS)
            for f in sorted(files):
                ext = os.path.splitext(f)[1].lower()
                if f.startswith("."):
                    continue
                if ext in VIDEO and not re.search(r"(?:^|[ ._-])sample(?:[ ._-]|$)", f, re.I):
                    if newest is not None:
                        try:
                            if os.path.getmtime(os.path.join(d, f)) > newest:
                                continue
                        except OSError:
                            continue
                    vids.append(os.path.join(d, f))
                elif ext in SUBS:
                    subs.append(os.path.join(d, f))
    return vids, subs


def size_of(p):
    try:
        return os.path.getsize(p)
    except OSError:
        return 0


def duration(path):
    if not shutil.which("ffprobe"):
        return 0
    r = run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path], 20)
    try:
        return int(float(r.stdout.strip()))
    except (AttributeError, ValueError):
        return 0


def thumb(path, size, at="18%"):
    if not shutil.which("ffmpegthumbnailer"):
        return ""
    try:
        st = os.stat(path)
    except OSError:
        return ""
    dest = os.path.join(CACHE, "thumbs", f"{h(path + str(st.st_mtime))}-{size}.jpg")
    if os.path.exists(dest):
        return dest
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    run(["ffmpegthumbnailer", "-i", path, "-o", dest, "-s", str(size), "-t", at, "-q", "8"], 60)
    return dest if os.path.exists(dest) else ""


def subs_for(video, subs, season, episode):
    """Subtitle files that go with a video: same name, or the same SxxEyy next to it."""
    base = strip_ext(os.path.basename(video)).lower()
    d = os.path.dirname(video)
    found = []
    for s in subs:
        if os.path.dirname(s) != d and os.path.dirname(os.path.dirname(s)) != d:
            continue
        sb = strip_ext(os.path.basename(s)).lower()
        if sb.startswith(base):
            found.append(s)
            continue
        if episode is not None:
            m = SXE.search(spaced(sb)) or NXN.search(spaced(sb))
            if m and int(m.group(1)) == season and int(m.group(2)) == episode:
                found.append(s)
    return found


# ===================================================================== TMDB

def tmdb(path, key, **params):
    if not key:
        return None
    headers = {"User-Agent": UA, "Accept": "application/json"}
    if len(key) > 40:  # a v4 read access token
        headers["Authorization"] = "Bearer " + key
    else:
        params["api_key"] = key
    url = TMDB_API + path + "?" + urllib.parse.urlencode(params)
    for attempt in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=15) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code == 429 and attempt < 2:
                time.sleep(1.5 * (attempt + 1))
                continue
            return None
        except (OSError, ValueError):
            return None
    return None


def download(url, name):
    if not url:
        return ""
    dest = os.path.join(CACHE, "art", name)
    if os.path.exists(dest):
        return dest
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    try:
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        with urllib.request.urlopen(req, timeout=20) as r, open(dest + ".part", "wb") as f:
            shutil.copyfileobj(r, f)
        os.replace(dest + ".part", dest)
        return dest
    except OSError:
        return ""


def img(path, size, name):
    return download(TMDB_IMG + size + path, name) if path else ""


def result_year(r):
    d = r.get("release_date") or r.get("first_air_date") or ""
    return int(d[:4]) if d[:4].isdigit() else 0


def result_title(r):
    return r.get("title") or r.get("name") or ""


def search(kind, query, year, key, limit=8):
    """TMDB results for a title, best first by how well they fit."""
    t = "tv" if kind == "show" else "movie"
    params = {"query": query, "include_adult": "false"}
    hits = []
    if year:
        params["year" if t == "movie" else "first_air_date_year"] = year
        hits = (tmdb(f"search/{t}", key, **params) or {}).get("results") or []
        params.pop("year", None)
        params.pop("first_air_date_year", None)
    more = (tmdb(f"search/{t}", key, **params) or {}).get("results") or []
    seen = {r["id"] for r in hits}
    hits += [r for r in more if r["id"] not in seen]
    # A shorter query helps with long file names ("Venom The Last Dance" finds "Venom:...").
    if not hits and len(query.split()) > 3:
        hits = (tmdb(f"search/{t}", key, query=" ".join(query.split()[:3]), include_adult="false") or {}).get("results") or []

    def score(r):
        sim = max(similarity(query, result_title(r)), similarity(query, r.get("original_title") or r.get("original_name") or ""))
        ry = result_year(r)
        ys = 0.0
        if year and ry:
            ys = 0.25 if ry == year else (0.08 if abs(ry - year) == 1 else -0.15)
        pop = min(r.get("popularity", 0) or 0, 200) / 2000
        return sim + ys + pop, sim
    ranked = sorted(hits, key=lambda r: -score(r)[0])[:limit]
    return [dict(r, _score=score(r)[0], _sim=score(r)[1]) for r in ranked]


def alternatives(kind, results):
    t = "tv" if kind == "show" else "movie"
    alts = []

    def one(r):
        return {"id": r["id"], "title": result_title(r), "year": result_year(r),
                "overview": (r.get("overview") or "")[:400],
                "poster": img(r.get("poster_path"), "w185", f"{t}-{r['id']}-thumb.jpg")}
    with cf.ThreadPoolExecutor(6) as ex:
        alts = list(ex.map(one, results))
    return alts


def apply_movie(c, info, key):
    c["tmdb"] = info["id"]
    c["title"] = info.get("title") or c["title"]
    c["year"] = result_year(info) or c.get("year", 0)
    c["description"] = info.get("overview") or ""
    c["genres"] = [g["name"] for g in info.get("genres", [])][:3]
    if info.get("runtime"):
        c["tmdbRuntime"] = info["runtime"] * 60
    c["posterPath"] = info.get("poster_path") or ""
    c["backdropPath"] = info.get("backdrop_path") or ""
    c["cover"] = img(c["posterPath"], "w342", f"movie-{info['id']}-w342.jpg")
    c["backdrop"] = img(c["backdropPath"], "w780", f"movie-{info['id']}-w780.jpg") or c.get("frame", "")


def apply_show(c, info, key):
    c["tmdb"] = info["id"]
    c["title"] = info.get("name") or c["title"]
    c["year"] = result_year(info) or c.get("year", 0)
    c["description"] = info.get("overview") or ""
    c["genres"] = [g["name"] for g in info.get("genres", [])][:3]
    c["posterPath"] = info.get("poster_path") or ""
    c["backdropPath"] = info.get("backdrop_path") or ""
    c["cover"] = img(c["posterPath"], "w342", f"tv-{info['id']}-w342.jpg")
    c["backdrop"] = img(c["backdropPath"], "w780", f"tv-{info['id']}-w780.jpg") or c.get("frame", "")
    c["tmdbSeasons"] = {str(s["season_number"]): s.get("episode_count", 0) for s in info.get("seasons", [])}


def season_details(tmdb_id, number, key):
    data = tmdb(f"tv/{tmdb_id}/season/{number}", key) or {}
    eps = {e["episode_number"]: e for e in data.get("episodes", [])}
    eps["_name"] = season_name(data.get("name") or "", number)
    eps["_poster"] = data.get("poster_path") or ""
    return eps


def season_name(name, number):
    """A season's own name ("The Final Season", "Arise from the Shadow"), or "" when
    TMDB only says "Season 2" / "Specials"."""
    name = (name or "").strip()
    if not name or re.fullmatch(r"(Season|Series|Part)\s*\d+", name, re.I) or name.lower() == "specials":
        return ""
    return name


# ============================================================ free fallbacks
# TMDB sometimes files an anime's later seasons as more episodes of season 1 (Solo
# Leveling, My Dress-Up Darling), and some seasons have no poster or episode names.
# What it lacks comes from free APIs that need no key: AniList (each anime season is
# its own entry, with its key art) and Jikan (MyAnimeList: episode names) for anime,
# TVmaze for everything else.

ANILIST = os.environ.get("TV_ANILIST_API", "https://graphql.anilist.co")
JIKAN = os.environ.get("TV_JIKAN_API", "https://api.jikan.moe/v4/")
TVMAZE = os.environ.get("TV_TVMAZE_API", "https://api.tvmaze.com/")


def generic_ep(title):
    return not title or bool(re.fullmatch(r"(Episode|Ep\.?)\s*\d+", title.strip(), re.I))


def get_json(url, data=None, pause=0.0):
    headers = {"User-Agent": UA, "Accept": "application/json"}
    if data is not None:
        headers["Content-Type"] = "application/json"
        data = json.dumps(data).encode()
    for attempt in range(3):
        try:
            if pause:
                time.sleep(pause)
            with urllib.request.urlopen(urllib.request.Request(url, data=data, headers=headers), timeout=15) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code == 429 and attempt < 2:
                time.sleep(min(int(e.headers.get("Retry-After") or 0) or 2 * (attempt + 1), 10))
                continue
            return None
        except (OSError, ValueError):
            return None
    return None


def season_title(title, show_names, number):
    """"Solo Leveling Season 2 -Arise from the Shadow-" -> "Arise from the Shadow";
    "" when nothing but the show's name and a season number is left."""
    t = (title or "").strip()
    for name in sorted((n for n in show_names if n), key=len, reverse=True):
        if t.lower().startswith(name.lower()):
            t = t[len(name):]
            break
    t = re.sub(r"\b(season|series|part|cour)\s*\d+\b|\b\d+(st|nd|rd|th)\s+season\b", " ", t, flags=re.I)
    t = re.sub(r"^[\s:\-–—~]+|[\s:\-–—~]+$", "", t).strip()
    return "" if not t or t.isdigit() or t.lower() == str(number) else t


ANI_FIELDS = "id idMal format episodes title { romaji english } coverImage { extraLarge large } startDate { year }"


def anilist_chain(names, year):
    """The anime's TV seasons in order: its first season (found by name and year), then
    each SEQUEL that is a series."""
    first = None
    for q in names:
        if not q:
            continue
        r = get_json(ANILIST, {"query": "query($s:String){Page(perPage:10){media(search:$s,type:ANIME,sort:SEARCH_MATCH){%s}}}" % ANI_FIELDS,
                                "variables": {"s": q}})
        hits = [m for m in ((r or {}).get("data") or {}).get("Page", {}).get("media", []) if m.get("format") in ("TV", "TV_SHORT", "ONA")]
        if year:
            hits = [m for m in hits if abs(((m.get("startDate") or {}).get("year") or 0) - year) <= 1] or []
        if hits:
            first = hits[0]
            break
    chain = []
    seen = set()
    node = first
    while node and node["id"] not in seen and len(chain) < 30:
        seen.add(node["id"])
        chain.append(node)
        r = get_json(ANILIST, {"query": "query($id:Int){Media(id:$id){relations{edges{relationType node{%s}}}}}" % ANI_FIELDS,
                                "variables": {"id": node["id"]}})
        edges = ((((r or {}).get("data") or {}).get("Media") or {}).get("relations") or {}).get("edges") or []
        nxt = [e["node"] for e in edges if e.get("relationType") == "SEQUEL" and e["node"].get("format") in ("TV", "TV_SHORT", "ONA")]
        node = nxt[0] if nxt else None
    return chain


def jikan_titles(mal):
    titles = {}
    page = 1
    while mal and page <= 20:
        r = get_json(f"{JIKAN}anime/{mal}/episodes?page={page}", pause=0.4)
        for e in (r or {}).get("data") or []:
            if e.get("title") and not generic_ep(e["title"]):
                titles[int(e["mal_id"])] = e["title"]
        if not ((r or {}).get("pagination") or {}).get("has_next_page"):
            break
        page += 1
    return titles


def tvmaze_seasons(names, year, numbers):
    show = None
    for q in names:
        if not q:
            continue
        for hit in get_json(TVMAZE + "search/shows?" + urllib.parse.urlencode({"q": q})) or []:
            s = hit.get("show") or {}
            y = int((s.get("premiered") or "0")[:4] or 0)
            if not year or not y or abs(y - year) <= 1:
                show = s
                break
        if show:
            break
    if not show:
        return {}
    seasons = {s.get("number"): s for s in get_json(f"{TVMAZE}shows/{show['id']}/seasons") or []}
    eps = get_json(f"{TVMAZE}shows/{show['id']}/episodes") or []
    found = {}
    for n in numbers:
        s = seasons.get(n) or {}
        found[n] = {"name": season_title(s.get("name") or "", names, n),
                    "poster": ((s.get("image") or {}).get("original") or (s.get("image") or {}).get("medium") or ""),
                    "titles": {e["number"]: e["name"] for e in eps if e.get("season") == n and e.get("number") and e.get("name") and not generic_ep(e["name"])},
                    "descs": {e["number"]: re.sub(r"<[^>]+>", "", e["summary"]).strip() for e in eps
                              if e.get("season") == n and e.get("number") and e.get("summary")}}
    return found


def fallback_seasons(tid, numbers, key):
    """{season: {"name", "poster" (URL), "titles": {ep: name}, "descs": {ep: text}}} for
    the given seasons, from AniList + Jikan (anime) or TVmaze (the rest)."""
    info = tmdb(f"tv/{tid}", key) if tid and key else None
    if not info:
        return {}
    names = [info.get("name"), info.get("original_name")]
    date = info.get("first_air_date") or ""
    year = int(date[:4]) if date[:4].isdigit() else 0
    anime = info.get("original_language") == "ja" and any(g.get("id") == 16 for g in info.get("genres") or [])
    found = {}
    if anime:
        chain = anilist_chain(names, year)
        for n in numbers:
            if 1 <= n <= len(chain):
                m = chain[n - 1]
                t = m.get("title") or {}
                found[n] = {"name": season_title(t.get("english") or t.get("romaji") or "", names + [t.get("romaji")], n) if n > 1 else "",
                            "poster": (m.get("coverImage") or {}).get("extraLarge") or (m.get("coverImage") or {}).get("large") or "",
                            "titles": jikan_titles(m.get("idMal")), "descs": {}}
    missing = [n for n in numbers if not found.get(n, {}).get("poster") or not found.get(n, {}).get("titles")]
    if missing:
        for n, f in tvmaze_seasons(names, year, missing).items():
            g = found.setdefault(n, {"name": "", "poster": "", "titles": {}, "descs": {}})
            g["name"] = g["name"] or f["name"]
            g["poster"] = g["poster"] or f["poster"]
            for k, v in f["titles"].items():
                g["titles"].setdefault(k, v)
            for k, v in f["descs"].items():
                g["descs"].setdefault(k, v)
    return found


# ===================================================================== shows

def place_shows(files, roots, subs):
    """Group episode files into shows and seasons the way the folders and names say."""
    roots = [os.path.realpath(os.path.expanduser(r)) for r in roots]
    eps = []
    movie_like = []
    for f in files:
        real = os.path.realpath(f)
        root = max((r for r in roots if real == r or real.startswith(r + os.sep)), key=len, default=os.path.dirname(real))
        if os.path.isfile(root):
            root = os.path.dirname(root)
        rel_dirs = os.path.relpath(os.path.dirname(real), os.path.dirname(root)).split(os.sep)
        rel_dirs = [d for d in rel_dirs if d not in (".", "")]
        fi = file_info(os.path.basename(f))
        # A video in a "Movies" folder, or one with a release year and no season or
        # episode anywhere ("Deadpool.2.2018.1080p"), is a movie, not an episode.
        why = ""
        if any(re.sub(r"[^a-z]", "", d.lower()) in MOVIE_DIRS for d in rel_dirs):
            why = f"It's in a “{next(d for d in rel_dirs if re.sub(r'[^a-z]', '', d.lower()) in MOVIE_DIRS)}” folder, so it's offered as a movie."
        elif fi["episode"] is None and not fi["season"] and not fi["part"] and \
                not any(folder_info(d)[0] or folder_info(d)[1] for d in rel_dirs) and \
                year_of(spaced(strip_ext(os.path.basename(f)))):
            why = "It has a release year and no episode number, so it's offered as a movie."
        if why:
            movie_like.append({"path": f, "why": why})
            continue
        season = part = 0
        folder_show = ""
        plain_folder = ""
        year = 0
        for d in rel_dirs:  # outermost to innermost
            s, p, rest, y = folder_info(d)
            if s:
                season = s
            if p:
                part = p
            if (s or p) and rest and not generic(rest):
                folder_show = rest
                year = y or year
            elif not (s or p) and not generic(d):
                fs, fp, frest, fy = folder_info(d)
                plain_folder = frest or plain_folder
                year = fy or year
        if fi["season"] and fi["explicit"]:
            season = fi["season"]
        elif fi["season"] and not season:
            season = fi["season"]
        part = fi["part"] or part
        if folder_show:
            show, source = folder_show, "folder"
        elif fi["show"] and not generic(fi["show"]):
            show, source = fi["show"], "file"
        elif plain_folder:
            show, source = plain_folder, "plain"
        else:
            show, source = fi["show"] or os.path.basename(root), "file"
        eps.append({"path": f, "show": show, "source": source, "plain": plain_folder, "season": season or 0,
                    "seasonGiven": bool(season), "part": part, "episode": fi["episode"], "title": fi["title"],
                    "explicit": fi["explicit"], "year": year, "size": size_of(f)})

    # Group by name; a file-named group that just adds words to a sibling's name in the
    # same folder ("Arcane League of Legends" next to "Arcane") joins it.
    groups = {}
    for e in eps:
        groups.setdefault(norm(e["show"]), []).append(e)
    names = sorted(groups, key=len)
    for short in names:
        for long in names:
            if long == short or long not in groups or short not in groups or not long.startswith(short):
                continue
            le, se = groups[long], groups[short]
            if any(e["source"] != "file" for e in le):
                continue
            if {os.path.dirname(os.path.dirname(e["path"])) for e in le} & {os.path.dirname(os.path.dirname(e["path"])) for e in se} or \
               {os.path.dirname(e["path"]) for e in le} & {os.path.dirname(e["path"]) for e in se}:
                for e in le:
                    e["show"] = se[0]["show"]
                se.extend(le)
                del groups[long]

    shows, loose = [], []
    for key, members in groups.items():
        # A lone file with no episode marker among real episodes elsewhere: maybe a movie.
        has_eps = [e for e in members if e["episode"] is not None or e["seasonGiven"]]
        if not has_eps and len(members) == 1:
            loose.extend(members)
            continue
        shows.append(members)
    # Files with no marker whose name clearly isn't the show's: offered as movies.
    final = []
    # Several unnumbered files together in one named folder ("Angelo Rules/*.mp4"): an
    # episode collection in name order, named after the folder.
    by_dir = {}
    for e in loose:
        by_dir.setdefault(os.path.dirname(e["path"]), []).append(e)
    loose = []
    for d, group in by_dir.items():
        fs, fp, name, fy = folder_info(os.path.basename(d))
        if len(group) >= 2 and name and not generic(name) and norm(name) not in groups:
            for e in group:
                e["show"], e["source"], e["year"] = name, "plain", fy
                if " | " in e["title"] or not e["title"]:
                    pieces = [x.strip() for x in spaced(strip_ext(os.path.basename(e["path"]))).split("|")]
                    e["title"] = tidy(cut_quality(pieces[0]))
                    e["fileTitleOnly"] = True
            shows.append(group)
        else:
            loose.extend(group)
    for members in shows:
        keep = []
        for e in members:
            if e["episode"] is None and not e["seasonGiven"] and len(members) > 3 and \
               any(x["episode"] is not None for x in members):
                loose.append(e)
            else:
                keep.append(e)
        if keep:
            final.append(keep)
    return [build_show(m, subs) for m in final], loose + movie_like


def build_show(members, subs):
    name = max({e["show"] for e in members}, key=lambda n: (sum(1 for e in members if e["show"] == n), -len(n)))
    years = [e["year"] for e in members if e["year"]]
    notes = []
    no_season = all(not e["seasonGiven"] for e in members)
    for e in members:
        if not e["season"]:
            e["season"] = 1
    by_season = {}
    for e in members:
        by_season.setdefault(e["season"], []).append(e)
    seasons = []
    unnumbered = 0
    dupes = []
    for s in sorted(by_season):
        group = by_season[s]
        parts = sorted({e["part"] for e in group})
        offset = 0
        placed = []
        for p in parts:
            pe = [e for e in group if e["part"] == p]
            nums = [e["episode"] for e in pe if e["episode"] is not None]
            if p and p > 1 and placed and nums and min(nums) <= offset:
                notes.append(f"Season {s} Part {p} continues the season: its episodes 1–{max(nums)} became "
                             f"{offset + 1}–{offset + max(nums)}.")
                for e in pe:
                    if e["episode"] is not None:
                        e["episode"] += offset
            # Files with no number go after the numbered ones, in name order.
            nxt = max([e["episode"] for e in pe if e["episode"] is not None] + [offset])
            for e in sorted((e for e in pe if e["episode"] is None), key=lambda e: e["path"].lower()):
                nxt += 1
                e["episode"] = nxt
                e["guessed"] = True
                unnumbered += 1
            offset = max([offset] + [e["episode"] for e in pe])
            placed.extend(pe)
        seen = {}
        episodes = []
        for e in sorted(placed, key=lambda e: (e["episode"], e["path"].lower())):
            ep = {"number": e["episode"], "title": e["title"], "fileTitle": e["title"], "path": e["path"], "guessed": e.get("guessed", False),
                  "subs": subs_for(e["path"], subs, s, e["episode"])}
            if e["episode"] in seen and not e.get("guessed"):
                dupes.append((s, e["episode"], os.path.basename(seen[e["episode"]]), os.path.basename(e["path"])))
                ep["duplicate"] = True
            else:
                seen[e["episode"]] = e["path"]
            episodes.append(ep)
        seasons.append({"number": s, "episodes": episodes})
    for s, n, a, b in dupes[:4]:
        notes.append(f"Two files both look like Season {s} Episode {n}: “{a}” and “{b}”. Both are kept; remove the extra one.")
    if len(dupes) > 4:
        notes.append(f"{len(dupes) - 4} more episodes have two files each.")
    if unnumbered:
        notes.append(f"{unnumbered} file{'s have' if unnumbered != 1 else ' has'} no episode number, so "
                     f"{'they were' if unnumbered != 1 else 'it was'} put in name order. Check the order.")
    if no_season and len(seasons) == 1 and len(members) > 1:
        notes.append("No season was named, so everything is Season 1.")
    explicit = sum(1 for e in members if e["explicit"])
    if dupes or unnumbered > len(members) / 3:
        conf = "unsure"
    elif explicit == len(members):
        conf = "sure"
    else:
        conf = "likely"
    first = seasons[0]["episodes"][0]["path"]
    root = os.path.commonpath([e["path"] for e in members]) if len(members) > 1 else os.path.dirname(first)
    return {"kind": "show", "title": name, "year": min(years) if years else 0, "guess": {"title": name, "year": min(years) if years else 0},
            "root": root, "seasons": seasons, "fileConfidence": conf, "notes": notes, "first": first}


def build_movie(path, notes=None, from_show=""):
    title, year = title_and_year(os.path.basename(path))
    parent = os.path.basename(os.path.dirname(path))
    # "Movie Name (2019)/movie.mkv": the folder names it better than "movie".
    pt, py = title_and_year(parent)
    if (not title or norm(title) in ("movie", "film", "video") or len(norm(title)) < 3) and pt and not generic(parent):
        title, year = pt, py or year
    if not year and py and similarity(title, pt) > 0.8:
        year = py
    n = list(notes or [])
    if from_show:
        n.append(f"Found in the “{from_show}” folder without an episode number, so it's offered as a movie.")
    conf = "likely" if year else "unsure"
    return {"kind": "movie", "title": title, "year": year, "guess": {"title": title, "year": year}, "path": path,
            "fileConfidence": conf, "notes": n}


# ===================================================================== matching

def match_movie(c, key):
    if not key:
        c["confidence"] = c["fileConfidence"]
        c["notes"].append("Add a TMDB key in Settings to get the cover, the right title and the details.")
        return c
    res = search("movie", c["guess"]["title"], c["guess"]["year"], key)
    c["alternatives"] = alternatives("movie", res[:6])
    if not res:
        c["confidence"] = "unsure"
        c["notes"].insert(0, "TMDB has nothing called that. Search for it by another name, or keep it as it is.")
        return c
    best = res[0]
    sim, ry, gy = best["_sim"], result_year(best), c["guess"]["year"]
    if sim <= 0.72:
        c["confidence"] = "unsure"
        c["notes"].insert(0, f"TMDB's closest is “{result_title(best)}” ({ry or '?'}), which doesn't look like "
                             f"“{c['guess']['title']}”. Pick the right one, or keep it as it is.")
        return c
    info = tmdb(f"movie/{best['id']}", key) or best
    apply_movie(c, info, key)
    close_second = len(res) > 1 and res[1]["_score"] > best["_score"] - 0.05 and res[1]["_sim"] > 0.85
    length = c.get("runtime", 0)
    runtime_ok = not length or not c.get("tmdbRuntime") or abs(length - c["tmdbRuntime"]) < 12 * 60
    if sim > 0.9 and (ry == gy or not gy) and not close_second and runtime_ok:
        c["confidence"] = "sure" if gy else "likely"
        if not gy:
            c["notes"].insert(0, f"The file has no year; TMDB says {ry or 'unknown'}. Check it's the right one.")
    elif sim > 0.72:
        c["confidence"] = "likely"
        why = []
        if gy and ry and ry != gy:
            why.append(f"the file says {gy} but this came out in {ry}")
        if close_second:
            why.append(f"“{result_title(res[1])}” ({result_year(res[1]) or '?'}) is just as close")
        if not runtime_ok:
            why.append("the video's length doesn't match")
        c["notes"].insert(0, "Probably right, but " + ("; ".join(why) if why else "the name isn't an exact match") + ".")
    return c


def fill_episodes(c, key):
    """Episode names, descriptions and stills from TMDB for the seasons we have."""
    tid = c.get("tmdb")
    if not tid:
        return
    with cf.ThreadPoolExecutor(4) as ex:
        data = dict(zip([s["number"] for s in c["seasons"]],
                        ex.map(lambda n: season_details(tid, n, key), [s["number"] for s in c["seasons"]])))
    for s in c["seasons"]:
        eps = data.get(s["number"], {})
        if eps.get("_name"):
            s["name"] = eps["_name"]
        if eps.get("_poster"):
            s["posterUrl"] = TMDB_IMG + "w342" + eps["_poster"]
        for ep in s["episodes"]:
            e = eps.get(ep["number"])
            if e:
                ep["tmdbTitle"] = e.get("name") or ""
                ep["description"] = e.get("overview") or ""
                ep["stillPath"] = e.get("still_path") or ""
                if e.get("runtime"):
                    ep["runtime"] = e["runtime"] * 60
                if ep["tmdbTitle"] and not generic_ep(ep["tmdbTitle"]):
                    ep["title"] = ep["tmdbTitle"]
    # What TMDB didn't have (a season it merged into another, no poster, no names):
    # from the free fallbacks.
    need = [s["number"] for s in c["seasons"]
            if not s.get("posterUrl") or any(not ep.get("tmdbTitle") or generic_ep(ep["tmdbTitle"]) for ep in s["episodes"])]
    if need:
        more = fallback_seasons(tid, need, key)
        for s in c["seasons"]:
            f = more.get(s["number"])
            if not f:
                continue
            if f.get("name") and not s.get("name"):
                s["name"] = f["name"]
            if f.get("poster") and not s.get("posterUrl"):
                s["posterUrl"] = f["poster"]
            for ep in s["episodes"]:
                t = f["titles"].get(ep["number"])
                if t and (not ep.get("tmdbTitle") or generic_ep(ep["tmdbTitle"])):
                    ep["tmdbTitle"] = ep["title"] = t
                if f["descs"].get(ep["number"]) and not ep.get("description"):
                    ep["description"] = f["descs"][ep["number"]]


def check_seasons(c):
    """Compare what we have with what TMDB lists. Returns problems found."""
    have = c.get("tmdbSeasons") or {}
    problems = []
    for s in c["seasons"]:
        count = have.get(str(s["number"]))
        top = max(e["number"] for e in s["episodes"])
        if count is None:
            problems.append(f"TMDB doesn't list a Season {s['number']} for this show.")
        elif count and top > count:
            problems.append(f"Season {s['number']} goes up to episode {top}, but TMDB lists {count}.")
    return problems


def match_show(c, key):
    if not key:
        c["confidence"] = c["fileConfidence"]
        c["notes"].append("Add a TMDB key in Settings to get the cover, episode names and details.")
        return c
    res = search("show", c["guess"]["title"], c["guess"]["year"], key)
    c["alternatives"] = alternatives("show", res[:6])
    if not res:
        c["confidence"] = "unsure"
        c["notes"].insert(0, "TMDB has no show called that. Search for it by another name, or keep it as it is.")
        return c
    if res[0]["_sim"] <= 0.72:
        c["confidence"] = "unsure"
        c["notes"].insert(0, f"TMDB's closest is “{result_title(res[0])}”, which doesn't look like "
                             f"“{c['guess']['title']}”. Pick the right one, or keep it as it is.")
        return c
    # Among close names, prefer the one whose seasons fit the files.
    best, best_problems = None, None
    for r in res[:3]:
        if r["_sim"] < 0.72 and best is not None:
            continue
        info = tmdb(f"tv/{r['id']}", key) or r
        trial = dict(c)
        apply_show(trial, info, key)
        problems = check_seasons(trial)
        if best is None or (len(problems) < len(best_problems) and r["_sim"] >= best[0]["_sim"] - 0.15):
            best, best_problems = (r, info), problems
        if not problems:
            break
    r, info = best
    apply_show(c, info, key)
    fill_episodes(c, key)
    sim = r["_sim"]
    if sim > 0.9 and not best_problems and c["fileConfidence"] != "unsure":
        c["confidence"] = "sure"
    elif sim > 0.72:
        c["confidence"] = "likely" if c["fileConfidence"] != "unsure" or not best_problems else "unsure"
        if best_problems:
            c["notes"][:0] = best_problems[:2]
        elif sim <= 0.9:
            c["notes"].insert(0, f"Matched “{c['guess']['title']}” to “{c['title']}”. Check it's the right show.")
    return c


def frame_for(c):
    first = c["path"] if c["kind"] == "movie" else c["first"]
    c["frame"] = thumb(first, 780, "30%" if c["kind"] == "show" else "22%")
    if not c.get("backdrop"):
        c["backdrop"] = c["frame"]


def finish_candidate(c):
    c["include"] = True
    c.setdefault("alternatives", [])
    c.setdefault("description", "")
    c.setdefault("genres", [])
    c.setdefault("cover", "")
    c["notes"] = list(dict.fromkeys(c["notes"]))
    c["key"] = (c["kind"] + ":" + (str(c.get("tmdb")) if c.get("tmdb") else norm(c["guess"]["title"]) + (":" + c["path"] if c["kind"] == "movie" else "")))
    return c


# ===================================================================== commands

def cmd_scan(req):
    key = (req.get("key") or "").strip()
    kind = req.get("kind") or "auto"
    paths = [os.path.expanduser(p) for p in req.get("paths") or [] if p]
    known = set(req.get("known") or [])
    ignore = set(req.get("ignore") or [])
    progress("Looking through the folder…")
    vids, subs = walk(paths, req.get("exclude") or [], int(req.get("settle") or 0))
    vids = [v for v in vids if v not in known and v not in ignore]
    if not vids:
        out({"e": "result", "items": [], "empty": True})
        return
    progress(f"Found {len(vids)} video{'s' if len(vids) != 1 else ''}. Reading their names…", 0, len(vids))
    movies, shows = [], []
    if kind == "movie":
        # Every video is a movie, except a short one next to a long one in its own folder (extras).
        by_dir = {}
        for v in vids:
            by_dir.setdefault(os.path.dirname(v), []).append(v)
        extra_words = re.compile(r"(?:^|[ ._-])(?:trailer|teaser|featurette|behind[ ._-]the[ ._-]scenes|deleted[ ._-]scenes?|"
                                 r"interview|making[ ._-]of|extra|bonus|promo)(?:[ ._-]|$)", re.I)
        for d, vs in by_dir.items():
            if len(vs) > 1:
                big = max(size_of(v) for v in vs)
                vs = [v for v in vs if not (extra_words.search(os.path.basename(v)) and size_of(v) < big * 0.5)]
            movies += [build_movie(v) for v in vs]
    else:
        placed, loose = place_shows(vids, paths, subs)
        shows = placed
        for e in loose:
            if e.get("why"):
                movies.append(build_movie(e["path"], notes=[e["why"]] if kind == "show" else None))
            else:
                movies.append(build_movie(e["path"], from_show=os.path.basename(os.path.dirname(e["path"])) if kind == "show" else ""))
    items = shows + movies
    total = len(items)
    progress("Getting the videos ready…" if not key else "Matching with TMDB…", 0, total)
    done = [0]

    def work(c):
        if c["kind"] == "movie":
            c["runtime"] = duration(c["path"])
            match_movie(c, key)
        else:
            match_show(c, key)
        frame_for(c)
        done[0] += 1
        progress(("Matched " if key else "Read ") + c["title"], done[0], total)
        return finish_candidate(c)
    with cf.ThreadPoolExecutor(4) as ex:
        items = list(ex.map(work, items))
    order = {"unsure": 0, "likely": 1, "sure": 2}
    items.sort(key=lambda c: (c["kind"] != "show", order[c["confidence"]], c["title"].lower()))
    out({"e": "result", "items": items})


def cmd_search(req):
    key = (req.get("key") or "").strip()
    res = search(req.get("kind") or "movie", req.get("query") or "", int(req.get("year") or 0), key, limit=12)
    out({"results": alternatives(req.get("kind") or "movie", res)})


def cmd_match(req):
    """The user picked a TMDB entry for a candidate (or "none" to keep the file names)."""
    key = (req.get("key") or "").strip()
    c = req["item"]
    tid = req.get("tmdb")
    for k in ("tmdb", "tmdbSeasons", "posterPath", "backdropPath", "tmdbRuntime"):
        c.pop(k, None)
    if not tid:
        c["title"] = c["guess"]["title"]
        c["year"] = c["guess"]["year"]
        c["description"] = ""
        c["cover"] = ""
        c["backdrop"] = c.get("frame", "")
        c["genres"] = []
        if c["kind"] == "show":
            for s in c["seasons"]:
                for ep in s["episodes"]:
                    ep.pop("stillPath", None)
                    ep.pop("description", None)
                    if ep.get("tmdbTitle"):
                        ep["title"] = ep.get("fileTitle", "")
                        ep.pop("tmdbTitle", None)
        c["confidence"] = "likely"
        c["notes"] = ["Kept as the files name it, without TMDB."]
    elif c["kind"] == "movie":
        apply_movie(c, tmdb(f"movie/{tid}", key) or {"id": tid}, key)
        c["confidence"] = "sure"
        c["notes"] = [n for n in c["notes"] if n.startswith("Found in")] + ["You picked this match."]
    else:
        apply_show(c, tmdb(f"tv/{tid}", key) or {"id": tid}, key)
        fill_episodes(c, key)
        problems = check_seasons(c)
        c["confidence"] = "likely" if problems else "sure"
        c["notes"] = problems[:2] + [n for n in c["notes"] if n.startswith(("Two files", "Season", "No season"))
                                     and "TMDB" not in n] + ["You picked this match."]
    c["notes"] = list(dict.fromkeys(c["notes"]))
    out({"item": c})


def cmd_finalize(req):
    """Confirmed candidates -> library entries: full-size art, stills, lengths, frames."""
    items = [c for c in req.get("items") or [] if c.get("include", True)]
    total = sum(1 + (sum(len(s["episodes"]) for s in c.get("seasons", [])) if c["kind"] == "show" else 0) for c in items)
    done = [0]
    entries = []

    def tick(text):
        done[0] += 1
        if done[0] % 5 == 0 or done[0] == total:
            progress(text, done[0], total)

    for c in items:
        t = "tv" if c["kind"] == "show" else "movie"
        tid = c.get("tmdb")
        # Without TMDB: the folder and the name the files gave (two shows can share a
        # parent folder, like "Ben 10/Omniverse" and "Ben 10/Ultimate Alien").
        local = h((c.get("root") or c.get("path") or "") + "|" + norm((c.get("guess") or {}).get("title") or c["title"]))
        stem = f"{t}-{tid}" if tid else f"{t}-local-{local}"
        cover = c.get("coverFile") or (img(c.get("posterPath"), "w500", f"{stem}-cover.jpg") if c.get("posterPath") else "")
        backdrop = c.get("backdropFile") or (img(c.get("backdropPath"), "w1280", f"{stem}-backdrop.jpg") if c.get("backdropPath") else "")
        first = c.get("path") or c.get("first")
        if not backdrop and first:
            backdrop = thumb(first, 1920, "30%" if c["kind"] == "show" else "22%")
        entry = {
            "id": ("s:" if c["kind"] == "show" else "m:") + (f"tmdb-{tid}" if tid else local),
            "kind": c["kind"], "title": c["title"], "year": c.get("year") or 0,
            "description": c.get("description") or "", "genres": c.get("genres") or [],
            "cover": cover, "backdrop": backdrop, "source": "local", "added": int(time.time()),
        }
        if tid:
            entry["tmdb"] = tid
        if c["kind"] == "movie":
            entry["path"] = c["path"]
            entry["runtime"] = c.get("runtime") or duration(c["path"])
            subs = walk([os.path.dirname(c["path"])])[1] if os.path.dirname(c["path"]) else []
            entry["subs"] = subs_for(c["path"], subs, -1, None)
            tick(c["title"])
        else:
            entry["root"] = c.get("root", "")
            jobs = []
            for s in c["seasons"]:
                for ep in s["episodes"]:
                    jobs.append((s["number"], ep))

            def one(job):
                sn, ep = job
                e = {"id": f"{entry['id']}:{sn}:{ep['number']}" + (f":{h(ep['path'])[:6]}" if ep.get("duplicate") else ""),
                     "number": ep["number"], "title": ep.get("title") or f"Episode {ep['number']}", "path": ep["path"],
                     "source": "local", "description": ep.get("description", ""), "subs": ep.get("subs", [])}
                e["runtime"] = ep.get("runtime") or duration(ep["path"])
                if ep.get("stillPath"):
                    e["thumb"] = img(ep["stillPath"], "w300", f"{stem}-{sn}-{ep['number']}.jpg")
                if not e.get("thumb"):
                    e["thumb"] = thumb(ep["path"], 640)
                tick(f"{c['title']} · S{sn} E{ep['number']}")
                return sn, e
            with cf.ThreadPoolExecutor(4) as ex:
                results = list(ex.map(one, jobs))
            seasons = {}
            for sn, e in results:
                seasons.setdefault(sn, []).append(e)
            entry["seasons"] = [{"number": n, "episodes": sorted(v, key=lambda e: e["number"])} for n, v in sorted(seasons.items())]
            # The season's own name and portrait poster, when TMDB has them.
            own = {s["number"]: s for s in c["seasons"]}
            for s in entry["seasons"]:
                o = own.get(s["number"], {})
                if o.get("name"):
                    s["name"] = o["name"]
                if o.get("posterUrl"):
                    s["poster"] = download(o["posterUrl"], f"{stem}-s{s['number']}-poster.jpg")
            if tid:
                entry["seasonArt"] = 2
            tick(c["title"])
        entries.append(entry)
    out({"e": "done", "entries": entries})


def cmd_seasons(req):
    """Season names, portrait posters and episode names for shows already in the library.
    {"shows": [{"id", "tmdb", "numbers": [1, 2]}], "key"}
      -> {"shows": {id: {"1": {"name", "poster", "titles": {ep: title}, "descs": {ep: text}}}}}"""
    key = req.get("key") or ""
    result = {}
    for show in req.get("shows") or []:
        tid = show.get("tmdb")
        found = {}
        need = []
        for n in show.get("numbers") or []:
            d = season_details(tid, n, key) if tid and key else {}
            eps = {k: v for k, v in d.items() if isinstance(k, int)}
            titles = {k: v["name"] for k, v in eps.items() if v.get("name") and not generic_ep(v["name"])}
            found[n] = {"name": d.get("_name", ""),
                        "poster": TMDB_IMG + "w342" + d["_poster"] if d.get("_poster") else "",
                        "titles": titles, "descs": {k: v["overview"] for k, v in eps.items() if v.get("overview")}}
            if not found[n]["poster"] or not titles:
                need.append(n)
        if need:
            for n, f in fallback_seasons(tid, need, key).items():
                g = found.setdefault(n, {"name": "", "poster": "", "titles": {}, "descs": {}})
                g["name"] = g["name"] or f.get("name", "")
                g["poster"] = g["poster"] or f.get("poster", "")
                for k, v in f["titles"].items():
                    g["titles"].setdefault(k, v)
                for k, v in f["descs"].items():
                    g["descs"].setdefault(k, v)
        for n, g in found.items():
            g["poster"] = download(g["poster"], f"tv-{tid}-s{n}-poster.jpg") if g["poster"] else ""
        result[show["id"]] = {str(n): g for n, g in found.items()}
    out({"shows": result})


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    req = json.load(sys.stdin) if cmd in ("scan", "search", "match", "finalize", "seasons") else {}
    if cmd == "scan":
        cmd_scan(req)
    elif cmd == "search":
        cmd_search(req)
    elif cmd == "match":
        cmd_match(req)
    elif cmd == "finalize":
        cmd_finalize(req)
    elif cmd == "seasons":
        cmd_seasons(req)
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
