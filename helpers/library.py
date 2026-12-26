#!/usr/bin/env python3
"""Game library for Caelestia TV Mode.

Prints the library as one JSON object per line on stdout: first right away from
what is on disk, then again whenever missing artwork or details have been fetched.

    {"games": [...], "sources": {"steam": {...}, "atlauncher": {...}}}

Each game:
    id, source ("steam" | "atlauncher"), title, installed, lastPlayed (unix s),
    playtime (minutes), cover (2:3), hero (16:9 backdrop), logo, description,
    launch (argv), secondary {label, launch} or null, meta (one line of details)

Sources
  Steam       libraryfolders.vdf + appmanifest_*.acf (installed), every account's
              localconfig.vdf (played, playtime), appcache/appinfo.vdf (names,
              types), appcache/librarycache (artwork). Missing artwork and the
              short description come from Steam's public store CDN / API and are
              cached in ~/.cache/caelestia-tv-mode.
  ATLauncher  every instances/*/instance.json: loader, Minecraft version, mods.

Usage: library.py [--no-fetch] [--atlauncher-dir DIR] [--no-steam] [--no-atlauncher]
                  [--steam-library DIR]... [--account STEAMID64]...

With the Steam Web API key in STEAM_API_KEY (and --account), every game the accounts
own is listed, not only the ones played or installed here. Non-Steam games added to
Steam (shortcuts.vdf) are listed too.
"""

import json
import os
import re
import shutil
import struct
import sys
import time
import urllib.request

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.join(HOME, ".cache"), "caelestia-tv-mode")
ART = os.path.join(CACHE, "art")
DETAILS = os.path.join(CACHE, "steam-details.json")
UA = "CaelestiaTVMode/1.0"

# Apps that are not games: tools, runtimes, Proton, redistributables.
NOT_GAMES = re.compile(r"^(Proton\b|Steam Linux Runtime|Steamworks Common|Steam Runtime|SteamVR)", re.I)
GAME_TYPES = {"game", "application", "demo", "mod", "beta"}


def emit(obj):
    try:
        sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        os._exit(0)


# --------------------------------------------------------------------- text VDF

def parse_vdf(text):
    """Valve's text KeyValues -> nested dicts (keys lower-cased)."""
    tokens = re.findall(r'"((?:[^"\\]|\\.)*)"|([{}])', text)
    stack = [{}]
    key = None
    for quoted, brace in tokens:
        if brace == "{":
            d = {}
            if key is not None:
                stack[-1][key.lower()] = d
            stack.append(d)
            key = None
        elif brace == "}":
            if len(stack) > 1:
                stack.pop()
            key = None
        else:
            s = quoted.replace('\\"', '"').replace("\\\\", "\\")
            if key is None:
                key = s
            else:
                stack[-1][key.lower()] = s
                key = None
    return stack[0]


