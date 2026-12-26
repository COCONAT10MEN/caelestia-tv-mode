#!/usr/bin/env python3
"""Source plugins for Caelestia TV Mode: online libraries (a site, a server of your own)
shown in Watch, one tab each. The protocol a plugin speaks is in docs/source-plugins.md.

    sources.py list                          {"sources": [...], "problems": [...]}
    sources.py call <id> movies|shows [<page>]       {"ok", "data": {"items", "next"}, "error", "stale"}
    sources.py call <id> movie|show <id>             {"ok", "data": <item>, "error", "stale"}
    sources.py call <id> stream movie|episode <id>   {"ok", "data": {"url", "headers", "subtitles", "qualities"}, "error"}
    sources.py call <id> search <query> [<page>]     {"ok", "data": {"items", "next"}, "error"}
    sources.py call <id> rows                        {"ok", "data": {"rows": [{"title", "items"}]}, "error", "stale"}
    sources.py call <id> --options <json> ...        the same, with the plugin's settings and the
                                                     title's options (TV_OPTIONS for the plugin)

Movies and shows are kept apart all the way (their own commands, their own ids), so a
plugin can have both without a movie and a show, or a movie and an episode, mixing up.
    sources.py download                      jobs on stdin -> progress lines (see cmd_download)
    sources.py probe                         jobs on stdin -> each one's length and sizes (see cmd_probe)
    sources.py lookup                        {"kind", "title", "year", "seasons", "key"} on stdin
                                             -> the details TMDB / AniList / TVmaze have
    sources.py install <folder | git URL>    {"ok", "id", "error"}
    sources.py update <id>                   {"ok", "name", "from", "to", "error"}: again from its git link
    sources.py remove <id>                   {"ok", "error"}

Plugins live in ~/.local/share/caelestia-tv-mode/sources/<id>/ (source.json + whatever
they run). On Caelestia TV OS (TV_OS=1) the ones that come with the system are in
/usr/share/caelestia-tv/plugins/<id>/ ("builtin": updated with it, never removed). Every call has a time limit, and every failure comes back as an error with a
code TV mode can explain (offline, timeout, auth ...). The catalog and item pages are
cached: when a source can't be reached, the last copy comes back marked stale.
"""

import glob
import hashlib
import json
import os
import re
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
import urllib.parse
import urllib.request

PROTOCOL = 1
DATA = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "caelestia-tv-mode")
SOURCES = os.path.join(DATA, "sources")
# Caelestia TV OS: the plugins that come with the system, read-only.
OS = os.environ.get("TV_OS") == "1"
BUILTIN = os.environ.get("TV_BUILTIN_PLUGINS") or "/usr/share/caelestia-tv/plugins"
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "caelestia-tv-mode", "sources")
UA = "caelestia-tv-mode/2.7"
TIMEOUT = {"movies": 40, "shows": 40, "movie": 40, "show": 40, "search": 40, "rows": 40, "stream": 60}
# What each command needs the plugin to have ("stream" depends on what's streamed).
NEEDS = {"movies": "movie", "movie": "movie", "shows": "show", "show": "show"}
IMAGES = (".png", ".svg", ".jpg", ".jpeg", ".webp")
VIDEO = {".mkv", ".mp4", ".m4v", ".avi", ".mov", ".webm", ".ts", ".mpg", ".mpeg", ".ogv"}

MESSAGES = {
    "offline": "You're offline",
    "timeout": "{name} took too long to answer.",
    "auth": "{name} needs you to sign in again.",
    "not_found": "{name} doesn't have this any more.",
    "unavailable": "{name} isn't working right now. Try again later.",
    "broken": "{name} sent back something TV mode can't read.",
    "missing": "This plugin isn't installed any more.",
    "failed": "{name} couldn't do that.",
}


def out(obj):
    sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def h(s):
    return hashlib.sha1(s.encode()).hexdigest()[:16]


# ===================================================================== plugins

