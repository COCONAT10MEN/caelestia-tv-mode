#!/usr/bin/env python3
"""Finds movies and shows in folders for Caelestia TV Mode, matches them with TMDB,
and turns what the user confirmed into Watch library entries.

    scan.py scan      request on stdin -> progress lines, then {"e": "result", "items": [...]}
    scan.py search    {"kind", "query", "year", "key"} -> {"results": [...]}
    scan.py match     {"item", "tmdb", "key"} -> {"item": ...}   (re-match one candidate)
    scan.py parts     {"tmdb", "key"} -> {"title", "parts": [{"number", "name", "year", "episodes", "poster"}]}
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
    return n in GENERIC or not norm(name) or bool(re.fullmatch(r"0\d*", name.strip()))  # ("000": only there to sort by)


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
    c["src"] = {"details": "tmdb", "cover": "tmdb" if c["posterPath"] else "", "backdrop": "tmdb" if c["backdropPath"] else ""}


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
    c["src"] = {"details": "tmdb", "cover": "tmdb" if c["posterPath"] else "", "backdrop": "tmdb" if c["backdropPath"] else ""}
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

# Where each detail came from (shown when you add, check or edit something):
# "tmdb", "anilist", "jikan" (MyAnimeList), "tvmaze", "files" (the file names),
# "frame" (a picture from the video itself).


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


def plain(html):
    """A description without its HTML (TVmaze and AniList send some)."""
    t = re.sub(r"<br\s*/?>", "\n", html or "")
    t = re.sub(r"<[^>]+>", "", t)
    t = re.sub(r"\(Source:[^)]*\)\s*$", "", t.strip())
    return re.sub(r"\n{3,}", "\n\n", t).strip()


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


def trusted(names, found_names, year, found_year):
    """Is a fallback's show really this one? Close names, and the same year when both
    are known. Without a year to compare, the name has to be closer still."""
    sim = max((similarity(a, b) for a in names if a for b in found_names if b), default=0.0)
    if year and found_year:
        if abs(year - found_year) > 1:
            return False
        # Same year: the main title is enough ("Arcane" is "Arcane: League of Legends").
        short = lambda n: re.split(r"\s*[:–—]\s+|\s+-\s+", n)[0]
        sim = max([sim] + [similarity(short(a), short(b)) for a in names if a for b in found_names if b])
        return sim >= 0.85
    return sim >= 0.93


def closest(cands, names, year):
    """[(item, its names, its year)] -> the one that's clearly this show, else the
    closest (fit 60+ of 100), else None: fallbacks are there for when the main source has
    nothing, and the nearest match beats an empty page."""
    best, top = None, 0
    for it, found_names, found_year in cands:
        if trusted(names, found_names, year, found_year):
            return it
        r = rate(names, year, found_names, found_year)
        if r > top:
            best, top = it, r
    return best if top >= 60 else None


def fits(have, count):
    """Our episodes fit a fallback's season (else its numbering is different and its
    names would land on the wrong episodes)."""
    return not have or not count or max(have) <= count + 1


ANI_FIELDS = ("id idMal format episodes title { romaji english } synonyms coverImage { extraLarge large } bannerImage "
              "description genres startDate { year } streamingEpisodes { title thumbnail }")


def anilist_search(names, year):
    cands = []
    for q in names:
        if not q:
            continue
        r = get_json(ANILIST, {"query": "query($s:String){Page(perPage:10){media(search:$s,type:ANIME,sort:SEARCH_MATCH){%s}}}" % ANI_FIELDS,
                                "variables": {"s": q}})
        for m in ((r or {}).get("data") or {}).get("Page", {}).get("media", []):
            if m.get("format") not in ("TV", "TV_SHORT", "ONA"):
                continue
            t = m.get("title") or {}
            c = (m, [t.get("english"), t.get("romaji")] + (m.get("synonyms") or []), (m.get("startDate") or {}).get("year") or 0)
            if trusted(names, c[1], year, c[2]):
                return m
            cands.append(c)
    return closest(cands, names, year)


def anilist_chain(names, year, start=None):
    """The anime's TV seasons in order: its first season (found by name and year), then
    each SEQUEL that is a series."""
    chain = []
    seen = set()
    node = anilist_by_id(start) if start else anilist_search(names, year)
    while node and node["id"] not in seen and len(chain) < 30:
        seen.add(node["id"])
        chain.append(node)
        r = get_json(ANILIST, {"query": "query($id:Int){Media(id:$id){relations{edges{relationType node{%s}}}}}" % ANI_FIELDS,
                                "variables": {"id": node["id"]}})
        edges = ((((r or {}).get("data") or {}).get("Media") or {}).get("relations") or {}).get("edges") or []
        nxt = [e["node"] for e in edges if e.get("relationType") == "SEQUEL" and e["node"].get("format") in ("TV", "TV_SHORT", "ONA")]
        node = nxt[0] if nxt else None
    return chain


def anilist_thumbs(m):
    """{episode: picture} from the streaming services AniList lists ("Episode 3 - ...")."""
    found = {}
    for e in m.get("streamingEpisodes") or []:
        n = re.match(r"\s*(?:Episode|Ep\.?)\s*(\d+)", e.get("title") or "", re.I)
        if n and e.get("thumbnail"):
            found.setdefault(int(n.group(1)), e["thumbnail"])
    if not found:
        return {}
    # The services number a later season on from the first (Episode 13, 14 ...) and
    # sometimes list another season's episodes under this one: only trusted when the
    # numbers fit this season, counted from 1 or carried on from the season before.
    nums = sorted(found)
    count = m.get("episodes") or 0
    if count and len(nums) > count:
        return {}
    if nums[0] == 1:
        return found
    if count and nums[-1] - nums[0] + 1 == len(nums) == count:
        return {k - nums[0] + 1: v for k, v in found.items()}
    return {}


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


def jikan_thumbs(mal):
    found = {}
    page = 1
    while mal and page <= 10:
        r = get_json(f"{JIKAN}anime/{mal}/videos/episodes?page={page}", pause=0.4)
        for e in (r or {}).get("data") or []:
            u = ((e.get("images") or {}).get("jpg") or {}).get("image_url")
            n = e.get("mal_id")
            if u and n and "icon" not in u:
                found.setdefault(int(n), u)
        if not ((r or {}).get("pagination") or {}).get("has_next_page"):
            break
        page += 1
    return found


def tvmaze_show(names, year):
    cands = []
    for q in names:
        if not q:
            continue
        for hit in get_json(TVMAZE + "search/shows?" + urllib.parse.urlencode({"q": q})) or []:
            s = hit.get("show") or {}
            c = (s, [s.get("name")], int((s.get("premiered") or "0")[:4] or 0))
            if trusted(names, c[1], year, c[2]):
                return s
            cands.append(c)
    return closest(cands, names, year)


def tvmaze_seasons(show, names, have):
    """{season: {...}} for the seasons we have, from a TVmaze show already trusted."""
    seasons = {s.get("number"): s for s in get_json(f"{TVMAZE}shows/{show['id']}/seasons") or []}
    eps = get_json(f"{TVMAZE}shows/{show['id']}/episodes") or []
    found = {}
    for n, nums in have.items():
        s = seasons.get(n)
        if not s:
            continue
        mine = [e for e in eps if e.get("season") == n and e.get("number")]
        if not fits(nums, s.get("episodeOrder") or len(mine)):
            continue
        img_ = s.get("image") or {}
        found[n] = {"name": season_title(s.get("name") or "", names, n),
                    "poster": img_.get("original") or img_.get("medium") or "",
                    "titles": {e["number"]: e["name"] for e in mine if e.get("name") and not generic_ep(e["name"])},
                    "descs": {e["number"]: plain(e["summary"]) for e in mine if e.get("summary")},
                    "thumbs": {e["number"]: (e.get("image") or {}).get("original") or (e.get("image") or {}).get("medium")
                               for e in mine if e.get("image")},
                    "src": "tvmaze"}
    return found


def blank(src):
    return {"name": "", "poster": "", "titles": {}, "descs": {}, "thumbs": {}, "src": {}}


def merge_into(g, f, src):
    """Fills what g is missing from f, noting where each piece came from."""
    s = g.setdefault("src", {})
    if f.get("name") and not g["name"]:
        g["name"] = f["name"]
        s["name"] = src
    if f.get("poster") and not g["poster"]:
        g["poster"] = f["poster"]
        s["poster"] = src
    for what in ("titles", "descs", "thumbs"):
        for k, v in (f.get(what) or {}).items():
            if v and k not in g[what]:
                g[what][k] = v
                s.setdefault(what, {})[k] = f.get("srcOf", {}).get(what, src)


def fallback_seasons(names, year, anime, have, ids=None):
    """What the free sources know about the seasons we have ({season: [episode numbers]}):
    {season: {"name", "poster", "titles", "descs", "thumbs", "src"}}. Anime go to AniList
    (each season is its own entry) and MyAnimeList; everything, anime included, to
    TVmaze for what's still missing. A show that doesn't clearly match, or a season whose
    episodes don't fit, is left out rather than guessed."""
    ids = ids or {}
    found = {n: blank(None) for n in have}
    if anime or ids.get("anilist"):
        chain = anilist_chain(names, year, ids.get("anilist"))
        for n in have:
            if not 1 <= n <= len(chain):
                continue
            m = chain[n - 1]
            if not fits(have[n], m.get("episodes")):
                continue
            t = m.get("title") or {}
            thumbs = anilist_thumbs(m)
            titles = jikan_titles(m.get("idMal"))
            f = {"name": season_title(t.get("english") or t.get("romaji") or "", names + [t.get("romaji")], n) if n > 1 else "",
                 "poster": (m.get("coverImage") or {}).get("extraLarge") or (m.get("coverImage") or {}).get("large") or "",
                 "titles": titles, "descs": {}, "thumbs": thumbs, "srcOf": {"titles": "jikan"}}
            merge_into(found[n], f, "anilist")
            if len(thumbs) < len(have[n]):
                merge_into(found[n], {"thumbs": jikan_thumbs(m.get("idMal"))}, "jikan")
    want = {n: nums for n, nums in have.items()
            if not found[n]["poster"] or len(found[n]["titles"]) < len(nums) or len(found[n]["thumbs"]) < len(nums)}
    if want:
        show = get_json(f"{TVMAZE}shows/{int(ids['tvmaze'])}") if ids.get("tvmaze") else tvmaze_show(names, year)
        if show:
            for n, f in tvmaze_seasons(show, names, want).items():
                merge_into(found[n], f, "tvmaze")
    return {n: f for n, f in found.items() if f["name"] or f["poster"] or f["titles"] or f["descs"] or f["thumbs"]}


