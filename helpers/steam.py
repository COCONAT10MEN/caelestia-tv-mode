#!/usr/bin/env python3
"""Steam extras for Caelestia TV Mode: what a game's page shows beyond the library,
your friends, and your wishlist.

  steam.py game <appid> [--account STEAMID64]...
      One JSON line right away (what's on this PC and in the cache), then another once
      anything stale has been fetched:
      {"appid", "achievements": {"achieved", "total", "full", "list": [{"name", "desc",
         "icon", "achieved", "unlocked", "rarity"}]} | null,
       "shots": [{"full", "thumb", "time"}], "proton": "proton_9" | "",
       "store": {"screenshots": [{"thumb", "full"}], "movies": [{"title", "thumb", "url"}],
                 "release", "metacritic", "developers", "publishers", "genres"} | null,
       "news": [{"title", "date", "url", "text", "image", "label"}],
       "deck": 0..3 (unknown, unsupported, playable, verified), "protondb": "gold" | ""}

  steam.py friends --account STEAMID64
      {"friends": [{"id", "name", "avatar", "state", "game", "gameId"}]}: who's online,
      the ones playing first. Needs the Web API key and a public friends list.

  steam.py wishlist --account STEAMID64
      {"items": [{"appid", "title", "cover", "hero", "price", "was", "discount", "added"}]}

The Steam Web API key, when there is one, comes in the STEAM_API_KEY environment
variable (never on the command line). Everything is cached in
~/.cache/caelestia-tv-mode/steam/. Store, news and Deck details need no key.
"""

import concurrent.futures as cf
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import library  # noqa: E402  (our own helper, beside this one)

STEAMID64 = 76561197960265728
CACHE = os.path.join(library.CACHE, "steam")
UA = library.UA
KEY = os.environ.get("STEAM_API_KEY", "").strip()

HOUR = 3600
DAY = 24 * HOUR


def emit(obj):
    library.emit(obj)


def get_json(url, timeout=12):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def api(path, **params):
    """A Steam Web API call; the key is added when there is one."""
    if KEY:
        params["key"] = KEY
    return get_json(f"https://api.steampowered.com/{path}/?" + urllib.parse.urlencode(params))


def load(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save(path, data):
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path + ".part", "w", encoding="utf-8") as f:
            json.dump(data, f)
        os.replace(path + ".part", path)
    except OSError:
        pass


def accounts(root, wanted):
    """Account folders (SteamID32) in userdata, only the wanted ones when given."""
    try:
        ids = [d for d in os.listdir(os.path.join(root, "userdata")) if d.isdigit() and d != "0"]
    except OSError:
        return []
    if wanted:
        keep = {str(int(w) - STEAMID64) for w in wanted if w.isdigit() and int(w) > STEAMID64}
        ids = [i for i in ids if i in keep] or ids
    return ids


def clean(text):
    """Steam's BBCode / HTML news text as plain paragraphs."""
    text = re.sub(r"\[img\].*?\[/img\]|\[previewyoutube[^\]]*\].*?\[/previewyoutube\]", "", text, flags=re.S | re.I)
    text = re.sub(r"\[(?:/?p|br|/?h\d|/?list|/?olist)\]|<br\s*/?>|</p>|<p[^>]*>", "\n", text, flags=re.I)
    text = re.sub(r"\[\*\]|<li[^>]*>", "\n• ", text, flags=re.I)
    text = re.sub(r"\[/?[^\]]{1,40}\]|<[^>]+>|\{STEAM_[A-Z_]+\}\S*", "", text)
    text = re.sub(r"https?://\S+", "", text)
    text = text.replace("&nbsp;", " ").replace("&amp;", "&").replace("&quot;", '"').replace("&#39;", "'")
    text = re.sub(r"[ \t]+", " ", text)
    text = re.sub(r"\n\s*\n+", "\n\n", text)
    return text.strip()


# ------------------------------------------------------------------ on this PC

def local_achievements(root, accs, appid):
    """Steam's own summary for the game page (no key): the count, the latest unlocked
    and the next ones to get, with icons and how rare they are."""
    best = None
    for acc in accs:
        p = os.path.join(root, "userdata", acc, "config", "librarycache", f"{appid}.json")
        try:
            with open(p, encoding="utf-8") as f:
                d = dict(json.load(f))
        except (OSError, ValueError, TypeError):
            continue
        a = (d.get("achievements") or {}).get("data") or {}
        if not a.get("nTotal"):
            continue
        if best and best["achieved"] >= a.get("nAchieved", 0):
            continue

        def one(x):
            return {"name": (x.get("strName") or "").strip('"'), "desc": x.get("strDescription", ""),
                    # (Some point inside Steam's own window; the same picture is on its server.)
                    "icon": x.get("strImage", "").replace("https://steamloopback.host/clientassets/achievements/",
                                                          "https://shared.steamstatic.com/community_assets/images/apps/"),
                    "achieved": bool(x.get("bAchieved")),
                    "unlocked": int(x.get("rtUnlocked") or 0), "rarity": round(float(x.get("flAchieved") or 0), 1)}
        got = sorted((one(x) for x in a.get("vecHighlight", [])), key=lambda x: -x["unlocked"])
        todo = sorted((one(x) for x in a.get("vecUnachieved", [])), key=lambda x: -x["rarity"])
        best = {"achieved": int(a.get("nAchieved", 0)), "total": int(a["nTotal"]), "full": False,
                "list": got + todo}
    return best