def manifest(folder):
    """source.json, checked. Returns (plugin, problem)."""
    try:
        with open(os.path.join(folder, "source.json"), encoding="utf-8") as f:
            m = json.load(f)
    except FileNotFoundError:
        return None, "There's no source.json in it."
    except (OSError, ValueError) as e:
        return None, f"source.json can't be read: {e}"
    if not isinstance(m, dict):
        return None, "source.json should be an object."
    pid = m.get("id")
    if not isinstance(pid, str) or not re.fullmatch(r"[a-z0-9][a-z0-9_-]{0,40}", pid):
        return None, "Its id should be lowercase letters, numbers, - or _."
    cmd = m.get("command")
    if not isinstance(cmd, list) or not cmd or not all(isinstance(c, str) and c for c in cmd):
        return None, "Its command should be a list, like [\"python3\", \"source.py\"]."
    # An add-on adds something to TV mode itself and has no library of its own.
    addon = m.get("type") == "addon"
    kinds = [] if addon else m.get("kinds")
    if not addon and (not isinstance(kinds, list) or not kinds or not all(k in ("movie", "show") for k in kinds)):
        return None, "Its kinds should say what it has: [\"movie\"], [\"show\"] or [\"movie\", \"show\"]."
    if int(m.get("protocol") or 1) > PROTOCOL:
        return None, "It needs a newer TV mode."
    name = m.get("name") if isinstance(m.get("name"), str) and m.get("name").strip() else pid
    # An icon is a picture in the plugin's folder (icon.png, logo.svg ...) or the name of
    # a Material Symbols icon.
    icon = str(m.get("icon") or "live_tv")[:200]
    if icon.lower().endswith(IMAGES):
        path = os.path.realpath(os.path.join(folder, icon))
        icon = path if path.startswith(os.path.realpath(folder) + os.sep) and os.path.isfile(path) else "live_tv"
    return {"id": pid, "name": name.strip()[:40], "icon": icon, "addon": addon,
            "version": str(m.get("version") or "")[:20], "description": str(m.get("description") or "")[:200],
            "kinds": [k for k in ("show", "movie") if k in kinds], "search": m.get("search") is True, "rows": m.get("rows") is True,
            "settings": choices(m.get("settings")), "filters": choices(m.get("filters")), "command": cmd, "dir": folder,
            "origin": origin(folder), "builtin": False}, None


def origin(folder):
    """The git link a plugin was added from ("" if from a folder): Update pulls from it."""
    try:
        with open(os.path.join(folder, ".origin"), encoding="utf-8") as f:
            link = f.read().strip()
        return link if re.match(r"^(https?|ssh|git)://|^git@", link) else ""
    except OSError:
        return ""


def plugins():
    found, problems = {}, []
    # The system's own first: one you added with the same id doesn't take its place.
    for base in ([BUILTIN] if OS else []) + [SOURCES]:
        if not os.path.isdir(base):
            continue
        for d in sorted(os.listdir(base)):
            folder = os.path.join(base, d)
            if d.startswith(".") or not os.path.isdir(folder):
                continue
            p, why = manifest(folder)
            if p:
                if base == BUILTIN:
                    p.update(builtin=True, origin="")
                found.setdefault(p["id"], p)
            else:
                problems.append({"dir": folder, "message": why})
    return sorted(found.values(), key=lambda p: p["name"].lower()), problems


def find(pid):
    return next((p for p in plugins()[0] if p["id"] == pid), None)


def online():
    for host in (("1.1.1.1", 53), ("8.8.8.8", 53), ("9.9.9.9", 53)):
        try:
            socket.create_connection(host, 3).close()
            return True
        except OSError:
            continue
    return False


def error(code, name, detail=""):
    code = code if code in MESSAGES else "failed"
    if code == "offline" and not detail:
        detail = "Check the Wi-Fi or the network cable."
    return {"code": code, "title": MESSAGES[code].format(name=name), "message": str(detail or "")[:300]}


# ===================================================================== what plugins send

def text(v, n=2000):
    return v.strip()[:n] if isinstance(v, str) else ""


def num(v):
    try:
        return max(0, int(float(v)))
    except (TypeError, ValueError):
        return 0


def ident(v):
    s = str(v).strip() if isinstance(v, (str, int)) and not isinstance(v, bool) else ""
    return s[:500]


def art(v):
    s = text(v, 2000)
    return s if s.startswith(("http://", "https://", "/")) else ""


def choices(v):
    """Settings (source.json) or a title's options: [{"id", "label", "sub", "choices":
    [{"id", "label"}], "default"}], each picked from its list of choices."""
    found = []
    for o in v if isinstance(v, list) else []:
        if not isinstance(o, dict) or not re.fullmatch(r"[A-Za-z0-9_-]{1,40}", str(o.get("id") or "")):
            continue
        cs = [{"id": ident(c.get("id"))[:100], "label": text(c.get("label"), 60) or ident(c.get("id"))[:60]}
              for c in o.get("choices") or [] if isinstance(c, dict) and ident(c.get("id"))][:30] \
            if isinstance(o.get("choices"), list) else []
        if len(cs) < 2:
            continue
        d = ident(o.get("default"))
        found.append({"id": o["id"], "label": text(o.get("label"), 60) or o["id"], "sub": text(o.get("sub"), 120),
                      "choices": cs, "default": d if any(c["id"] == d for c in cs) else cs[0]["id"]})
    return found[:8]