def anilist_info(m):
    t = m.get("title") or {}
    return {"src": "anilist", "id": m["id"], "anime": True, "title": t.get("english") or t.get("romaji") or "",
            "year": (m.get("startDate") or {}).get("year") or 0, "description": plain(m.get("description")),
            "genres": (m.get("genres") or [])[:3],
            "cover": (m.get("coverImage") or {}).get("extraLarge") or (m.get("coverImage") or {}).get("large") or "",
            "backdrop": m.get("bannerImage") or ""}


def tvmaze_info(s):
    backdrop = ""
    for i in get_json(f"{TVMAZE}shows/{s['id']}/images") or []:
        if i.get("type") == "background":
            backdrop = (((i.get("resolutions") or {}).get("original") or {}).get("url")) or ""
            if backdrop:
                break
    return {"src": "tvmaze", "id": s["id"], "anime": False, "title": s.get("name") or "",
            "year": int((s.get("premiered") or "0")[:4] or 0), "description": plain(s.get("summary")),
            "genres": (s.get("genres") or [])[:3],
            "cover": ((s.get("image") or {}).get("original") or (s.get("image") or {}).get("medium") or ""),
            "backdrop": backdrop}


def anilist_by_id(i):
    r = get_json(ANILIST, {"query": "query($id:Int){Media(id:$id){%s}}" % ANI_FIELDS, "variables": {"id": int(i)}})
    return (((r or {}).get("data") or {}).get("Media")) or None


def fallback_show(names, year, anime=None):
    """A show's own details when TMDB can't give them (no key, not found): cover,
    backdrop, description, genres, year. From AniList (anime) or TVmaze, whichever
    matches; {} when neither clearly does."""
    m = anilist_search(names, year) if anime is not False else None
    if m:
        return anilist_info(m)
    s = tvmaze_show(names, year)
    return tvmaze_info(s) if s else {}


# ============================================================ one season under its own name
# "Beyblade Burst Evolution" is season 2 of Beyblade Burst on TMDB. A title like that is
# matched to the show and to the season it really is: a season then carries "tmdbSeason"
# (and "tmdbOffset", when it starts partway into TMDB's season), and everything that asks
# TMDB for it goes through tmdb_place().

