#!/usr/bin/env python3
"""Where an episode's (or a movie's) intro and credits are, for Skip intro and Skip credits.

    skips.py find    {"items": [ITEM, ...], "key"} on stdin -> {"times": {id: TIMES}}
    skips.py listen  {"item": ITEM, "others": [ITEM, ...]} on stdin -> {"times": {id: TIMES}},
                     and "missing": "chromaprint" when it can't listen for want of it
    skips.py check   a self-check of the ranking and the listening (no network)

ITEM   {"id", "kind": "show" | "movie", "title", "year", "tmdb", "ids", "season", "number"
        (as TMDB counts them), "duration" (seconds, 0: not known), "path" or "plugin" +
        "remote" + "options", "known": TIMES found before (they are ranked with the new)}
TIMES  {"intro": [CHOICE, ...], "outro": [CHOICE, ...]}, the surest first:
CHOICE {"start", "end" (seconds), "length" (of the cut they were taken on, 0: not known),
        "by": [sources], "score": 0-1}

find asks IntroDB, TheIntroDB, SkipDB and (for anime) AniSkip, all at once. Sources that
agree are one choice, and surer for it. listen needs no database: the opening and the
ending are the same music in every episode, so it compares the sound of two of them
(fpcalc, of chromaprint).
"""

import concurrent.futures as cf
import json
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
from collections import Counter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import scan  # noqa: E402  (our own helper, beside this one)

INTRODB = os.environ.get("TV_INTRODB_API", "https://api.introdb.app/")
THEINTRODB = os.environ.get("TV_THEINTRODB_API", "https://api.theintrodb.org/v3/")
SKIPDB = os.environ.get("TV_SKIPDB_API", "https://api.skipdb.tv/api/")
ANISKIP = os.environ.get("TV_ANISKIP_API", "https://api.aniskip.com/v2/")
PRINTS = os.path.join(scan.CACHE, "prints")
HEAD, TAIL = 420, 300  # how much of the start and the end is listened to
STEP = 1365 / 11025  # seconds between two of fpcalc's numbers
MIDDLE = 0.8  # a number is about the sound this far after its start (measured on real episodes)


def num(x):
    return float(x) if isinstance(x, (int, float)) and not isinstance(x, bool) else 0.0


def choice(start, end, by, score, length=0):
    return {"start": round(num(start), 1), "end": round(num(end), 1), "length": round(num(length), 1), "by": [by], "score": score}


# ===================================================================== the databases

def imdb_of(it, key):
    kind = "tv" if it["kind"] == "show" else "movie"
    if it.get("tmdb") and key:
        found = (scan.tmdb(f"{kind}/{int(it['tmdb'])}/external_ids", key) or {}).get("imdb_id")
        if found:
            return found
    if it["kind"] == "show" and it.get("title"):
        return ((scan.tvmaze_show([it["title"]], int(num(it.get("year")))) or {}).get("externals") or {}).get("imdb") or ""
    return ""


def mal_of(it):
    """(MyAnimeList id, episode there) of an anime, else (0, 0)."""
    n = int(num(it.get("number"))) or 1
    if it["kind"] == "movie":
        x = next((x for x in scan.anime_map() if it.get("tmdb") and it["tmdb"] in scan.on_tmdb(x, "movie")), None)
        return ((x or {}).get("mal_id") or 0), 1
    ani = (it.get("ids") or {}).get("anilist")
    x = next((x for x in scan.anime_map() if x.get("anilist_id") == ani), None) if ani else \
        scan.anime_of(it.get("tmdb"), int(num(it.get("season"))) or 1, n) if it.get("tmdb") else None
    before = 0 if ani else ((x or {}).get("episode_offset") or {}).get("tmdb") or 0
    return ((x or {}).get("mal_id") or 0), n - before


def query(url, **params):
    return scan.get_json(url + "?" + urllib.parse.urlencode({k: v for k, v in params.items() if v})) or {}


def where(it):
    return {} if it["kind"] == "movie" else {"season": int(it["season"]), "episode": int(it["number"])}