def clean_item(it, full, kind):
    """kind comes from the command asked, never from what the plugin says (search sends
    each one's, checked against what the plugin has)."""
    if not isinstance(it, dict) or not ident(it.get("id")) or not text(it.get("title")):
        return None
    out_ = {"id": ident(it["id"]), "kind": kind, "title": text(it["title"], 200), "year": num(it.get("year")),
            "description": text(it.get("description")), "cover": art(it.get("cover")), "backdrop": art(it.get("backdrop")),
            "genres": [text(g, 40) for g in it.get("genres") or [] if text(g, 40)][:3] if isinstance(it.get("genres"), list) else [],
            "runtime": num(it.get("runtime"))}
    if full and kind == "show":
        seasons = []
        for s in it.get("seasons") or [] if isinstance(it.get("seasons"), list) else []:
            if not isinstance(s, dict):
                continue
            eps = []
            for e in s.get("episodes") or [] if isinstance(s.get("episodes"), list) else []:
                if isinstance(e, dict) and ident(e.get("id")):
                    eps.append({"id": ident(e["id"]), "number": num(e.get("number")) or len(eps) + 1,
                                "title": text(e.get("title"), 200), "description": text(e.get("description")),
                                "thumb": art(e.get("thumb")), "runtime": num(e.get("runtime"))})
            if eps:
                seasons.append({"number": num(s.get("number")), "name": text(s.get("name"), 100),
                                "poster": art(s.get("poster")), "backdrop": art(s.get("backdrop")), "episodes": eps})
        out_["seasons"] = seasons
    if full:
        out_["options"] = choices(it.get("options"))
        for k in ("trailer", "intro"):
            link = text(it.get(k), 8000)
            out_[k] = link if link.startswith(("http://", "https://", "/", "file://")) else ""
    return out_


def clean(cmd, data, kinds=("movie", "show")):
    """What the plugin sent, checked (None: not what the protocol says)."""
    if not isinstance(data, dict):
        return None
    if cmd in ("movies", "shows", "search"):
        if not isinstance(data.get("items"), list):
            return None
        nxt = data.get("next")
        found = (clean_item(x, False, cmd[:-1] if cmd != "search" else x.get("kind") if isinstance(x, dict) else "")
                 for x in data["items"])
        return {"items": [i for i in found if i and i["kind"] in kinds],
                "next": ident(nxt) if nxt not in (None, "", False) else ""}
    if cmd == "rows":
        # Rows for its tab ("Trending", "New episodes" ...): each item says its kind.
        if not isinstance(data.get("rows"), list):
            return None
        rows = []
        for r in data["rows"][:12]:
            if not isinstance(r, dict) or not text(r.get("title"), 60) or not isinstance(r.get("items"), list):
                continue
            found = (clean_item(x, False, x.get("kind") if isinstance(x, dict) else "") for x in r["items"][:40])
            items = [i for i in found if i and i["kind"] in kinds]
            if items:
                rows.append({"title": text(r.get("title"), 60), "items": items})
        return {"rows": rows}
    if cmd in ("movie", "show"):
        return clean_item(data, True, cmd)
    if cmd == "stream":
        url = text(data.get("url"), 8000)
        if not url.startswith(("http://", "https://", "/", "file://")):
            return None
        headers = {text(k, 100): text(v, 2000) for k, v in (data.get("headers") or {}).items()
                   if text(k, 100) and re.fullmatch(r"[A-Za-z0-9-]+", text(k, 100)) and "\n" not in str(v)} \
            if isinstance(data.get("headers"), dict) else {}
        subs = [{"url": art(s.get("url")), "lang": text(s.get("lang"), 20)} for s in data.get("subtitles") or []
                if isinstance(s, dict) and art(s.get("url"))] if isinstance(data.get("subtitles"), list) else []
        # Other resolutions the source offers, each its own link: the player lets you pick.
        qualities, seen = [], set()
        for q in data.get("qualities") or [] if isinstance(data.get("qualities"), list) else []:
            if not isinstance(q, dict):
                continue
            label, link = text(q.get("label"), 20), text(q.get("url"), 8000)
            if label and label not in seen and link.startswith(("http://", "https://", "/", "file://")):
                seen.add(label)
                qualities.append({"label": label, "url": link})
        return {"url": url, "headers": headers, "subtitles": subs[:20],
                "qualities": qualities[:12]}
    return None


# ===================================================================== calling a plugin