ANIME_MAP = os.environ.get("TV_ANIME_MAP", "https://raw.githubusercontent.com/Fribb/anime-lists/master/anime-list-mini.json")


def anime_map():
    """Which TMDB show and season each anime is (Fribb's anime-lists), kept for a month."""
    if anime_map.data is None:
        dest = os.path.join(CACHE, "anime-list.json")
        if not os.path.exists(dest) or time.time() - os.path.getmtime(dest) > 30 * 86400:
            old = dest + ".old"
            if os.path.exists(dest):
                os.replace(dest, old)
            if not download(ANIME_MAP, os.path.join("..", "anime-list.json")) and os.path.exists(old):
                os.replace(old, dest)
        try:
            with open(dest, encoding="utf-8") as f:
                anime_map.data = [x for x in json.load(f) if isinstance(x, dict)]
        except (OSError, ValueError):
            anime_map.data = []
    return anime_map.data


anime_map.data = None


def on_tmdb(x, kind="tv"):
    """The TMDB ids an anime-lists entry has."""
    t = x.get("themoviedb_id")
    t = t.get(kind) if isinstance(t, dict) else None
    return t if isinstance(t, list) else [t] if t else []


def anime_place(anilist):
    """(tmdb show, season, episodes before it) of an AniList anime, or None."""
    for x in anime_map():
        if x.get("anilist_id") == anilist and on_tmdb(x):
            n = (x.get("season") or {}).get("tmdb")
            return (on_tmdb(x)[0], n, (x.get("episode_offset") or {}).get("tmdb") or 0) if n else None
    return None


def anime_of(tid, season, episode=1):
    """The anime (anime-lists entry) that has this episode of a TMDB season, or None."""
    here = [x for x in anime_map() if tid in on_tmdb(x) and (x.get("season") or {}).get("tmdb") == season
            and ((x.get("episode_offset") or {}).get("tmdb") or 0) < episode]
    return max(here, key=lambda x: (x.get("episode_offset") or {}).get("tmdb") or 0, default=None)


def tmdb_place(s, number=0):
    """(season, episode) on TMDB for an episode of one of our seasons."""
    return int(s.get("tmdbSeason") or s["number"]), number + int(s.get("tmdbOffset") or 0)


def season_in(title, info):
    """The season of a TMDB show a title is about: its number ("Dr. Stone Season 3") or its
    name ("Beyblade Burst Evolution"). 0 when it's just the show."""
    show = [n for n in (info.get("name"), info.get("original_name")) if n]
    if not title or any(norm(title) == norm(n) for n in show):
        return 0
    seasons = [x for x in info.get("seasons") or [] if x.get("season_number")]
    number, _, rest, _ = folder_info(title)
    if number and any(x["season_number"] == number for x in seasons) and any(similarity(rest, n) >= 0.9 for n in show):
        return number
    best, top = 0, 0.9
    for x in seasons:
        name = season_name(x.get("name") or "", x["season_number"])
        r = max([similarity(title, name)] + [similarity(title, f"{n} {name}") for n in show]) if name else 0
        # (A season called just like the show is the show.)
        if r > top and not any(norm(name) == norm(n) for n in show):
            best, top = x["season_number"], r
    return best


def lists(info, season):
    """TMDB doesn't split every show where the makers did (Solo Leveling 2 is in season 1)."""
    return any(x.get("season_number") == season for x in (info or {}).get("seasons") or [])


def alone(c):
    """Only a "season 1": its number says nothing about which season it really is."""
    return c["kind"] == "show" and [s["number"] for s in c.get("seasons") or []] == [1]


def find_place(c, tid=0, sure=0.93):
    """(tmdb show, season, offset) when a title on its own is an anime that TMDB keeps as a
    later season of another show, else None."""
    m = anilist_search([c["guess"]["title"]], c["guess"]["year"]) if alone(c) else None
    t = (m or {}).get("title") or {}
    if not m or max(similarity(c["guess"]["title"], n) for n in [t.get("english"), t.get("romaji")] + (m.get("synonyms") or []) if n) < sure:
        return None
    at = anime_place(m["id"])
    return at if at and (at[1] > 1 or at[2]) and (not tid or at[0] == tid) else None


def place(c, info, season, offset=0):
    """c is one season of the show it matched: that season's own name, year, story and
    poster. Files take its real number; a source's list keeps its own ("keepNumbers")."""
    s = c["seasons"][0]
    x = next((x for x in info.get("seasons") or [] if x.get("season_number") == season), None)
    if not x:
        return
    if not c.get("keepNumbers"):
        s["number"] = season
        for ep in s["episodes"]:
            ep["number"] += offset
        return  # (it joins the show, as that season)
    s["tmdbSeason"], s["tmdbOffset"] = season, offset
    show = info.get("name") or c["title"]
    guess = c["guess"]["title"]
    name = season_name(x.get("name") or "", season)
    # (Its own title, unless that says another season.)
    own = guess if norm(guess) != norm(show) and season_in(guess, info) in (0, season) else ""
    c["title"] = own or (name if norm(show) in norm(name) else f"{show} {name}" if name else f"{show} Season {season}")
    year = (x.get("air_date") or "")[:4]
    c["year"] = int(year) if year.isdigit() else c.get("year", 0)
    c["description"] = x.get("overview") or c.get("description") or ""
    if x.get("poster_path"):
        c["posterPath"] = x["poster_path"]
        c["cover"] = img(x["poster_path"], "w342", f"tv-{info['id']}-s{season}-w342.jpg")
    c["placed"] = season


# ============================================================ every option, graded
# "Change match" and the review list offer what every source found, each with how
# well it fits (0-100): the name, the year, and for a movie its length. The best guess
# is only a guess: you know what it is when you see it.

def short_title(n):
    return re.split(r"\s*[:–—]\s+|\s+-\s+", n or "")[0]


def rate(names, year, found_names, found_year, length=0, found_length=0):
    pairs = [(a, b) for a in names if a for b in found_names if b]
    sim = max([similarity(a, b) for a, b in pairs] + [0.0])
    if (year and found_year and year == found_year) or not year:
        sim = max([sim] + [similarity(short_title(a), short_title(b)) * (0.97 if year else 0.9) for a, b in pairs])
    score = sim * 92
    if year and found_year:
        score += 8 if year == found_year else (3 if abs(year - found_year) == 1 else -30)
    elif not year:
        score += 4
    if length and found_length:
        score += 3 if abs(length - found_length) < 12 * 60 else -15
    return int(max(1, min(100, round(score))))