def introdb(it, imdb):
    if not imdb:
        return []
    r = query(INTRODB + "segments", imdb_id=imdb, **(where(it) or {"is_movie": "true"}))
    # Its confidence is how far the people who sent times agree; one person is less sure.
    return [(kind, choice(x.get("start_sec"), x.get("end_sec"), "introdb",
                          0.55 + 0.2 * min(1, num(x.get("confidence"))) + 0.1 * min(1, num(x.get("submission_count")) / 3)))
            for kind, x in (("intro", r.get("intro")), ("outro", r.get("outro"))) if isinstance(x, dict)]


def theintrodb(it, imdb):
    if not it.get("tmdb") and not imdb:
        return []
    r = query(THEINTRODB + "media", tmdb_id=it.get("tmdb"), imdb_id="" if it.get("tmdb") else imdb,
              duration_ms=int(num(it.get("duration")) * 1000), **where(it))
    found = []
    for kind, name in (("intro", "intro"), ("outro", "credits")):
        for x in r.get(name) or []:
            # (No start: from the beginning. No end: to the end of the video.)
            end = x.get("end_ms") or (num(it.get("duration")) * 1000 if kind == "outro" else 0)
            if end or kind == "outro":
                found.append((kind, choice(num(x.get("start_ms")) / 1000, (end or num(x.get("start_ms")) + 60000) / 1000, "theintrodb", 0.75)))
    return found


def skipdb(it, imdb):
    if not imdb:
        return []
    r = query(SKIPDB + "segments", imdb_id=imdb, duration=int(num(it.get("duration"))), **where(it)).get("segments") or {}
    return [(kind, choice(num(x.get("start_ms")) / 1000, num(x.get("end_ms")) / 1000, "skipdb", 0.55 + 0.25 * min(1, num(x.get("confidence")))))
            for kind, x in (("intro", r.get("intro")), ("outro", r.get("outro"))) if isinstance(x, dict)]


def aniskip(it, _):
    mal, n = mal_of(it)
    if not mal or n < 1:
        return []
    r = scan.get_json(f"{ANISKIP}skip-times/{mal}/{n}?types=op&types=ed&types=mixed-op&types=mixed-ed&episodeLength=0") or {}
    return [("intro" if x["skipType"].endswith("op") else "outro",
             choice((x.get("interval") or {}).get("startTime"), (x.get("interval") or {}).get("endTime"), "aniskip", 0.65, x.get("episodeLength")))
            for x in r.get("results") or [] if x.get("skipType", "").endswith(("op", "ed"))]


def fits(kind, x, duration):
    """Could these be an intro's (or the credits') times at all? People send wrong ones."""
    long = x["end"] - x["start"]
    total = duration or x["length"]
    if x["start"] < 0 or not 5 <= long <= (240 if kind == "intro" else 900):
        return False
    if kind == "intro":
        return x["start"] < (min(900, total * 0.45) if total else 900)
    return x["start"] > total * 0.5 and (not duration or x["start"] < duration + max(0, x["length"] - duration)) if total else x["start"] > 240


def rank(kind, found, duration):
    """Every source's times, those that agree (within 4 s) as one choice, surest first."""
    groups = []
    for x in sorted((x for x in found if fits(kind, x, duration)), key=lambda x: -x["score"]):
        x = dict(x, by=list(x["by"]))
        # Credits are compared by how far they are from the end.
        end = lambda y: y["length"] if kind == "outro" and y["length"] and duration else duration
        same = next((g for g in groups if abs((g["start"] - end(g)) - (x["start"] - end(x))) <= 4 and abs((g["end"] - end(g)) - (x["end"] - end(x))) <= 8), None)
        if same:
            new = [b for b in x["by"] if b not in same["by"]]
            same["by"] += new
            same["score"] += 0.1 * len(new)
        else:
            groups.append(x)
    for g in groups:
        g["score"] = round(max(0.05, min(0.99, g["score"])), 2)
    return sorted(groups, key=lambda x: -x["score"])[:5]


def find(it, key):
    imdb = imdb_of(it, key)
    with cf.ThreadPoolExecutor(4) as ex:
        jobs = [ex.submit(f, it, imdb) for f in (introdb, theintrodb, skipdb, aniskip)]
        found = []
        for j in jobs:
            try:
                found += j.result()
            except (KeyError, TypeError, ValueError, AttributeError):
                pass  # (an answer that isn't what it says it is)
    for _, x in found:
        # Taken on a cut of another length: an ad break or a studio logo may shift it.
        if num(it.get("duration")) and x["length"] and abs(x["length"] - num(it["duration"])) > 15:
            x["score"] -= 0.15
    return together(it, {k: [x for kind, x in found if kind == k] for k in ("intro", "outro")}, "listen")