def run(p, args, timeout, options=None):
    """(data, error): the plugin's answer, or why there isn't one."""
    cache = os.path.join(CACHE, p["id"], "own")
    os.makedirs(cache, exist_ok=True)
    # Its settings and filters, then the title's options: every one has a value (its
    # default at first).
    opts = {o["id"]: o["default"] for o in p["settings"] + p["filters"]}
    opts.update({str(k)[:40]: ident(v) for k, v in (options or {}).items()} if isinstance(options, dict) else {})
    env = dict(os.environ, TV_PROTOCOL=str(PROTOCOL), TV_SOURCE_DIR=p["dir"], TV_SOURCE_CACHE=cache,
               TV_OPTIONS=json.dumps(opts))
    env.pop("STEAM_API_KEY", None)
    try:
        r = subprocess.run(p["command"] + args, cwd=p["dir"], env=env, capture_output=True, text=True,
                           timeout=TIMEOUT.get(args[0], 60), stdin=subprocess.DEVNULL)
    except subprocess.TimeoutExpired:
        return None, error("timeout" if online() else "offline", p["name"])
    except OSError as e:
        return None, error("failed", p["name"], f"It can't be started: {e.strerror or e}")
    body = r.stdout.strip()
    data = None
    for chunk in (body, body.rsplit("\n", 1)[-1]):
        try:
            data = json.loads(chunk)
            break
        except ValueError:
            continue
    if isinstance(data, dict) and isinstance(data.get("error"), (dict, str)):
        e = data["error"] if isinstance(data["error"], dict) else {"message": data["error"]}
        code = e.get("code") if e.get("code") in MESSAGES else "failed"
        if code in ("failed", "unavailable", "timeout") and not online():
            code = "offline"
        return None, error(code, p["name"], text(e.get("message"), 300))
    if r.returncode != 0 or data is None:
        if not online():
            return None, error("offline", p["name"])
        why = (r.stderr.strip().splitlines() or [""])[-1][:300]
        return None, error("failed" if r.returncode != 0 else "broken", p["name"], why)
    checked = clean(args[0], data, p["kinds"])
    if checked is None:
        return None, error("broken", p["name"], f"Its {args[0]} answer doesn't follow the protocol.")
    return checked, None


def usable(p, args):
    """Why TV mode can't ask the plugin this ("" when it can)."""
    if not args or args[0] not in TIMEOUT:
        return "Unknown command."
    if args[0] == "stream" and (len(args) != 3 or args[1] not in ("movie", "episode")):
        return "stream needs movie or episode, then an id."
    if args[0] in ("movie", "show") and len(args) != 2:
        return f"{args[0]} needs an id."
    if args[0] == "rows":
        return "" if p["rows"] and len(args) == 1 else "It has no rows."
    if args[0] == "search":
        return "It can't search." if not p["search"] else "" if len(args) in (2, 3) and args[1].strip() else "search needs what to look for."
    need = "movie" if args[0] == "stream" and args[1] == "movie" else "show" if args[0] == "stream" else NEEDS[args[0]]
    if need not in p["kinds"]:
        return f"It has no {need}s."
    return ""


def cmd_call(pid, args):
    options = {}
    if args[:1] == ["--options"] and len(args) > 2:
        try:
            options = json.loads(args[1])
        except ValueError:
            pass
        args = args[2:]
    p = find(pid)
    if not p:
        out({"ok": False, "error": error("missing", pid)})
        return
    why = usable(p, args)
    if why:
        out({"ok": False, "error": error("failed", p["name"], why)})
        return
    path = os.path.join(CACHE, pid, h("\0".join(args) + "\0" + json.dumps(options, sort_keys=True)) + ".json")
    data, err = run(p, args, TIMEOUT[args[0]], options)
    if data is not None:
        if args[0] not in ("stream", "search"):
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path + ".part", "w", encoding="utf-8") as f:
                json.dump({"at": int(time.time()), "data": data}, f)
            os.replace(path + ".part", path)
        out({"ok": True, "data": data})
        return
    # The last copy that worked, marked stale, so the library still shows offline.
    try:
        with open(path, encoding="utf-8") as f:
            saved = json.load(f)
        out({"ok": False, "error": err, "data": saved["data"], "stale": saved["at"]})
    except (OSError, ValueError, KeyError):
        out({"ok": False, "error": err})


# ===================================================================== downloads

def fetch(url, dest, headers, report, resume=False):
    """resume: what's in dest already is the start of it (if the server can go on from there)."""
    got = os.path.getsize(dest) if resume and os.path.exists(dest) else 0
    req = urllib.request.Request(url, headers=dict({"User-Agent": UA}, **headers, **({"Range": f"bytes={got}-"} if got else {})))
    try:
        r = urllib.request.urlopen(req, timeout=30)
    except urllib.error.HTTPError as e:
        # All of it was there already.
        if e.code == 416 and got and (e.headers.get("Content-Range") or "").endswith(f"/{got}"):
            return
        raise
    if r.status != 206:
        got = 0
    with r, open(dest, "ab" if got else "wb") as f:
        total = int(r.headers.get("Content-Length") or 0)
        total += got if total else 0
        while True:
            block = r.read(1 << 20)
            if not block:
                break
            f.write(block)
            got += len(block)
            report(got / total if total else -1, got, total)
        if got < total:
            raise OSError("The connection stopped before the end.")


_LAX = None


def lax_hls():
    """ffmpeg options so HLS segments named like pictures (.jpg ...) are still read: some
    sources disguise them. [] when this ffmpeg doesn't know the options."""
    global _LAX
    if _LAX is None:
        try:
            r = subprocess.run(["ffmpeg", "-hide_banner", "-h", "demuxer=hls"], capture_output=True, text=True, timeout=10)
            _LAX = ["-allowed_segment_extensions", "ALL", "-extension_picky", "0"] if "extension_picky" in r.stdout else []
        except (OSError, subprocess.SubprocessError):
            _LAX = []
    return _LAX