def screenshots(root, accs, appid):
    out = []
    for acc in accs:
        d = os.path.join(root, "userdata", acc, "760", "remote", str(appid), "screenshots")
        try:
            names = [n for n in os.listdir(d) if n.lower().endswith((".jpg", ".png"))]
        except OSError:
            continue
        for n in names:
            p = os.path.join(d, n)
            t = os.path.join(d, "thumbnails", n)
            out.append({"full": p, "thumb": t if os.path.isfile(t) else p, "time": int(os.path.getmtime(p))})
    out.sort(key=lambda s: -s["time"])
    return out[:40]


def proton(root, appid):
    cfg = library.read_vdf(os.path.join(root, "config", "config.vdf"))
    m = (cfg.get("installconfigstore", {}).get("software", {}).get("valve", {}).get("steam", {})
         .get("compattoolmapping", {}))
    v = m.get(str(appid)) if isinstance(m, dict) else None
    return (v or {}).get("name", "") if isinstance(v, dict) else ""


# ------------------------------------------------------------------ online

def fetch_store(appid):
    j = get_json(f"https://store.steampowered.com/api/appdetails?appids={appid}&l=english"
                 "&filters=basic,screenshots,movies,release_date,metacritic,developers,publishers,genres")
    j = j.get(str(appid), {})
    d = j.get("data", {}) if j.get("success") else {}
    if not d:
        return None
    movies = []
    for m in d.get("movies", [])[:8]:
        url = (m.get("mp4") or {}).get("max") or (m.get("mp4") or {}).get("480") or m.get("hls_h264") or m.get("dash_h264") or ""
        if url:
            movies.append({"title": m.get("name", ""), "thumb": m.get("thumbnail", ""), "url": url})
    return {
        "screenshots": [{"thumb": s.get("path_thumbnail", ""), "full": s.get("path_full", "")} for s in d.get("screenshots", [])[:16]],
        "movies": movies,
        "release": (d.get("release_date") or {}).get("date", ""),
        "metacritic": (d.get("metacritic") or {}).get("score", 0),
        "developers": d.get("developers", [])[:2],
        "publishers": d.get("publishers", [])[:2],
        "genres": [g.get("description", "") for g in d.get("genres", [])][:4],
    }


def fetch_news(appid):
    url = f"https://api.steampowered.com/ISteamNews/GetNewsForApp/v2/?appid={appid}&count=10&maxlength=0&format=json"
    # The developer's own posts (patch notes, events), like Steam's news tab; other
    # feeds (press sites, often in another language) only when there are none.
    items = (get_json(url + "&feeds=steam_community_announcements").get("appnews") or {}).get("newsitems") or []
    if not items:
        items = (get_json(url).get("appnews") or {}).get("newsitems") or []
    out = []
    for n in items:
        raw = n.get("contents", "")
        img = re.search(r"\{STEAM_CLAN_IMAGE\}(/[^\s\[\]\"<>]+)", raw)
        img = "https://clan.akamai.steamstatic.com/images" + img.group(1) if img else ""
        if not img:
            m = re.search(r"(https://[^\s\[\]\"<>]+\.(?:jpg|jpeg|png|webp))", raw, re.I)
            img = m.group(1) if m else ""
        text = clean(raw)
        if not text and not n.get("title"):
            continue
        out.append({"title": n.get("title", ""), "date": int(n.get("date", 0)), "url": n.get("url", ""),
                    "text": text[:6000], "image": img, "label": n.get("feedlabel", "")})
        if len(out) >= 8:
            break
    return out


def fetch_deck(appid):
    j = get_json(f"https://store.steampowered.com/saleaction/ajaxgetdeckappcompatibilityreport?nAppID={appid}&l=english")
    return int((j.get("results") or {}).get("resolved_category", 0) or 0)


def fetch_protondb(appid):
    return (get_json(f"https://www.protondb.com/api/v1/reports/summaries/{appid}.json", timeout=6).get("tier") or "")