def search_all(kind, query, year, key, length=0, limit=18):
    """What TMDB, AniList and TVmaze (shows) find for a name, best fit first:
    [{"source", "id", "title", "year", "overview", "poster", "accuracy"}]."""
    names = [query]

    def from_tmdb():
        found = []
        for r in search(kind, query, year, key, limit=10) if key else []:
            found.append({"source": "tmdb", "id": r["id"], "title": result_title(r), "year": result_year(r),
                          "overview": (r.get("overview") or "")[:400], "posterUrl": TMDB_IMG + "w185" + r["poster_path"] if r.get("poster_path") else "",
                          "accuracy": rate(names, year, [result_title(r), r.get("original_title") or r.get("original_name")], result_year(r))})
        return found

    def from_anilist():
        formats = ("MOVIE",) if kind == "movie" else ("TV", "TV_SHORT", "ONA")
        r = get_json(ANILIST, {"query": "query($s:String){Page(perPage:12){media(search:$s,type:ANIME,sort:SEARCH_MATCH){%s}}}" % ANI_FIELDS,
                                "variables": {"s": query}})
        found = []
        for m in ((r or {}).get("data") or {}).get("Page", {}).get("media", []):
            if m.get("format") not in formats:
                continue
            i = anilist_info(dict(m, bannerImage=m.get("bannerImage")))
            t = m.get("title") or {}
            found.append({"source": "anilist", "id": m["id"], "title": i["title"], "year": i["year"], "overview": i["description"][:400],
                          "posterUrl": (m.get("coverImage") or {}).get("large") or "",
                          "accuracy": rate(names, year, [t.get("english"), t.get("romaji")] + (m.get("synonyms") or []), i["year"])})
        return found[:6]

    def from_tvmaze():
        if kind == "movie":
            return []
        found = []
        for hit in get_json(TVMAZE + "search/shows?" + urllib.parse.urlencode({"q": query})) or []:
            sh = hit.get("show") or {}
            y = int((sh.get("premiered") or "0")[:4] or 0)
            found.append({"source": "tvmaze", "id": sh["id"], "title": sh.get("name") or "", "year": y, "overview": plain(sh.get("summary"))[:400],
                          "posterUrl": (sh.get("image") or {}).get("medium") or "",
                          "accuracy": rate(names, year, [sh.get("name")], y)})
        return found[:6]

    with cf.ThreadPoolExecutor(3) as ex:
        parts = [f.result() for f in [ex.submit(from_tmdb), ex.submit(from_anilist), ex.submit(from_tvmaze)]]
    found = sorted((x for p in parts for x in p), key=lambda x: (-x["accuracy"], ["tmdb", "anilist", "tvmaze"].index(x["source"])))[:limit]

    def poster(x):
        u = x.pop("posterUrl")
        x["poster"] = download(u, f"{x['source']}-{kind}-{x['id']}-thumb.jpg") if u else ""
        return x
    with cf.ThreadPoolExecutor(6) as ex:
        return list(ex.map(poster, found))


def tmdb_names(tid, key):
    """The names, year and anime-ness TMDB has for a show (to look it up elsewhere)."""
    info = tmdb(f"tv/{tid}", key) if tid and key else None
    if not info:
        return [], 0, False
    date = info.get("first_air_date") or ""
    anime = info.get("original_language") == "ja" and any(g.get("id") == 16 for g in info.get("genres") or [])
    return [info.get("name"), info.get("original_name")], int(date[:4]) if date[:4].isdigit() else 0, anime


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
            show, source = (fi["title"] if re.fullmatch(r"0\d*", fi["show"]) else "") or fi["show"] or os.path.basename(root), "file"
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
    c["alternatives"] = search_all("movie", c["guess"]["title"], c["guess"]["year"], key, c.get("runtime", 0), limit=12)
    if not key:
        c["confidence"] = c["fileConfidence"]
        c["src"] = {"details": "files"}
        c["notes"].append("Add a TMDB key in Settings to get the cover, the right title and the details.")
        return c
    res = search("movie", c["guess"]["title"], c["guess"]["year"], key)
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
    c["accuracy"] = rate([c["guess"]["title"]], c["guess"]["year"], [result_title(best), best.get("original_title")], result_year(best),
                         c.get("runtime", 0), c.get("tmdbRuntime", 0))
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
    """Episode names, descriptions and stills for the seasons we have: TMDB first, then
    the free fallbacks for whatever it doesn't have."""
    tid = c.get("tmdb")
    data = {}
    if tid and key:
        nums = [tmdb_place(s)[0] for s in c["seasons"]]
        with cf.ThreadPoolExecutor(4) as ex:
            data = dict(zip(nums, ex.map(lambda n: season_details(tid, n, key), nums)))
    for s in c["seasons"]:
        eps = data.get(tmdb_place(s)[0], {})
        ss = s.setdefault("src", {})
        if eps.get("_name"):
            s["name"] = eps["_name"]
            ss["name"] = "tmdb"
        if eps.get("_poster"):
            s["posterUrl"] = TMDB_IMG + "w342" + eps["_poster"]
            ss["poster"] = "tmdb"
        for ep in s["episodes"]:
            es = ep.setdefault("src", {"title": "files"})
            e = eps.get(tmdb_place(s, ep["number"])[1])
            if e:
                ep["tmdbTitle"] = e.get("name") or ""
                ep["description"] = e.get("overview") or ""
                ep["stillPath"] = e.get("still_path") or ""
                if e.get("runtime"):
                    ep["runtime"] = e["runtime"] * 60
                if ep["tmdbTitle"] and not generic_ep(ep["tmdbTitle"]):
                    ep["title"] = ep["tmdbTitle"]
                    es["title"] = "tmdb"
                if ep["description"]:
                    es["description"] = "tmdb"
                if ep["stillPath"]:
                    es["thumb"] = "tmdb"
    # What TMDB didn't have (a season it merged into another, no poster, no names, no
    # pictures), or everything when there's no TMDB: from the free fallbacks.
    have = {tmdb_place(s)[0]: [tmdb_place(s, ep["number"])[1] for ep in s["episodes"]] for s in c["seasons"]
            if not s.get("posterUrl") or any(not ep.get("tmdbTitle") or generic_ep(ep["tmdbTitle"]) or (not ep.get("stillPath") and not c.get("keepNumbers")) for ep in s["episodes"])}
    if not have:
        return
    names, year, anime = tmdb_names(tid, key) if tid and key else ([], 0, None)
    if not names:
        names = [c.get("title"), c["guess"]["title"]]
        year = c.get("year") or c["guess"].get("year") or 0
        anime = c.get("anime")
    more = fallback_seasons(list(dict.fromkeys(n for n in names if n)), year, anime, have, c.get("ids"))
    for s in c["seasons"]:
        f = more.get(tmdb_place(s)[0])
        if not f:
            continue
        ss = s.setdefault("src", {})
        if f["name"] and not s.get("name"):
            s["name"] = f["name"]
            ss["name"] = f["src"].get("name", "")
        if f["poster"] and not s.get("posterUrl"):
            s["posterUrl"] = f["poster"]
            ss["poster"] = f["src"].get("poster", "")
        for ep in s["episodes"]:
            n = tmdb_place(s, ep["number"])[1]
            es = ep.setdefault("src", {"title": "files"})
            t = f["titles"].get(n)
            if t and (not ep.get("tmdbTitle") or generic_ep(ep["tmdbTitle"])):
                ep["tmdbTitle"] = ep["title"] = t
                es["title"] = f["src"].get("titles", {}).get(n, "")
            if f["descs"].get(n) and not ep.get("description"):
                ep["description"] = f["descs"][n]
                es["description"] = f["src"].get("descs", {}).get(n, "")
            if f["thumbs"].get(n) and not ep.get("stillPath"):
                ep["thumbUrl"] = f["thumbs"][n]
                es["thumb"] = f["src"].get("thumbs", {}).get(n, "")