def laxes():
    """The HLS options first, then none: ffmpeg refuses options a plain video file can't take
    ("Option not found"), and a link without an extension may be either."""
    return [lax_hls(), []] if lax_hls() else [[]]


def refused(err):
    return "Option not found" in (err or "")


def remux(url, dest, headers, report):
    """HLS / DASH and the like: ffmpeg copies the streams into one file."""
    hdr = ["-headers", "".join(f"{k}: {v}\r\n" for k, v in headers.items())] if headers else []
    total = 0.0
    if shutil.which("ffprobe"):
        for lax in laxes():
            try:
                r = subprocess.run(["ffprobe", "-v", "error"] + hdr + lax + ["-show_entries", "format=duration", "-of", "csv=p=0", url],
                                   capture_output=True, text=True, timeout=40)
                if refused(r.stderr):
                    continue
                total = float(r.stdout.strip().splitlines()[0] if r.stdout.strip() else 0)
            except (OSError, subprocess.SubprocessError, ValueError):
                pass
            break
    for lax in laxes():
        proc = subprocess.Popen(["ffmpeg", "-nostdin", "-y", "-loglevel", "error", "-progress", "pipe:1"] + hdr + lax +
                                ["-i", url, "-map", "0:v?", "-map", "0:a?", "-c", "copy", "-f", "mp4", dest],
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        size = 0
        for line in proc.stdout:
            try:
                if line.startswith("total_size="):
                    size = int(line.split("=")[1])
                elif line.startswith("out_time_us=") and total:
                    # The whole size isn't known ahead: guessed from how far in it is.
                    f = min(1.0, int(line.split("=")[1]) / 1e6 / total)
                    report(f, size, int(size / f) if f > 0.02 else 0)
            except ValueError:
                pass
        proc.wait()
        if proc.returncode == 0:
            return
        err = proc.stderr.read().strip()
        if not refused(err):
            break
    raise OSError((err.splitlines() or ["ffmpeg failed"])[-1])


def probe(url, headers):
    """A video's length (seconds) and size (bytes; 0 when it can't tell), without getting it."""
    if url.startswith("file://"):
        url = urllib.parse.unquote(url[7:])
    hdr = ["-headers", "".join(f"{k}: {v}\r\n" for k, v in headers.items())] if headers and not url.startswith("/") else []
    try:
        for lax in laxes():
            r = subprocess.run(["ffprobe", "-v", "error"] + hdr + lax + ["-show_entries", "format=duration,size,bit_rate,format_name:program_tags=variant_bitrate", "-of", "json", url],
                               capture_output=True, text=True, timeout=40)
            if not refused(r.stderr):
                break
        j = json.loads(r.stdout or "{}")
        f = j.get("format") or {}
        length = float(f.get("duration") or 0)
        size = int(f.get("size") or 0)
        # A stream (HLS): "size" is the playlist's own; from the bit rate instead (the
        # highest variant's, as downloads take it).
        if "hls" in str(f.get("format_name") or ""):
            rates = [int(p.get("tags", {}).get("variant_bitrate") or 0) for p in j.get("programs") or []]
            rate = int(f.get("bit_rate") or 0) if str(f.get("bit_rate") or "").isdigit() else max(rates or [0])
            size = int(rate / 8 * length) if rate and length else 0
        elif not size and length and str(f.get("bit_rate") or "").isdigit():
            size = int(int(f["bit_rate"]) / 8 * length)
        return length, size
    except (OSError, subprocess.SubprocessError, ValueError):
        return 0.0, 0


def cmd_probe():
    """stdin: {"jobs": [{"key", "plugin", "kind": "movie" | "episode", "remote", "options"}]}.
    Out, per job as it's known: {"key", "runtime": seconds (0 unknown), "sizes": {resolution
    label ("" the source's own pick): bytes}}; then {"e": "end"}."""
    from concurrent.futures import ThreadPoolExecutor
    req = json.loads(sys.stdin.readline() or "{}")
    if not shutil.which("ffprobe"):
        out({"e": "end"})
        return

    def one(job):
        p = find(job.get("plugin") or "")
        args = ["stream", job.get("kind") if job.get("kind") in ("movie", "episode") else "", str(job.get("remote") or "")]
        if not p or usable(p, args):
            return
        s, err = run(p, args, TIMEOUT["stream"], job.get("options"))
        if err or not s:
            return
        links = {"": s["url"]}
        for q in s.get("qualities") or []:
            links[q["label"]] = q["url"]
        seen, sizes, runtime = {}, {}, 0.0
        for label, url in links.items():
            if url not in seen:
                seen[url] = probe(url, s["headers"])
            length, size = seen[url]
            runtime = runtime or length
            if size:
                sizes[label] = size
        out({"key": job.get("key"), "runtime": round(runtime), "sizes": sizes})

    # A few at once: kind to the source, and done in a minute or two for a long show.
    with ThreadPoolExecutor(3) as ex:
        list(ex.map(one, req.get("jobs") or []))
    out({"e": "end"})


def cmd_download():
    """stdin: {"jobs": [{"key", "plugin", "kind": "movie" | "episode", "remote", "file", "options", "quality"}]}
    (file: where to put it, without
    an extension; resume: go on with what a paused one left). Out, per job: {"e": "progress",
    "key", "progress": 0..1 | -1, "done": bytes so far, "total": bytes (0 when unknown),
    "part": the unfinished file, "pause": it can be paused (SIGUSR1: stop, keeping it)},
    {"e": "done", "key", "path", "size", "subs": [{"path", "lang"}]} or {"e": "error", "key",
    "error"}; then {"e": "end"}."""
    req = json.loads(sys.stdin.readline() or "{}")
    part = [None]

    def stop(*_):
        if part[0] and os.path.exists(part[0]):
            os.remove(part[0])
            try:
                os.rmdir(os.path.dirname(part[0]))  # (only when nothing else is in it)
            except OSError:
                pass
        os._exit(0)
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGUSR1, lambda *_: os._exit(0))

    for job in req.get("jobs") or []:
        key = job.get("key")
        p = find(job.get("plugin") or "")
        if not p:
            out({"e": "error", "key": key, "error": error("missing", job.get("plugin") or "")})
            continue
        args = ["stream", job.get("kind") if job.get("kind") in ("movie", "episode") else "", str(job.get("remote") or "")]
        why = usable(p, args)
        s, err = (None, error("failed", p["name"], why)) if why else run(p, args, TIMEOUT["stream"], job.get("options"))
        if err:
            out({"e": "error", "key": key, "error": err})
            continue
        # The resolution picked for it, if the source still offers it.
        url = next((q["url"] for q in s.get("qualities") or [] if q["label"] == job.get("quality")), s["url"])
        if url.startswith("file://"):
            url = urllib.parse.unquote(url[7:])
        ext = os.path.splitext(urllib.parse.urlparse(url).path)[1].lower()
        # Not a plain video file (HLS, DASH, a page): ffmpeg puts it together.
        streamed = ext not in VIDEO
        dest = job["file"] + (".mp4" if streamed else ext or ".mp4")
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        part[0] = dest + ".part"
        last = [0.0, 0]

        def report(f, done=0, total=0):
            # Every 1%, or every 4 MB when the size isn't known (for the speed).
            if f - last[0] >= 0.01 or f >= 1 or (f < 0 and done - last[1] >= 4 << 20):
                last[0], last[1] = max(f, last[0]), done
                # shortcut: a stream ffmpeg puts together can't go on later, so it can't be paused.
                out({"e": "progress", "key": key, "progress": round(f, 3), "done": done, "total": total, "part": part[0], "pause": not streamed})
        try:
            if streamed:
                if not shutil.which("ffmpeg"):
                    raise OSError("Install ffmpeg to download streams like this one.")
                remux(url, part[0], s["headers"], report)
            elif url.startswith("/"):
                shutil.copyfile(url, part[0])
                n = os.path.getsize(part[0])
                report(1.0, n, n)
            else:
                fetch(url, part[0], s["headers"], report, bool(job.get("resume")))
            os.replace(part[0], dest)
            part[0] = None
        except (OSError, ValueError) as e:
            if part[0] and os.path.exists(part[0]):
                os.remove(part[0])
            part[0] = None
            out({"e": "error", "key": key, "error": error("offline" if not online() else "failed", p["name"], str(e))})
            continue
        subs = []
        for i, sub in enumerate(s["subtitles"]):
            sext = os.path.splitext(urllib.parse.urlparse(sub["url"]).path)[1].lower()
            spath = f"{job['file']}.{re.sub(r'[^A-Za-z0-9-]', '', sub['lang']) or i}{sext if sext in ('.srt', '.vtt', '.ass') else '.srt'}"
            try:
                fetch(sub["url"], spath, s["headers"], lambda *_: None)
                subs.append({"path": spath, "lang": sub["lang"]})
            except (OSError, ValueError):
                pass
        out({"e": "done", "key": key, "path": dest, "subs": subs, "size": os.path.getsize(dest)})
    out({"e": "end"})