def together(it, new, keep=""):
    """New times ranked with the ones known before (keep: only that source's old ones)."""
    known = it.get("known") or {}
    return {k: rank(k, new[k] + [x for x in known.get(k) or [] if not keep or x["by"] == [keep]], num(it.get("duration")))
            for k in ("intro", "outro")}


# ===================================================================== listening

def source_of(it):
    """(what ffmpeg opens, its options) for a file, or what its plugin says to stream."""
    if it.get("path"):
        return (it["path"], []) if os.path.exists(it["path"]) else ("", [])
    import sources
    p = sources.find(it.get("plugin") or "")
    if not p or not it.get("remote"):
        return "", []
    s, _ = sources.run(p, ["stream", "movie" if it["kind"] == "movie" else "episode", str(it["remote"])], 60, it.get("options"))
    if not s:
        return "", []
    # The smallest picture it has: only the sound is used.
    sizes = [(int(re.sub(r"\D", "", q["label"]) or 9999), q["url"]) for q in s["qualities"]]
    headers = "".join(f"{k}: {v}\r\n" for k, v in s["headers"].items())
    return (min(sizes)[1] if sizes else s["url"]), (["-headers", headers] if headers else [])


def print_file(it):
    return os.path.join(PRINTS, scan.h(it["id"]) + ".json")