def apply_fallback_show(c, f, only_missing):
    """A show's details from AniList or TVmaze (all of them, or only what's missing)."""
    src = c.setdefault("src", {})
    if not only_missing:
        c["title"] = f["title"] or c["title"]
        c["year"] = f["year"] or c.get("year", 0)
    if f["description"] and (not only_missing or not c.get("description")):
        c["description"] = f["description"]
        src["details"] = f["src"] if not only_missing else src.get("details") or f["src"]
    if f["genres"] and not c.get("genres"):
        c["genres"] = f["genres"]
    if f["cover"] and not c.get("posterPath"):
        c["coverUrl"] = f["cover"]
        c["cover"] = download(f["cover"], f"fb-{h(f['cover'])}.jpg") or c.get("cover", "")
        src["cover"] = f["src"]
    if f["backdrop"] and not c.get("backdropPath"):
        c["backdropUrl"] = f["backdrop"]
        c["backdrop"] = download(f["backdrop"], f"fb-{h(f['backdrop'])}.jpg") or c.get("backdrop", "")
        src["backdrop"] = f["src"]
    c["anime"] = f.get("anime")
    if f.get("id"):
        c["ids"] = {f["src"]: f["id"]}


def check_seasons(c):
    """Compare what we have with what TMDB lists. Returns problems found."""
    have = c.get("tmdbSeasons") or {}
    problems = []
    for s in c["seasons"]:
        n, before = tmdb_place(s)
        count = have.get(str(n))
        top = max(e["number"] for e in s["episodes"]) + before
        if count is None:
            problems.append(f"TMDB doesn't list a Season {n} for this show.")
        elif count and top > count:
            problems.append(f"Season {n} goes up to episode {top}, but TMDB lists {count}.")
    return problems


SOURCE_NAMES = {"tmdb": "TMDB", "anilist": "AniList", "jikan": "MyAnimeList", "tvmaze": "TVmaze",
                "files": "the file names", "frame": "the video"}


def match_show_free(c, note):
    """No TMDB: AniList or TVmaze for the show (when one clearly matches), the files for
    the rest."""
    c["confidence"] = c["fileConfidence"]
    if not c.get("alternatives"):
        c["alternatives"] = search_all("show", c["guess"]["title"], c["guess"]["year"], "", limit=12)
    f = fallback_show([c["guess"]["title"]], c["guess"]["year"])
    if f:
        c["accuracy"] = rate([c["guess"]["title"]], c["guess"]["year"], [f["title"]], f["year"])
        apply_fallback_show(c, f, False)
        fill_episodes(c, "")
        if c["confidence"] == "sure":
            c["confidence"] = "likely"
        c["notes"].insert(0, f"Found on {SOURCE_NAMES[f['src']]} as “{c['title']}”. Check it's the right show.")
    else:
        c.setdefault("src", {})["details"] = "files"
    if note:
        c["notes"].append(note)
    return c


def match_show(c, key):
    if not key:
        return match_show_free(c, "Add a TMDB key in Settings for the best covers, episode names and details.")
    res = search("show", c["guess"]["title"], c["guess"]["year"], key)
    c["alternatives"] = search_all("show", c["guess"]["title"], c["guess"]["year"], key, limit=12)
    at = find_place(c, sure=0.7) if not res or res[0]["_sim"] <= 0.72 else None
    info = tmdb(f"tv/{at[0]}", key) if at else None
    if lists(info, at and at[1]):
        apply_show(c, info, key)
        place(c, info, at[1], at[2])
        fill_episodes(c, key)
        c["confidence"] = "likely"
        c["notes"].insert(0, f"“{c['guess']['title']}” is season {at[1]} of “{info.get('name')}”. Check it's right.")
        return c
    if not res:
        match_show_free(c, "")
        c["confidence"] = "unsure"
        c["notes"].insert(0, "TMDB has no show called that. Search for it by another name, or keep it as it is."
                          + (f" (Details from {SOURCE_NAMES[c['src']['details']]} for now.)" if c.get("src", {}).get("details") in SOURCE_NAMES else ""))
        return c
    if res[0]["_sim"] <= 0.72:
        # TMDB's best is a poor fit: the free sources may know it better.
        match_show_free(c, "")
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
    # A title that's really a later season of a show (its name or number says so, or it's an
    # anime TMDB files that way).
    at = None
    if alone(c) and norm(c["guess"]["title"]) not in (norm(info.get("name")), norm(info.get("original_name"))):
        n = season_in(c["guess"]["title"], info)
        at = (info["id"], n, 0) if n else find_place(c, info["id"] if r["_sim"] > 0.95 else 0)
        if at and at[0] != info["id"]:
            info = tmdb(f"tv/{at[0]}", key) or info
        if at and at[0] == info["id"] and not lists(info, at[1]):
            # AniList has it as its own show, with its own names and pictures.
            return match_show_free(c, "")
    apply_show(c, info, key)
    if at and at[0] == info["id"] and (at[1] > 1 or at[2]):
        place(c, info, at[1], at[2])
        best_problems = check_seasons(c)
        c["notes"].insert(0, f"“{c['guess']['title']}” is season {at[1]} of “{info.get('name')}”.")
    c["accuracy"] = rate([c["guess"]["title"]], c["guess"]["year"], [result_title(r), r.get("original_name")], result_year(r))
    fill_episodes(c, key)
    # TMDB without a poster, backdrop or description for it: the free sources' own.
    if not c.get("posterPath") or not c.get("backdropPath") or not c.get("description"):
        names, year, anime = tmdb_names(c["tmdb"], key)
        f = fallback_show(names, year, anime)
        if f:
            apply_fallback_show(c, f, True)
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