def fetch_achievements(appid, steamid):
    """Every achievement, with the key: yours from GetPlayerAchievements (needs a public
    profile), names and icons from the schema, rarity from the global percentages."""
    schema = api("ISteamUserStats/GetSchemaForGame/v2", appid=appid, l="english")
    defs = ((schema.get("game") or {}).get("availableGameStats") or {}).get("achievements") or []
    if not defs:
        return None
    mine = api("ISteamUserStats/GetPlayerAchievements/v1", appid=appid, steamid=steamid)
    got = {a["apiname"]: a for a in (mine.get("playerstats") or {}).get("achievements") or []}
    try:
        pct = get_json(f"https://api.steampowered.com/ISteamUserStats/GetGlobalAchievementPercentagesForApp/v2/?gameid={appid}")
        rare = {a["name"]: float(a.get("percent", 0)) for a in (pct.get("achievementpercentages") or {}).get("achievements", [])}
    except Exception:
        rare = {}
    out = []
    for a in defs:
        g = got.get(a["name"], {})
        done = bool(g.get("achieved"))
        out.append({"name": a.get("displayName", a["name"]), "desc": a.get("description", ""),
                    "icon": a.get("icon" if done else "icongray", "") or a.get("icon", ""),
                    "achieved": done, "unlocked": int(g.get("unlocktime", 0) or 0),
                    "rarity": round(rare.get(a["name"], 0), 1)})
    done = sorted((a for a in out if a["achieved"]), key=lambda a: -a["unlocked"])
    todo = sorted((a for a in out if not a["achieved"]), key=lambda a: -a["rarity"])
    return {"achieved": len(done), "total": len(out), "full": True, "list": done + todo}


def cmd_game(appid, wanted):
    root = library.steam_root()
    accs = accounts(root, wanted) if root else []
    path = os.path.join(CACHE, f"{appid}.json")
    cache = load(path)

    def cached(part):
        return (cache.get(part) or {}).get("data")

    local_ach = local_achievements(root, accs, appid) if root else None

    def result():
        ach = cached("ach") if KEY and cached("ach") else local_ach
        return {"appid": appid, "achievements": ach, "shots": screenshots(root, accs, appid) if root else [],
                "proton": proton(root, appid) if root else "", "store": cached("store"),
                "news": cached("news2") or [], "deck": cached("deck") or 0, "protondb": cached("protondb") or ""}

    emit(result())

    steamid = ""
    if wanted:
        steamid = wanted[0]
    elif accs:
        steamid = str(int(accs[0]) + STEAMID64)
    parts = [("store", 7 * DAY, lambda: fetch_store(appid)), ("news2", 6 * HOUR, lambda: fetch_news(appid)),
             ("deck", 7 * DAY, lambda: fetch_deck(appid)), ("protondb", 3 * DAY, lambda: fetch_protondb(appid))]
    if KEY and steamid:
        parts.append(("ach", HOUR, lambda: fetch_achievements(appid, steamid)))
    now = time.time()
    due = [(n, ttl, fn) for n, ttl, fn in parts if now - (cache.get(n) or {}).get("t", 0) >= ttl]

    def fetch(name, ttl, fn):
        try:
            cache[name] = {"t": now, "data": fn()}
        except Exception:
            # Tried: not again for an hour (keeping what was there).
            cache[name] = {"t": now - ttl + HOUR, "data": (cache.get(name) or {}).get("data")}

    # All at once, and shown as soon as most are here: a site that doesn't answer (it
    # takes 12 s to give up) must not hold back the rest.
    with cf.ThreadPoolExecutor(5) as ex:
        left = [ex.submit(fetch, *p) for p in due]
        for wait in (3, None):
            if left:
                done, left = cf.wait(left, timeout=wait)
                if done:
                    save(path, dict(cache))
                    emit(result())


# ------------------------------------------------------------------ with the key

def cmd_friends(wanted):
    if not KEY or not wanted:
        emit({"friends": [], "error": "key" if not KEY else "account"})
        return
    try:
        fl = api("ISteamUser/GetFriendList/v1", steamid=wanted[0], relationship="friend")
        ids = [f["steamid"] for f in (fl.get("friendslist") or {}).get("friends", [])]
    except Exception:
        emit({"friends": [], "error": "private"})
        return
    out = []
    for i in range(0, len(ids), 100):
        try:
            s = api("ISteamUser/GetPlayerSummaries/v2", steamids=",".join(ids[i:i + 100]))
        except Exception:
            continue
        for p in (s.get("response") or {}).get("players", []):
            state = int(p.get("personastate", 0) or 0)
            game = p.get("gameextrainfo", "")
            if state == 0 and not game:
                continue
            out.append({"id": p.get("steamid", ""), "name": p.get("personaname", ""), "avatar": p.get("avatarfull", ""),
                        "state": state, "game": game, "gameId": int(p.get("gameid", 0) or 0)})
    out.sort(key=lambda f: (not f["game"], f["state"] != 1, f["name"].lower()))
    emit({"friends": out})