# ===================================================================== our own details

def cmd_lookup():
    """A show or movie added from a source, matched on TMDB (with a key) or AniList and
    TVmaze, as a scan would match a folder: the details, art and episode names they have."""
    req = json.loads(sys.stdin.readline() or "{}")
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import scan  # noqa: E402  (our own helper, beside this one)
    key = (req.get("key") or "").strip()
    kind = "show" if req.get("kind") == "show" else "movie"
    title, year = text(req.get("title"), 200), num(req.get("year"))
    # A source's list keeps its own numbers, even when it's another show's later season.
    c = {"kind": kind, "keepNumbers": True, "title": title, "year": year, "guess": {"title": title, "year": year},
         "fileConfidence": "likely", "notes": [], "runtime": num(req.get("runtime")),
         "seasons": [{"number": num(s.get("number")), "episodes": [{"number": num(e.get("number")), "title": text(e.get("title"), 200)}
                                                                   for e in s.get("episodes") or []]}
                     for s in req.get("seasons") or [] if s.get("episodes")]}
    if not online():
        out({"ok": False, "error": error("offline", "TMDB")})
        return
    if kind == "movie" and not key and not req.get("pick"):
        out({"ok": False, "error": {"code": "auth", "title": "Movies are looked up on TMDB.",
                                    "message": "Add a TMDB key in Settings → Watch, then try again."}})
        return
    if req.get("pick"):
        c = scan.repick(c, req["pick"], key)
    elif kind == "movie":
        scan.match_movie(c, key)
    else:
        scan.match_show(c, key) if key else scan.match_show_free(c, "")
    found = c.get("tmdb") or (c.get("src") or {}).get("details") in ("anilist", "tvmaze", "jikan")
    # The closest match beats nothing (it can be changed in Edit → Change match).
    if not found:
        out({"ok": False, "error": {"code": "not_found", "title": "No match for “%s” online." % title,
                                    "message": "It keeps the details from where it came from."}})
        return
    stem = f"{'tv' if kind == 'show' else 'movie'}-{c['tmdb']}" if c.get("tmdb") else "src-" + h(kind + title)
    if c.get("placed"):
        stem += f"-as{c['placed']}"
    cover = scan.img(c.get("posterPath"), "w500", f"{stem}-cover.jpg") if c.get("posterPath") else c.get("cover", "")
    backdrop = scan.img(c.get("backdropPath"), "w1280", f"{stem}-backdrop.jpg") if c.get("backdropPath") else c.get("backdrop", "")
    res = {"title": c["title"], "year": c.get("year") or year, "description": c.get("description") or "",
           "genres": c.get("genres") or [], "cover": cover or "", "backdrop": backdrop or "", "tmdb": c.get("tmdb") or 0,
           "ids": c.get("ids"), "src": {k: v for k, v in (c.get("src") or {}).items() if v},
           "seasons": {}}
    for s in c.get("seasons", []):
        res["seasons"][str(s["number"])] = {
            "name": s.get("name") or "", "src": s.get("src") or {},
            "tmdbSeason": s.get("tmdbSeason") or 0, "tmdbOffset": s.get("tmdbOffset") or 0,
            "poster": scan.download(s.get("posterUrl"), f"{stem}-s{s['number']}-poster.jpg") if s.get("posterUrl") else "",
            "episodes": {str(e["number"]): {"title": e["title"] if (e.get("src") or {}).get("title") not in (None, "files") else "",
                                            "description": e.get("description") or "",
                                            "src": {k: v for k, v in (e.get("src") or {}).items() if v and v != "files" and k != "thumb"}}
                         for e in s["episodes"]}}
    out({"ok": True, "data": res})