def moved(known, vids):
    """[[old, new]]: library files that are gone and turn up here under the same folder and
    file name (a folder moved or renamed above them). Only when that's the one match."""
    tail = lambda p: os.sep.join(p.split(os.sep)[-2:])
    gone, here = {}, {}
    for p in known:
        if p.startswith("/") and not os.path.exists(p):
            gone.setdefault(tail(p), []).append(p)
    for v in vids:
        here.setdefault(tail(v), []).append(v)
    return [[g[0], here[t][0]] for t, g in gone.items() if len(g) == 1 and len(here.get(t, [])) == 1]


def cmd_scan(req):
    key = (req.get("key") or "").strip()
    kind = req.get("kind") or "auto"
    paths = [os.path.expanduser(p) for p in req.get("paths") or [] if p]
    known = set(req.get("known") or [])
    ignore = set(req.get("ignore") or [])
    progress("Looking through the folder…")
    vids, subs = walk(paths, req.get("exclude") or [], int(req.get("settle") or 0))
    moves = moved(known, vids)
    if moves:
        out({"e": "moved", "moves": moves})
        known |= {new for _, new in moves}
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
    out({"results": search_all(req.get("kind") or "movie", req.get("query") or "", int(req.get("year") or 0), key,
                               int(req.get("length") or 0))})


def cmd_match(req):
    pick = req.get("pick") or ({"source": "tmdb", "id": req["tmdb"]} if req.get("tmdb") else None)
    out({"item": repick(req["item"], pick, (req.get("key") or "").strip())})


def repick(c, pick, key):
    """The user picked a match for a candidate (None: keep the file names): {"source", "id",
    "accuracy"}, with "season" when it's one season of that show."""
    # An anime TMDB has too: TMDB's episode names and pictures, for the season it is.
    if pick and pick.get("source") == "anilist" and key and alone(c):
        at = anime_place(int(pick["id"]))
        if at and lists(tmdb(f"tv/{at[0]}", key), at[1]):
            pick = dict(pick, source="tmdb", id=at[0], season=at[1], offset=at[2])
    tid = pick["id"] if pick and pick.get("source") == "tmdb" else None
    for k in ("tmdb", "tmdbSeasons", "posterPath", "backdropPath", "tmdbRuntime", "coverUrl", "backdropUrl", "src", "anime", "ids", "accuracy"):
        c.pop(k, None)
    for s in c.get("seasons", []):
        s.pop("src", None)
        for k in ("posterUrl", "name", "tmdbSeason", "tmdbOffset"):
            s.pop(k, None)
        for ep in s["episodes"]:
            ep.pop("thumbUrl", None)
            ep["src"] = {"title": "files"}
    if pick and pick.get("source") in ("anilist", "tvmaze"):
        m = anilist_by_id(pick["id"]) if pick["source"] == "anilist" else get_json(f"{TVMAZE}shows/{int(pick['id'])}")
        c["description"], c["cover"], c["genres"], c["backdrop"] = "", "", [], c.get("frame", "")
        if m:
            f = anilist_info(m) if pick["source"] == "anilist" else tvmaze_info(m)
            apply_fallback_show(c, f, False)
            if c["kind"] == "show":
                fill_episodes(c, "")
        c["accuracy"] = pick.get("accuracy") or 0
        c["confidence"] = "sure" if m else "unsure"
        c["notes"] = [f"You picked this match, from {SOURCE_NAMES[pick['source']]}." if m else
                      f"{SOURCE_NAMES[pick['source']]} didn't answer. Try again in a bit."]
    elif not tid:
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
        c["src"] = {"details": "files"}
        c["notes"] = ["Kept as the files name it, without TMDB."]
    elif c["kind"] == "movie":
        c["accuracy"] = pick.get("accuracy") or 0
        apply_movie(c, tmdb(f"movie/{tid}", key) or {"id": tid}, key)
        c["confidence"] = "sure"
        c["notes"] = [n for n in c["notes"] if n.startswith("Found in")] + ["You picked this match."]
    else:
        c["accuracy"] = pick.get("accuracy") or 0
        info = tmdb(f"tv/{tid}", key) or {"id": tid}
        apply_show(c, info, key)
        if pick.get("season") and alone(c) and (int(pick["season"]) > 1 or pick.get("offset")):
            place(c, info, int(pick["season"]), int(pick.get("offset") or 0))
        fill_episodes(c, key)
        problems = check_seasons(c)
        c["confidence"] = "likely" if problems else "sure"
        c["notes"] = problems[:2] + [n for n in c["notes"] if n.startswith(("Two files", "Season", "No season"))
                                     and "TMDB" not in n] + ["You picked this match."]
    c["notes"] = list(dict.fromkeys(c["notes"]))
    return c