def read_vdf(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return parse_vdf(f.read())
    except OSError:
        return {}


# ------------------------------------------------------------------ appinfo.vdf

def appinfo(path, wanted):
    """{appid: {"name", "type"}} for the wanted appids, from the binary appinfo.vdf
    (format 28 or 29). Skips every other app without parsing it."""
    out = {}
    try:
        f = open(path, "rb")
    except OSError:
        return out
    with f:
        data = f.read()
    if len(data) < 16:
        return out
    magic, _universe = struct.unpack_from("<II", data, 0)
    version = magic & 0xFF
    pos = 8
    strings = None
    if version >= 0x29:
        (table_off,) = struct.unpack_from("<q", data, pos)
        pos += 8
        count = struct.unpack_from("<I", data, table_off)[0]
        strings = []
        p = table_off + 4
        for _ in range(count):
            e = data.index(b"\0", p)
            strings.append(data[p:e].decode("utf-8", "replace"))
            p = e + 1
    header = 4 + 4 + 4 + 8 + 20 + 4 + (20 if version >= 0x28 else 0)
    while pos + 8 <= len(data):
        appid, size = struct.unpack_from("<II", data, pos)
        if appid == 0:
            break
        start = pos + 8
        end = start + size
        if appid in wanted:
            try:
                kv = _bin_kv(data, start + header - 4, strings)
                common = kv.get("appinfo", kv).get("common", {})
                out[appid] = {"name": common.get("name", ""), "type": str(common.get("type", "")).lower()}
            except Exception:
                pass
        pos = end
    return out


def _bin_kv(data, pos, strings):
    def key_at(p):
        if strings is not None:
            (i,) = struct.unpack_from("<I", data, p)
            return strings[i], p + 4
        e = data.index(b"\0", p)
        return data[p:e].decode("utf-8", "replace"), e + 1

    def read_map(p):
        d = {}
        while True:
            t = data[p]
            p += 1
            if t == 0x08:
                return d, p
            k, p = key_at(p)
            k = k.lower()
            if t == 0x00:
                d[k], p = read_map(p)
            elif t == 0x01:
                e = data.index(b"\0", p)
                d[k] = data[p:e].decode("utf-8", "replace")
                p = e + 1
            elif t in (0x02, 0x04, 0x06):
                d[k] = struct.unpack_from("<i", data, p)[0]
                p += 4
            elif t == 0x03:
                d[k] = struct.unpack_from("<f", data, p)[0]
                p += 4
            elif t in (0x07, 0x0A):
                d[k] = struct.unpack_from("<Q", data, p)[0]
                p += 8
            else:
                raise ValueError("unknown type %d" % t)

    d, _ = read_map(pos)
    return d


# ------------------------------------------------------------------------ Steam

def steam_root():
    for p in (os.path.join(HOME, ".local/share/Steam"), os.path.join(HOME, ".steam/steam"),
              os.path.join(HOME, ".var/app/com.valvesoftware.Steam/.local/share/Steam")):
        if os.path.isfile(os.path.join(p, "steamapps", "libraryfolders.vdf")) or os.path.isdir(os.path.join(p, "userdata")):
            return os.path.realpath(p)
    return None


def find_art(cache_dir, appid):
    """Steam's own cached artwork for an app. Steam keeps each version of a picture in
    its own <hash>/ folder and leaves the old ones behind, so the newest file wins
    (the first one found could be years old)."""
    found = {}
    names = {"cover": "library_600x900.jpg", "hero": "library_hero.jpg", "logo": "logo.png",
             "header": "library_header.jpg", "capsule": "library_capsule.jpg"}
    base = os.path.join(cache_dir, str(appid))
    best = {}
    if os.path.isdir(base):
        for dirpath, _dirs, files in os.walk(base):
            for kind, name in names.items():
                if name in files:
                    p = os.path.join(dirpath, name)
                    try:
                        t = os.path.getmtime(p)
                    except OSError:
                        continue
                    if kind not in best or t > best[kind]:
                        best[kind] = t
                        found[kind] = p
    # Older flat layout: librarycache/<appid>_library_600x900.jpg
    for kind, name in list(names.items()) + [("header", "header.jpg")]:
        p = os.path.join(cache_dir, f"{appid}_{name}")
        if kind not in found and os.path.isfile(p):
            found[kind] = p
    return found


def capsule_hash(capsule):
    h = os.path.basename(os.path.dirname(capsule or ""))
    return h if re.fullmatch(r"[0-9a-f]{40}", h) else ""


def downloaded_art(appid, kind, capsule):
    """Artwork TV mode downloaded earlier, if it still matches what Steam shows. A cover
    made from Steam's current portrait art is named after its version, so a new one is
    fetched when the game's art changes; the old unversioned download is never used
    over Steam's own newer picture."""
    d = os.path.join(ART, str(appid))
    if kind == "cover":
        h = capsule_hash(capsule)
        if h:
            p = os.path.join(d, f"capsule-{h}_2x.jpg")
            return p if os.path.isfile(p) else ""
        p = os.path.join(d, "library_600x900.jpg")
        return p if os.path.isfile(p) else ""
    p = os.path.join(d, {"hero": "library_hero.jpg", "logo": "logo.png"}[kind])
    return p if os.path.isfile(p) else ""



# Steam's app state flags (appmanifest "StateFlags").
UPDATE_REQUIRED = 2
UPDATE_RUNNING = 256
UPDATE_PAUSED = 512
UPDATE_STARTED = 1024
DOWNLOADING = 1048576
STAGING = 2097152
COMMITTING = 4194304
PREALLOCATING = 524288
VALIDATING = 131072


def update_state(flags, st):
    """None when the game is up to date; else what Steam is doing with its update:
    {"state": "required" | "queued" | "downloading" | "paused", "progress": 0..1}."""
    if not flags & 4 or not flags & (UPDATE_REQUIRED | UPDATE_RUNNING | UPDATE_PAUSED | UPDATE_STARTED):
        return None
    total = int(st.get("bytestodownload", "0") or 0)
    done = int(st.get("bytesdownloaded", "0") or 0)
    progress = round(done / total, 3) if total > 0 else 0
    if flags & UPDATE_PAUSED:
        state = "paused"
    elif flags & (UPDATE_RUNNING | DOWNLOADING | STAGING | COMMITTING | PREALLOCATING | VALIDATING):
        state = "downloading"
    elif flags & UPDATE_STARTED:
        state = "queued"
    else:
        state = "required"
    return {"state": state, "progress": progress}

def shortcut_games(ud, accounts):
    """Non-Steam games added to Steam (shortcuts.vdf), started through Steam so its
    overlay and controller layout come along. Art from Steam's grid folder."""
    out, seen = [], set()
    for acc in accounts:
        cfg = os.path.join(ud, acc, "config")
        try:
            with open(os.path.join(cfg, "shortcuts.vdf"), "rb") as f:
                sc = _bin_kv(f.read(), 0, None).get("shortcuts", {})
        except Exception:
            continue
        grid = os.path.join(cfg, "grid")

        def art(aid, suffix):
            for ext in (".png", ".jpg", ".jpeg", ".webp"):
                p = os.path.join(grid, f"{aid}{suffix}{ext}")
                if os.path.isfile(p):
                    return p
            return ""
        for v in sc.values():
            if not isinstance(v, dict):
                continue
            aid = (v.get("appid", 0) or 0) & 0xFFFFFFFF
            title = (v.get("appname") or "").strip()
            if not aid or not title or aid in seen:
                continue
            seen.add(aid)
            gameid = (aid << 32) | 0x02000000
            out.append({
                "id": f"steam:shortcut:{aid}", "source": "steam", "appid": 0, "nonSteam": True, "title": title,
                "installed": True, "lastPlayed": int(v.get("lastplaytime", 0) or 0), "playtime": 0,
                "cover": art(aid, "p"), "hero": art(aid, "_hero"), "logo": art(aid, "_logo"),
                "header": art(aid, ""), "capsule": "",
                "launch": ["xdg-open", f"steam://rungameid/{gameid}"], "install": None, "update": None,
                "secondary": None, "description": "", "meta": "Non-Steam game in Steam",
            })
    return out


def steam_libraries(root, extra=()):
    libs = []
    lf = read_vdf(os.path.join(root, "steamapps", "libraryfolders.vdf")).get("libraryfolders", {})
    for v in lf.values():
        if isinstance(v, dict) and v.get("path"):
            libs.append(v["path"])
    if root not in libs:
        libs.insert(0, root)
    # Libraries Steam doesn't list (Settings -> More Steam library folders). A folder
    # may be the library itself or its steamapps folder.
    for p in extra:
        p = os.path.expanduser(p.rstrip("/"))
        if os.path.basename(p) == "steamapps":
            p = os.path.dirname(p)
        if p and p not in libs:
            libs.append(p)
    return libs


def downloads(root, was=()):
    """What Steam is installing or updating right now, read from its app manifests:
    {"steam": [{appid, title, kind: install|update, state: downloading|paused|queued,
    done, total}], "finished": [appids from `was` that are now installed and current]}."""
    busy_flags = UPDATE_RUNNING | UPDATE_PAUSED | UPDATE_STARTED | DOWNLOADING | STAGING | COMMITTING | PREALLOCATING | VALIDATING
    out, finished = [], []
    for lib in steam_libraries(root) if root else []:
        sa = os.path.join(lib, "steamapps")
        try:
            names = os.listdir(sa)
        except OSError:
            continue
        for n in names:
            if not (n.startswith("appmanifest_") and n.endswith(".acf")):
                continue
            st = read_vdf(os.path.join(sa, n)).get("appstate", {})
            try:
                appid = int(st.get("appid", "0"))
                flags = int(st.get("stateflags", "0") or 0)
                total = int(st.get("bytestodownload", "0") or 0)
                done = int(st.get("bytesdownloaded", "0") or 0)
            except ValueError:
                continue
            # An update Steam only means to get later (at launch) isn't a download yet.
            if not flags & busy_flags and not (flags & UPDATE_REQUIRED and total > done > 0):
                if appid in was and flags & 4:
                    finished.append(appid)
                continue
            state = "paused" if flags & UPDATE_PAUSED else "downloading" if flags & (busy_flags & ~UPDATE_STARTED) else "queued"
            out.append({"appid": appid, "title": st.get("name", ""), "kind": "update" if flags & 4 else "install",
                        "state": state, "done": done, "total": total})
    return {"steam": out, "finished": finished}


def steam_games(extra=(), owned=()):
    root = steam_root()
    if not root:
        return [], {"available": False}
    libs = steam_libraries(root, extra)

    games = {}
    for lib in libs:
        sa = os.path.join(lib, "steamapps")
        try:
            names = os.listdir(sa)
        except OSError:
            continue
        for n in names:
            if not (n.startswith("appmanifest_") and n.endswith(".acf")):
                continue
            st = read_vdf(os.path.join(sa, n)).get("appstate", {})
            try:
                appid = int(st.get("appid", "0"))
            except ValueError:
                continue
            if not appid:
                continue
            flags = int(st.get("stateflags", "0") or 0)
            games[appid] = {
                "appid": appid, "title": st.get("name", ""), "installed": bool(flags & 4),
                "lastPlayed": int(st.get("lastplayed", "0") or 0), "playtime": 0,
                "size": int(st.get("sizeondisk", "0") or 0),
                "update": update_state(flags, st),
            }

    # Every account on this machine: what was played and for how long.
    ud = os.path.join(root, "userdata")
    try:
        accounts = os.listdir(ud)
    except OSError:
        accounts = []
    for acc in accounts:
        cfg = read_vdf(os.path.join(ud, acc, "config", "localconfig.vdf"))
        apps = (cfg.get("userlocalconfigstore", {}).get("software", {}).get("valve", {})
                .get("steam", {}).get("apps", {}))
        for k, v in apps.items():
            if not isinstance(v, dict):
                continue
            try:
                appid = int(k)
            except ValueError:
                continue
            last = int(v.get("lastplayed", "0") or 0)
            play = int(v.get("playtime", "0") or 0)
            if not last and not play:
                continue
            g = games.setdefault(appid, {"appid": appid, "title": "", "installed": False,
                                         "lastPlayed": 0, "playtime": 0, "size": 0})
            g["lastPlayed"] = max(g["lastPlayed"], last)
            g["playtime"] += play

    # With the Web API key: every game the accounts own, installed or not.
    for o in owned:
        if o["appid"] not in games:
            games[o["appid"]] = {"appid": o["appid"], "title": o["title"], "installed": False,
                                 "lastPlayed": o["lastPlayed"], "playtime": o["playtime"], "size": 0, "owned": True}

    info = appinfo(os.path.join(root, "appcache", "appinfo.vdf"), set(games))
    cache_dir = os.path.join(root, "appcache", "librarycache")
    out = []
    for appid, g in games.items():
        i = info.get(appid, {})
        title = g["title"] or i.get("name", "")
        typ = i.get("type", "game")
        if not title or NOT_GAMES.match(title) or (typ and typ not in GAME_TYPES):
            continue
        art = find_art(cache_dir, appid)
        out.append({
            "id": f"steam:{appid}", "source": "steam", "appid": appid, "title": title,
            "installed": g["installed"], "lastPlayed": g["lastPlayed"], "playtime": g["playtime"],
            "cover": art.get("cover", ""), "hero": art.get("hero", ""), "logo": art.get("logo", ""),
            "header": art.get("header", ""), "capsule": art.get("capsule", ""),
            "launch": ["xdg-open", f"steam://rungameid/{appid}"],
            "install": None if g["installed"] else ["xdg-open", f"steam://install/{appid}"],
            "update": g.get("update"),
            "secondary": {"label": "Achievements", "launch": ["xdg-open", f"steam://url/SteamIDAchievementsPage/{appid}"]},
            "description": "", "owned": bool(g.get("owned")),
        })
    out += shortcut_games(ud, accounts)
    return out, {"available": True, "path": root, "count": len(out)}


# ------------------------------------------------------------------- ATLauncher

def atlauncher_dir(override):
    cands = [override] if override else []
    cands += [os.path.join(HOME, ".local/share/atlauncher"), os.path.join(HOME, "ATLauncher"),
              os.path.join(HOME, ".atlauncher"),
              os.path.join(HOME, ".var/app/com.atlauncher.ATLauncher/data"),
              "/opt/atlauncher"]
    for c in cands:
        if c and os.path.isdir(os.path.join(c, "instances")):
            return c
    return None


def atlauncher_cmd():
    if shutil.which("atlauncher"):
        return ["atlauncher"]
    if shutil.which("flatpak") and os.path.isdir(os.path.join(HOME, ".var/app/com.atlauncher.ATLauncher")):
        return ["flatpak", "run", "com.atlauncher.ATLauncher"]
    return None


def atlauncher_games(override):
    base = atlauncher_dir(override)
    cmd = atlauncher_cmd()
    if not base:
        return [], {"available": False, "installed": cmd is not None}
    out = []
    inst = os.path.join(base, "instances")
    for name in sorted(os.listdir(inst)):
        p = os.path.join(inst, name, "instance.json")
        try:
            with open(p, encoding="utf-8") as f:
                j = json.load(f)
        except (OSError, ValueError):
            continue
        launcher = j.get("launcher", {}) or {}
        title = launcher.get("name") or name
        mc = j.get("id") or launcher.get("minecraftVersion") or ""
        loader = (launcher.get("loaderVersion") or {}).get("type", "") or ("Vanilla" if not launcher.get("loaderVersion") else "")
        mods = len(launcher.get("mods") or [])
        last = 0
        try:
            last = int(launcher.get("lastPlayed", 0) or 0)
            if last > 10**12:
                last //= 1000
        except (TypeError, ValueError):
            pass
        cover = ""
        for c in ("instance.png", "logo.png", "icon.png"):
            cp = os.path.join(inst, name, c)
            if os.path.isfile(cp):
                cover = cp
                break
        bits = ["Minecraft"]
        if loader or mc:
            bits.append(" ".join(x for x in (loader, mc) if x))
        if mods:
            bits.append(f"{mods} mods")
        out.append({
            "id": f"atlauncher:{name}", "source": "atlauncher", "title": title, "installed": True,
            "lastPlayed": last, "playtime": 0, "cover": cover, "hero": "", "logo": "", "header": "",
            "tag": " ".join(x for x in (loader, mc) if x).upper(),
            "meta": " · ".join(bits),
            "launch": (cmd + ["--launch", name]) if cmd else None,
            "secondary": {"label": "Open in ATLauncher", "launch": cmd} if cmd else None,
            "description": launcher.get("description", "") or "",
        })
    return out, {"available": True, "installed": cmd is not None, "path": base, "count": len(out)}


# --------------------------------------------------------------------- fetching

def fetch(url, dest):
    try:
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        with urllib.request.urlopen(req, timeout=15) as r:
            if r.status != 200:
                return False
            data = r.read()
        if len(data) < 512:
            return False
        tmp = dest + ".part"
        with open(tmp, "wb") as f:
            f.write(data)
        os.replace(tmp, dest)
        return True
    except Exception:
        return False


def mark_missed(dest):
    """Remember a miss for a day so we don't ask again on every start."""
    try:
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        open(dest + ".miss", "w").close()
    except OSError:
        pass


def recently_missed(dest):
    try:
        return time.time() - os.path.getmtime(dest + ".miss") < 86400
    except OSError:
        return False


def fill_steam(games):
    """Fetch artwork Steam has not cached locally and the short descriptions."""
    changed = False
    try:
        with open(DETAILS, encoding="utf-8") as f:
            details = json.load(f)
    except (OSError, ValueError):
        details = {}
    cdn = "https://shared.steamstatic.com/store_item_assets/steam/apps/{}/{}"
    for g in games:
        if g["source"] != "steam" or not g.get("appid"):
            continue
        appid = g["appid"]
        for kind, name in (("cover", "library_600x900.jpg"), ("hero", "library_hero.jpg"), ("logo", "logo.png")):
            capsule = g.get("capsule", "")
            # Steam's small portrait capsule stands in until the sharp one is here.
            if g.get(kind) and not (kind == "cover" and capsule and g[kind] == capsule):
                continue
            h = capsule_hash(capsule) if kind == "cover" else ""
            if h:
                # Steam's current portrait art (the unversioned library_600x900.jpg on
                # the CDN can be the game's launch art), sharp version.
                dest = os.path.join(ART, str(appid), f"capsule-{h}_2x.jpg")
                urls = [cdn.format(appid, h + "/library_capsule_2x.jpg")]
            else:
                dest = os.path.join(ART, str(appid), name)
                urls = [cdn.format(appid, name)]
            if os.path.isfile(dest):
                g[kind] = dest
                changed = True
            elif not recently_missed(dest) and any(fetch(u, dest) for u in urls):
                g[kind] = dest
                changed = True
            else:
                if not recently_missed(dest):
                    mark_missed(dest)
                if kind == "cover" and capsule:
                    g[kind] = capsule
                    changed = True
        key = str(appid)
        # Owned but never on this PC: the art is enough (the store's details come with
        # its page; hundreds of them at once would hit Steam's limits).
        if g.get("owned") and key not in details:
            continue
        # ("cv": read with Steam's controller categories; older entries are read again.)
        if key not in details or (details[key] is not None and "cv" not in details[key]):
            try:
                req = urllib.request.Request(
                    f"https://store.steampowered.com/api/appdetails?appids={appid}&filters=basic,genres,categories",
                    headers={"User-Agent": UA})
                with urllib.request.urlopen(req, timeout=15) as r:
                    j = json.load(r).get(key, {})
                d = j.get("data", {}) if j.get("success") else {}
                details[key] = {
                    "description": re.sub(r"<[^>]+>", "", d.get("short_description", "") or "").strip(),
                    "genres": [x.get("description", "") for x in d.get("genres", [])][:3],
                    # "full" / "partial" from the store, or from its categories ("Partial
                    # Controller Support", "DualSense Controller Support" ...), which many
                    # games list without the field.
                    "controller": d.get("controller_support") or (
                        "partial" if any("controller" in (c.get("description") or "").lower() for c in d.get("categories", [])) else ""),
                    "cv": 1,
                }
            except Exception:
                details[key] = None
        d = details.get(key)
        if d:
            if d.get("description") and not g.get("description"):
                g["description"] = d["description"]
                changed = True
            g["genres"] = d.get("genres", [])
            g["controller"] = d.get("controller", "")
    try:
        os.makedirs(CACHE, exist_ok=True)
        with open(DETAILS + ".part", "w", encoding="utf-8") as f:
            json.dump(details, f)
        os.replace(DETAILS + ".part", DETAILS)
    except OSError:
        pass
    return changed


def apply_details(games):
    try:
        with open(DETAILS, encoding="utf-8") as f:
            details = json.load(f)
    except (OSError, ValueError):
        return
    for g in games:
        d = details.get(str(g.get("appid", "")))
        if d:
            g["description"] = g.get("description") or d.get("description", "")
            g["genres"] = d.get("genres", [])
            g["controller"] = d.get("controller", "")
        for kind in ("cover", "hero", "logo"):
            if g["source"] == "steam" and g.get("appid") and not g.get(kind):
                p = downloaded_art(g["appid"], kind, g.get("capsule", ""))
                if p:
                    g[kind] = p
                elif kind == "cover" and g.get("capsule"):
                    g[kind] = g["capsule"]


def main():
    args = sys.argv[1:]
    # library.py present: is Steam or ATLauncher on this device at all?
    if args[:1] == ["present"]:
        emit({"present": bool(shutil.which("steam") or steam_root() or atlauncher_cmd() or atlauncher_dir(""))})
        return
    # library.py downloads [--root STEAM] [--was ID,ID]: see downloads().
    if args[:1] == ["downloads"]:
        root = args[args.index("--root") + 1] if "--root" in args[:-1] else os.environ.get("TV_STEAM_ROOT") or steam_root()
        was = args[args.index("--was") + 1] if "--was" in args[:-1] else ""
        emit(downloads(root, {int(x) for x in was.split(",") if x.isdigit()}))
        return
    fetch_ok = "--no-fetch" not in args
    atl_dir = ""
    if "--atlauncher-dir" in args:
        i = args.index("--atlauncher-dir")
        atl_dir = args[i + 1] if i + 1 < len(args) else ""
    games, sources = [], {}
    extra = [args[i + 1] for i, a in enumerate(args[:-1]) if a == "--steam-library"]
    ids = [args[i + 1] for i, a in enumerate(args[:-1]) if a == "--account"]
    if "--no-steam" not in args:
        owned = []
        if fetch_ok and ids and os.environ.get("STEAM_API_KEY"):
            sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
            import steam  # beside this file; only with the key
            owned = steam.owned(ids)
        g, s = steam_games(extra, owned)
        games += g
        sources["steam"] = s
    if "--no-atlauncher" not in args:
        g, s = atlauncher_games(atl_dir)
        games += g
        sources["atlauncher"] = s
    apply_details(games)
    emit({"games": games, "sources": sources})
    if fetch_ok and fill_steam(games):
        emit({"games": games, "sources": sources})


if __name__ == "__main__":
    main()