# ===================================================================== installing

def cmd_install(src):
    out(install(src))


def archive(link):
    """Where the newest copy behind a git link can be downloaded as a .tar.gz ("" when
    the site isn't one we know)."""
    m = re.fullmatch(r"(?:https?://|ssh://git@|git@)(github\.com|gitlab\.com|codeberg\.org)[/:]([\w.-]+)/([\w.-]+?)(?:\.git)?/?", link)
    if not m:
        return ""
    host, owner, repo = m.groups()
    return {"github.com": f"https://codeload.github.com/{owner}/{repo}/tar.gz/HEAD",
            "gitlab.com": f"https://gitlab.com/{owner}/{repo}/-/archive/HEAD/{repo}.tar.gz",
            "codeberg.org": f"https://codeberg.org/api/v1/repos/{owner}/{repo}/archive/HEAD.tar.gz"}[host]


def download(link, tmp):
    """Without git (Caelestia TV OS): the link's newest copy, unpacked. (folder, problem)"""
    import tarfile
    url = os.environ.get("TV_PLUGIN_ARCHIVE") or archive(link)
    if not url:
        return "", error("failed", "The plugin", "Only plugins on GitHub, GitLab or Codeberg can be added from a link here.")
    path = os.path.join(tmp, "src.tar.gz")
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": UA}), timeout=60) as r, open(path, "wb") as f:
            got = 0
            while block := r.read(1 << 20):
                got += len(block)
                if got > 100 << 20:
                    return "", error("failed", "The plugin", "It's too big to be a plugin.")
                f.write(block)
        dest = os.path.join(tmp, "src")
        with tarfile.open(path) as t:
            t.extractall(dest, filter="data")
        tops = os.listdir(dest)
        return (os.path.join(dest, tops[0]) if len(tops) == 1 else dest), None
    except urllib.error.HTTPError as e:
        return "", error("failed", "The plugin", "There's nothing at that link." if e.code == 404 else f"The site answered with an error ({e.code}).")
    except (OSError, tarfile.TarError):
        return "", error("offline" if not online() else "failed", "The plugin", "" if not online() else "It couldn't be downloaded.")