def cmd_parts(req):
    """A TMDB show's seasons, for saying which one something is."""
    info = tmdb(f"tv/{int(req.get('tmdb') or 0)}", (req.get("key") or "").strip()) or {}
    seasons = [x for x in info.get("seasons") or [] if x.get("season_number")]

    def one(x):
        n = x["season_number"]
        return {"number": n, "name": season_name(x.get("name") or "", n), "episodes": x.get("episode_count") or 0,
                "year": int((x.get("air_date") or "0")[:4] or 0), "overview": (x.get("overview") or "")[:400],
                "poster": img(x.get("poster_path"), "w342", f"tv-{info['id']}-s{n}-w342.jpg")}
    with cf.ThreadPoolExecutor(6) as ex:
        out({"title": info.get("name") or "", "parts": list(ex.map(one, seasons))})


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
        src = dict(c.get("src") or {})
        cover = c.get("coverFile") or (img(c.get("posterPath"), "w500", f"{stem}-cover.jpg") if c.get("posterPath") else "")
        if not cover and c.get("coverUrl"):
            cover = download(c["coverUrl"], f"{stem}-cover.jpg")
        backdrop = c.get("backdropFile") or (img(c.get("backdropPath"), "w1280", f"{stem}-backdrop.jpg") if c.get("backdropPath") else "")
        if not backdrop and c.get("backdropUrl"):
            backdrop = download(c["backdropUrl"], f"{stem}-backdrop.jpg")
        first = c.get("path") or c.get("first")
        if not backdrop and first:
            backdrop = thumb(first, 1920, "30%" if c["kind"] == "show" else "22%")
            src["backdrop"] = "frame"
        if c.get("coverFile"):
            src["cover"] = "you"
        if c.get("backdropFile"):
            src["backdrop"] = "you"
        src.setdefault("details", "files")
        entry = {
            "id": ("s:" if c["kind"] == "show" else "m:") + (f"tmdb-{tid}" if tid else local),
            "kind": c["kind"], "title": c["title"], "year": c.get("year") or 0,
            "description": c.get("description") or "", "genres": c.get("genres") or [],
            "cover": cover, "backdrop": backdrop, "source": "local", "added": int(time.time()),
        }
        if tid:
            entry["tmdb"] = tid
        entry["src"] = {k: v for k, v in src.items() if v}
        if c.get("ids"):
            entry["ids"] = c["ids"]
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
                es = dict(ep.get("src") or {"title": "files"})
                # Episode pictures are always a frame from the episode itself (online
                # stills were often a season's poster or another episode's).
                e["thumb"] = thumb(ep["path"], 640)
                es["thumb"] = "frame"
                e["src"] = {k: v for k, v in es.items() if v}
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
                if o.get("tmdbSeason"):
                    s["tmdbSeason"], s["tmdbOffset"] = o["tmdbSeason"], o.get("tmdbOffset") or 0
                if o.get("posterUrl"):
                    s["poster"] = download(o["posterUrl"], f"{stem}-s{s['number']}-poster.jpg")
                if o.get("src"):
                    s["src"] = {k: v for k, v in o["src"].items() if v and (k != "poster" or s.get("poster")) and (k != "name" or s.get("name"))}
            entry["seasonArt"] = 3
            tick(c["title"])
        entries.append(entry)
    out({"e": "done", "entries": entries})


def cmd_seasons(req):
    """Catching up shows already in the library: season names and posters, episode names,
    descriptions and pictures they're missing (TMDB first, then the free fallbacks), and
    for a show TMDB never matched, its cover, backdrop and description.
    {"shows": [{"id", "tmdb", "title", "year", "have": {season: [episodes]},
                "frames": {season: [episodes with only a video frame]}, "needShow": bool}], "key"}
      -> {"shows": {id: {"seasons": {season: {"name", "poster", "titles", "descs",
            "thumbs": {ep: file}, "src"}}, "show": {...}}}}"""
    key = req.get("key") or ""
    result = {}
    for show in req.get("shows") or []:
        tid = show.get("tmdb")
        have = {int(n): v for n, v in (show.get("have") or {}).items()}
        # Episodes whose picture is only a frame from the video: those get a real one.
        # (Not any more: episode pictures stay frames from the video.)
        frames = {}
        stem = f"tv-{tid}" if tid else f"tv-local-{h(show['id'])}"
        found = {}
        need = {}
        for n, nums in have.items():
            # (One season under its own name isn't TMDB's season of that number: skipped,
            # its names came with the match.)
            if str(n) in (show.get("placed") or []):
                continue
            d = season_details(tid, n, key) if tid and key else {}
            eps = {k: v for k, v in d.items() if isinstance(k, int)}
            g = blank(None)
            if d.get("_name"):
                g["name"] = d["_name"]
                g["src"]["name"] = "tmdb"
            if d.get("_poster"):
                g["poster"] = TMDB_IMG + "w342" + d["_poster"]
                g["src"]["poster"] = "tmdb"
            for k, v in eps.items():
                if v.get("name") and not generic_ep(v["name"]):
                    g["titles"][k] = v["name"]
                    g["src"].setdefault("titles", {})[k] = "tmdb"
                if v.get("overview"):
                    g["descs"][k] = v["overview"]
                    g["src"].setdefault("descs", {})[k] = "tmdb"
                if v.get("still_path"):
                    g["thumbs"][k] = TMDB_IMG + "w300" + v["still_path"]
                    g["src"].setdefault("thumbs", {})[k] = "tmdb"
            found[n] = g
            if not g["poster"] or any(k not in g["titles"] or (k not in g["thumbs"] and k in frames.get(n, [])) for k in nums):
                need[n] = nums
        names, year, anime = tmdb_names(tid, key) if tid and key else ([], 0, None)
        if not names:
            names, year = [show.get("title")], show.get("year") or 0
        names = list(dict.fromkeys(n for n in names if n))
        info = {}
        if show.get("needShow"):
            f = fallback_show(names, year, anime)
            if f:
                info = {"description": f["description"], "genres": f["genres"], "src": f["src"],
                        "cover": download(f["cover"], f"{stem}-cover-fb.jpg") if f["cover"] else "",
                        "backdrop": download(f["backdrop"], f"{stem}-backdrop-fb.jpg") if f["backdrop"] else ""}
                anime = f.get("anime") if anime is None else anime
        if need:
            for n, f in fallback_seasons(names, year, anime, need, show.get("ids")).items():
                g = found[n]
                for k in ("name", "poster"):
                    if f[k] and not g[k]:
                        g[k] = f[k]
                        g["src"][k] = f["src"].get(k, "")
                for what in ("titles", "descs", "thumbs"):
                    for k, v in f[what].items():
                        if v and k not in g[what]:
                            g[what][k] = v
                            g["src"].setdefault(what, {})[k] = f["src"].get(what, {}).get(k, "")
        for n, g in found.items():
            g["poster"] = download(g["poster"], f"{stem}-s{n}-poster.jpg") if g["poster"] else ""
            g["thumbs"] = {k: download(u, f"{stem}-{n}-{k}{'' if g['src'].get('thumbs', {}).get(k) == 'tmdb' else '-fb'}.jpg")
                           for k, u in g["thumbs"].items() if k in frames.get(n, [])}
            g["thumbs"] = {k: v for k, v in g["thumbs"].items() if v}
        result[show["id"]] = {"seasons": {str(n): g for n, g in found.items()}, "show": info}
    out({"shows": result})