def owned(steamids):
    """Every game the accounts own (with the key): [{appid, title, playtime, lastPlayed}].
    Cached for six hours."""
    if not KEY or not steamids:
        return []
    path = os.path.join(CACHE, "owned.json")
    cache = load(path)
    key = ",".join(sorted(steamids))
    if cache.get("ids") == key and time.time() - cache.get("t", 0) < 6 * HOUR:
        return cache.get("games", [])
    games = {}
    for sid in steamids:
        try:
            j = api("IPlayerService/GetOwnedGames/v1", steamid=sid, include_appinfo=1, include_played_free_games=1)
        except Exception:
            return cache.get("games", [])
        for g in (j.get("response") or {}).get("games", []):
            a = int(g.get("appid", 0))
            o = games.setdefault(a, {"appid": a, "title": g.get("name", ""), "playtime": 0, "lastPlayed": 0})
            o["playtime"] += int(g.get("playtime_forever", 0) or 0)
            o["lastPlayed"] = max(o["lastPlayed"], int(g.get("rtime_last_played", 0) or 0))
    out = list(games.values())
    save(path, {"t": time.time(), "ids": key, "games": out})
    return out


def cmd_wishlist(wanted):
    if not wanted:
        emit({"items": [], "error": "account"})
        return
    path = os.path.join(CACHE, "wishlist.json")
    cache = load(path)
    if cache.get("id") == wanted[0] and time.time() - cache.get("t", 0) < 3 * HOUR:
        emit({"items": cache.get("items", [])})
        return
    if cache.get("id") == wanted[0]:
        emit({"items": cache.get("items", [])})
    try:
        w = api("IWishlistService/GetWishlist/v1", steamid=wanted[0])
        rows = sorted((w.get("response") or {}).get("items", []), key=lambda i: i.get("priority", 0) or 1e9)[:60]
    except Exception:
        emit({"items": cache.get("items", []), "error": "private"})
        return
    ids = [int(r["appid"]) for r in rows]
    info = {}
    for i in range(0, len(ids), 30):
        q = {"ids": [{"appid": a} for a in ids[i:i + 30]], "context": {"language": "english", "country_code": "US"},
             "data_request": {"include_assets": True}}
        try:
            j = get_json("https://api.steampowered.com/IStoreBrowseService/GetItems/v1/?input_json=" + urllib.parse.quote(json.dumps(q)))
            for it in (j.get("response") or {}).get("store_items", []):
                info[int(it.get("appid", 0))] = it
        except Exception:
            pass
    # Prices where you are (Steam goes by where the request comes from).
    prices = {}
    for i in range(0, len(ids), 40):
        try:
            j = get_json("https://store.steampowered.com/api/appdetails?filters=price_overview&appids=" + ",".join(map(str, ids[i:i + 40])))
            for k, v in j.items():
                p = (v.get("data") or {}).get("price_overview") if v.get("success") and isinstance(v.get("data"), dict) else None
                if p:
                    prices[int(k)] = p
        except Exception:
            pass
    cdn = "https://shared.steamstatic.com/store_item_assets/"
    items = []
    for r in rows:
        a = int(r["appid"])
        it = info.get(a, {})
        assets = it.get("assets") or {}
        fmt = assets.get("asset_url_format", f"steam/apps/{a}/${{FILENAME}}")

        def asset(name):
            return cdn + fmt.replace("${FILENAME}", assets[name]) if assets.get(name) else ""
        p = prices.get(a, {})
        items.append({"appid": a, "title": it.get("name", ""),
                      "cover": asset("library_capsule_2x") or asset("library_capsule") or f"{cdn}steam/apps/{a}/library_600x900.jpg",
                      "hero": asset("library_hero") or asset("main_capsule"),
                      "price": (p.get("final_formatted") or "").replace(" USD", "") if p else ("Free" if it.get("is_free") else ""),
                      "was": (p.get("initial_formatted") or "") if p.get("discount_percent") else "",
                      "discount": int(p.get("discount_percent", 0) or 0), "added": int(r.get("date_added", 0) or 0)})
    items = [i for i in items if i["title"]]
    save(path, {"t": time.time(), "id": wanted[0], "items": items})
    emit({"items": items})


def main():
    args = sys.argv[1:]
    wanted = [args[i + 1] for i, a in enumerate(args[:-1]) if a == "--account"]
    if not args:
        print(__doc__)
        return
    cmd = args[0]
    if cmd == "game" and len(args) > 1 and args[1].isdigit():
        cmd_game(int(args[1]), wanted)
    elif cmd == "friends":
        cmd_friends(wanted)
    elif cmd == "wishlist":
        cmd_wishlist(wanted)
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