def install(src):
    os.makedirs(SOURCES, exist_ok=True)
    tmp = None
    link = src if re.match(r"^(https?|ssh|git)://|^git@", src) else ""
    try:
        if link:
            tmp = tempfile.mkdtemp(prefix=".incoming-", dir=SOURCES)
            if OS and not shutil.which("git"):
                src, problem = download(link, tmp)
                if problem:
                    return {"ok": False, "error": problem}
            else:
                r = subprocess.run(["git", "clone", "--depth", "1", "--", src, os.path.join(tmp, "src")],
                                   capture_output=True, text=True, timeout=180, stdin=subprocess.DEVNULL)
                if r.returncode != 0:
                    why = (r.stderr.strip().splitlines() or ["git clone failed"])[-1]
                    return {"ok": False, "error": error("offline" if not online() else "failed", "The plugin", why)}
                src = os.path.join(tmp, "src")
        src = os.path.abspath(os.path.expanduser(src))
        p, why = manifest(src)
        if not p:
            return {"ok": False, "error": {"code": "broken", "title": "That isn't a TV mode source plugin.", "message": why}}
        if OS and any(x["builtin"] and x["id"] == p["id"] for x in plugins()[0]):
            return {"ok": False, "error": {"code": "failed", "title": f"{p['name']} is already built in.",
                                           "message": "It's updated with the system."}}
        dest = os.path.join(SOURCES, p["id"])
        if os.path.realpath(src) != os.path.realpath(dest):
            # Over an older copy: its own files (a login it saved, say) stay.
            shutil.copytree(src, dest, dirs_exist_ok=True, ignore=shutil.ignore_patterns(".git"))
        if link:
            with open(os.path.join(dest, ".origin"), "w", encoding="utf-8") as f:
                f.write(link + "\n")
        return {"ok": True, "id": p["id"], "name": p["name"], "version": p["version"]}
    except (OSError, subprocess.SubprocessError) as e:
        return {"ok": False, "error": {"code": "failed", "title": "The plugin couldn't be added.", "message": str(e)[:300]}}
    finally:
        if tmp:
            shutil.rmtree(tmp, ignore_errors=True)


def cmd_update(pid):
    """The newest copy from the link it came from. {"ok", "name", "from", "to"}."""
    p = find(pid)
    if not p or not p["origin"]:
        out({"ok": False, "error": {"code": "failed", "title": "It wasn't added from a link.", "message": ""}})
        return
    r = install(p["origin"])
    if r["ok"] and r["id"] != pid:
        r = {"ok": False, "error": {"code": "broken", "title": "The link now has a different plugin.", "message": r["id"]}}
    if r["ok"]:
        # TV mode's saved answers go (they may not fit the new version); the plugin's own
        # cache ("own": a login, say) stays.
        for f in glob.glob(os.path.join(CACHE, pid, "*.json")):
            os.remove(f)
        r.update({"from": p["version"], "to": r["version"]})
    out(r)


def cmd_remove(pid):
    p = find(pid)
    if not p:
        out({"ok": True})
        return
    if p["builtin"]:
        out({"ok": False, "error": {"code": "failed", "title": f"{p['name']} is built in and can't be removed.", "message": ""}})
        return
    # To the trash, not gone: it may hold a login or settings of its own.
    r = subprocess.run(["gio", "trash", p["dir"]], capture_output=True, text=True) if shutil.which("gio") else None
    if not r or r.returncode != 0:
        out({"ok": False, "error": {"code": "failed", "title": "The plugin couldn't be removed.",
                                    "message": f"Delete its folder yourself: {p['dir']}"}})
        return
    shutil.rmtree(os.path.join(CACHE, pid), ignore_errors=True)
    out({"ok": True})


def main():
    a = sys.argv[1:]
    cmd = a[0] if a else ""
    if cmd == "list":
        found, problems = plugins()
        shown = [{k: v for k, v in p.items() if k != "command"} for p in found]
        out({"sources": [p for p in shown if not p["addon"]], "addons": [p for p in shown if p["addon"]], "problems": problems})
    elif cmd == "call" and len(a) >= 3:
        cmd_call(a[1], a[2:])
    elif cmd == "download":
        cmd_download()
    elif cmd == "probe":
        cmd_probe()
    elif cmd == "lookup":
        cmd_lookup()
    elif cmd == "install" and len(a) == 2:
        cmd_install(a[1])
    elif cmd == "update" and len(a) == 2:
        cmd_update(a[1])
    elif cmd == "remove" and len(a) == 2:
        cmd_remove(a[1])
    else:
        sys.stderr.write(__doc__)
        sys.exit(2)


if __name__ == "__main__":
    main()