def frames_cmd():
    """stdin [{"key", "path"}] -> {key: frame file}: a picture from each episode."""
    try:
        jobs = json.loads(sys.stdin.read() or "[]")
    except ValueError:
        jobs = []
    with cf.ThreadPoolExecutor(4) as ex:
        got = list(ex.map(lambda j: (j.get("key"), thumb(j.get("path") or "", 640)), jobs))
    out({k: v for k, v in got if k and v})


def art_of(req):
    """Every poster and backdrop the sources have for a show or movie, for picking one:
    {"posters": [{"url", "thumb", "src", "lang", "w", "h", "season"}], "backdrops": [...],
     "failed": [sources that didn't answer]}. "season" is the TMDB season it's really about,
    and those come first."""
    key = (req.get("key") or "").strip()
    show = req.get("kind") == "show"
    kind = "tv" if show else "movie"
    title, year = req.get("title") or "", int(req.get("year") or 0)
    tid, season = int(req.get("tmdb") or 0), int(req.get("season") or 0)
    ids = req.get("ids") or {}
    if not tid and title and key:
        hit = next(iter(search("show" if show else "movie", title, year, key)), None)
        # (Only a close name: another show's posters are worse than none.)
        tid = hit["id"] if hit and hit["_sim"] > 0.85 else 0

    def pic(url, small, src, lang="", w=0, h_=0, season=0):
        return {"url": url, "thumb": small, "src": src, "lang": lang or "", "w": w or 0, "h": h_ or 0, "season": season}

    def tmdb_pics(lst, big, small, n=0):
        return [pic(TMDB_IMG + big + i["file_path"], TMDB_IMG + small + i["file_path"], "tmdb", i.get("iso_639_1"),
                    i.get("width"), i.get("height"), n) for i in (lst or [])[:60] if i.get("file_path")]

    def from_tmdb():
        if not tid or not key:
            return [], []
        own = (tmdb(f"tv/{tid}/season/{season}/images", key) or {}) if season and show else {}
        got = tmdb(f"{kind}/{tid}/images", key)
        if got is None:
            raise OSError
        # (A season has no backdrops of its own there: its episodes' pictures.)
        stills = (tmdb(f"tv/{tid}/season/{season}", key) or {}).get("episodes") if season and show else []
        return (tmdb_pics(own.get("posters"), "w780", "w342", season) + tmdb_pics(got.get("posters"), "w780", "w342"),
                [pic(TMDB_IMG + "original" + e["still_path"], TMDB_IMG + "w300" + e["still_path"], "tmdb", season=season)
                 for e in stills or [] if e.get("still_path")][:24] + tmdb_pics(got.get("backdrops"), "original", "w500"))

    def from_anilist():
        x = anime_of(tid, season or 1) if tid and show else next((x for x in anime_map() if tid and tid in on_tmdb(x, "movie")), None)
        i = ids.get("anilist") or (x or {}).get("anilist_id")
        m = anilist_by_id(i) if i else None
        if not m:
            return [], []
        c = m.get("coverImage") or {}
        return ([pic(c["extraLarge"], c.get("large") or c["extraLarge"], "anilist")] if c.get("extraLarge") else [],
                [pic(m["bannerImage"], m["bannerImage"], "anilist", season=season if x and not ids.get("anilist") else 0)]
                if m.get("bannerImage") else [])

    def from_tvmaze():
        if not show:
            return [], []
        names, y = (tmdb_names(tid, key)[:2] if tid and key else ([], 0))
        m = {"id": ids["tvmaze"]} if ids.get("tvmaze") else tvmaze_show([n for n in names if n] or [title], y or year)
        posters, backdrops = [], []
        for i in (get_json(f"{TVMAZE}shows/{m['id']}/images") if m else None) or []:
            r = i.get("resolutions") or {}
            o, small = r.get("original") or {}, (r.get("medium") or r.get("original") or {}).get("url")
            to = posters if i.get("type") == "poster" else backdrops if i.get("type") == "background" else None
            if o.get("url") and to is not None:
                to.append(pic(o["url"], small, "tvmaze", "", o.get("width"), o.get("height")))
        return posters, backdrops

    posters, backdrops, failed = [], [], []
    with cf.ThreadPoolExecutor(3) as ex:
        jobs = [(n, ex.submit(f)) for n, f in (("tmdb", from_tmdb), ("anilist", from_anilist), ("tvmaze", from_tvmaze))]
        for n, j in jobs:
            try:
                p, b = j.result()
                posters += p
                backdrops += b
            except (OSError, KeyError, TypeError, ValueError):
                failed.append(n)
    # The season's own first (its key art before frames of it), then as the sources rank them.
    backdrops.sort(key=lambda p: (not p["season"], p["season"] and p["src"] == "tmdb"))
    return {"tmdb": tid, "posters": list({p["url"]: p for p in reversed(posters)}.values())[::-1],
            "backdrops": list({p["url"]: p for p in backdrops}.values()), "failed": failed}


def picked(url):
    ext = os.path.splitext(urllib.parse.urlparse(url).path)[1].lower()
    name = "picked-" + hashlib.sha1(url.encode()).hexdigest()[:16] + (ext if ext in (".jpg", ".jpeg", ".png", ".webp") else ".jpg")
    return download(url, name) if url.startswith(("http://", "https://")) else ""


def cmd_backdrop(req):
    """A backdrop that's really about this season ("season", as in art), saved: {"path", "src",
    "failed"} ("" when there's none that fills a screen: AniList's are often thin banners)."""
    got = art_of(req)
    for p in [p for p in got["backdrops"] if p["season"]][:4]:
        path = picked(p["url"])
        size = run(["ffprobe", "-v", "error", "-show_entries", "stream=width,height", "-of", "csv=p=0", path], 20) if path else None
        try:
            w, h_ = (int(x) for x in size.stdout.strip().split(",")[:2])
        except (AttributeError, ValueError):
            continue
        if h_ >= 600 and 1.5 < w / h_ < 2.1:
            return out({"path": path, "src": p["src"], "failed": []})
    out({"path": "", "src": "", "failed": got["failed"]})


def cmd_save(req):
    """A picked picture saved with the other artwork: {"path"} ("" when it failed)."""
    out({"path": picked(req.get("url") or "")})


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "frames":
        return frames_cmd()
    req = json.load(sys.stdin) if cmd in ("scan", "search", "match", "finalize", "seasons", "parts", "art", "backdrop", "save") else {}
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
    elif cmd == "parts":
        cmd_parts(req)
    elif cmd == "art":
        out(art_of(req))
    elif cmd == "backdrop":
        cmd_backdrop(req)
    elif cmd == "save":
        cmd_save(req)
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