def prints(it):
    """{"head", "tail": [numbers, one every STEP seconds], "tailAt", "length"}: the sound of
    its start and end, as chromaprint hears it. Kept, so an episode is listened to once."""
    try:
        with open(print_file(it), encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        pass
    src, opts = source_of(it)
    if not src:
        return None
    r = scan.run(["ffprobe", "-v", "error", *opts, "-show_entries", "format=duration", "-of", "csv=p=0", src], 40)
    length = num(json.loads(r.stdout.strip())) if r and re.fullmatch(r"[\d.]+", r.stdout.strip()) else 0
    if length < 300:
        return None
    got = {"length": length, "tailAt": max(0, length - TAIL)}
    with tempfile.TemporaryDirectory() as tmp:
        def part(name, at, long):
            wav = os.path.join(tmp, name + ".wav")
            scan.run(["ffmpeg", "-nostdin", "-v", "error", *opts, "-ss", str(at), "-t", str(long), "-i", src,
                      "-map", "0:a:0", "-vn", "-ac", "1", "-ar", "11025", wav], 150)
            r = scan.run(["fpcalc", "-raw", "-json", "-length", "0", wav], 60) if os.path.exists(wav) else None
            j = json.loads(r.stdout) if r and r.returncode == 0 else {}
            if len(j.get("fingerprint") or []) > 100:
                got[name] = j["fingerprint"]
        with cf.ThreadPoolExecutor(2) as ex:
            list(ex.map(lambda p: part(*p), [("head", 0, min(HEAD, length / 2)), ("tail", got["tailAt"], TAIL)]))
    if "head" not in got or "tail" not in got:
        return None
    os.makedirs(PRINTS, exist_ok=True)
    tmp = print_file(it) + ".part"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(got, f)
    os.replace(tmp, print_file(it))
    return got


def common(a, b, step, least):
    """The longest stretch two fingerprints share: (seconds, start in a, start in b)."""
    need = int(least / step)
    # The same music has many numbers (nearly) alike at one distance: only the likeliest
    # distances are looked at closely. (40: silence is the same number over and over.)
    at = {}
    for j, y in enumerate(b):
        at.setdefault(y >> 12, []).append(j)
    votes = Counter(i - j for i, x in enumerate(a) for j in at.get(x >> 12, ())[:40])
    best = (0, 0, 0)
    for off, _ in votes.most_common(60):
        i, j = max(0, off), max(0, -off)
        # Bits that differ (of 32), over nine of them (a second): under 8 each it's the same sound.
        bits = [(x ^ y).bit_count() for x, y in zip(a[i:], b[j:])]
        near, long = sum(bits[:4]), 0
        for k in range(len(bits)):
            near += (bits[k + 4] if k + 4 < len(bits) else 0) - (bits[k - 5] if k >= 5 else 0)
            long = long + 1 if near <= 72 else 0
            if long > best[0]:
                best = (long, i + k - long + 1, j + k - long + 1)
    return tuple(x * step for x in best) if best[0] >= need else None


def compare(a, b):
    """({times of a}, {times of b}) from their prints."""
    out = ({"intro": [], "outro": []}, {"intro": [], "outro": []})
    for kind, part, least in (("intro", "head", 15), ("outro", "tail", 15)):
        hit = common(a[part], b[part], STEP, least)
        if hit:
            for side, at, x in ((a, hit[1], out[0]), (b, hit[2], out[1])):
                start = at + MIDDLE + (side["tailAt"] if kind == "outro" else 0)
                end = start + hit[0]
                # Within three seconds of the end is the end.
                end = side["length"] if side["length"] - end < 3 else end
                x[kind] = [choice(start, end, "listen", 0.85, side["length"])]
    return out


def listen(it, others):
    """Its times, and those of the episodes it was compared with. At most one other is
    fetched from an online source: the rest only if they're files or were heard before."""
    if not shutil.which("fpcalc") or not shutil.which("ffmpeg"):
        return {}
    mine = prints(it)
    times, fetched = {}, False
    if not mine:
        return {}
    for o in sorted(others, key=lambda o: not (o.get("path") or os.path.exists(print_file(o)))):
        cheap = o.get("path") or os.path.exists(print_file(o))
        if not cheap and fetched:
            continue
        fetched = fetched or not cheap
        theirs = prints(o)
        if not theirs:
            continue
        got, back = compare(mine, theirs)
        times[o["id"]] = back
        have = times.setdefault(it["id"], {"intro": [], "outro": []})
        for k in have:
            have[k] = have[k] or got[k]
        if have["intro"] and have["outro"]:
            break
    return {x["id"]: together(x, times[x["id"]]) for x in [it, *others] if x["id"] in times}


# ===================================================================== self-check

def check():
    a = choice(60, 150, "theintrodb", 0.75)
    b = choice(61, 149, "aniskip", 0.65, 1420)
    wrong = choice(1324, 1400, "aniskip", 0.65, 1420)
    lone = choice(200, 290, "introdb", 0.85)
    r = rank("intro", [a, b, wrong, lone], 1420)
    assert [x["by"] for x in r] == [["introdb"], ["theintrodb", "aniskip"]] and r[1]["score"] == 0.85, r
    # Credits 90 s before the end of two different cuts are the same credits.
    r = rank("outro", [choice(1300, 1390, "a", 0.7, 1390), choice(1330, 1420, "b", 0.6)], 1420)
    assert len(r) == 1 and r[0]["by"] == ["a", "b"], r
    # Heard as well: surer, and asking again doesn't count it twice.
    r = together({"known": {"intro": rank("intro", [a, b], 1420)}, "duration": 1420}, {"intro": [choice(60, 151, "listen", 0.85)], "outro": []})
    assert len(r["intro"]) == 1 and set(r["intro"][0]["by"]) == {"listen", "theintrodb", "aniskip"} and r["intro"][0]["score"] == 0.99, r
    g = random.Random(1)
    noise = lambda n: [g.getrandbits(32) for _ in range(n)]
    song = noise(400)
    # (another encoding of it: two bits of every number are different)
    again = [x ^ 1 << g.randrange(32) ^ 1 << g.randrange(32) for x in song]
    hit = common(noise(300) + song + noise(200), noise(90) + again + noise(500), 0.125, 15)
    assert hit and abs(hit[0] - 50) < 2 and abs(hit[1] - 37.5) < 1 and abs(hit[2] - 11.25) < 1, hit
    assert common(noise(900), noise(900), 0.125, 15) is None
    print("ok")


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "check":
        return check()
    if cmd not in ("find", "listen"):
        print(__doc__)
        return
    req = json.loads(sys.stdin.readline() or "{}")
    if cmd == "listen":
        times = listen(req["item"], req.get("others") or [])
    else:
        with cf.ThreadPoolExecutor(3) as ex:
            items = req.get("items") or []
            times = dict(zip([i["id"] for i in items], ex.map(lambda i: find(i, (req.get("key") or "").strip()), items)))
    print(json.dumps({"times": times, "missing": "" if shutil.which("fpcalc") else "chromaprint"}))


if __name__ == "__main__":
    main()
