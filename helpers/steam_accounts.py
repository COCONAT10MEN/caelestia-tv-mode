#!/usr/bin/env python3
"""Steam accounts for Caelestia TV Mode: which accounts this PC has signed in to, and
switching between them without Steam's own account picker.

  steam_accounts.py list
      {"accounts": [{"id", "account", "persona", "avatar", "remembered"}],
       "current": "<account name Steam is (or will be) signed in as>", "running": bool}

  steam_accounts.py switch <account name>
      One JSON line per step: {"e": "stopping"} {"e": "switched"} or {"e": "same"},
      or {"e": "error", "msg"}. Steam is closed if it is running on another account,
      and the account is made the one Steam signs in to automatically; starting a game
      through steam:// then opens Steam on it. Only accounts Steam remembers (signed in
      before with "Remember me") can be switched to without a password.

  --root DIR / --registry FILE point at another Steam folder (tests).
"""

import json
import os
import shutil
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
ROOTS = [os.path.join(HOME, ".local/share/Steam"), os.path.join(HOME, ".steam/steam"),
         os.path.join(HOME, ".var/app/com.valvesoftware.Steam/.local/share/Steam")]
REGISTRIES = [os.path.join(HOME, ".steam/registry.vdf"),
              os.path.join(HOME, ".var/app/com.valvesoftware.Steam/.steam/registry.vdf")]
STEAMID64 = 76561197960265728


# --------------------------------------------------------------------- text VDF

def parse(text):
    """Text VDF -> nested lists of [key, value] (keeps order and key case)."""
    tokens = []
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if c in " \t\r\n":
            i += 1
        elif c == "/" and text.startswith("//", i):
            j = text.find("\n", i)
            i = n if j < 0 else j
        elif c in "{}":
            tokens.append(c)
            i += 1
        elif c == '"':
            j = i + 1
            buf = []
            while j < n and text[j] != '"':
                if text[j] == "\\" and j + 1 < n:
                    buf.append(text[j:j + 2])
                    j += 2
                else:
                    buf.append(text[j])
                    j += 1
            tokens.append(("s", "".join(buf)))
            i = j + 1
        else:
            j = i
            while j < n and text[j] not in " \t\r\n{}\"":
                j += 1
            tokens.append(("s", text[i:j]))
            i = j

    pos = 0

    def block():
        nonlocal pos
        out = []
        while pos < len(tokens):
            t = tokens[pos]
            if t == "}":
                pos += 1
                return out
            key = t[1] if isinstance(t, tuple) else ""
            pos += 1
            if pos < len(tokens) and tokens[pos] == "{":
                pos += 1
                out.append([key, block()])
            elif pos < len(tokens) and isinstance(tokens[pos], tuple):
                out.append([key, tokens[pos][1]])
                pos += 1
        return out

    return block()


def dump(node, depth=0):
    out = []
    pad = "\t" * depth
    for k, v in node:
        if isinstance(v, list):
            out.append(f'{pad}"{k}"\n{pad}{{\n{dump(v, depth + 1)}{pad}}}\n')
        else:
            out.append(f'{pad}"{k}"\t\t"{v}"\n')
    return "".join(out)


def get(node, *path):
    for p in path:
        if not isinstance(node, list):
            return None
        for k, v in node:
            if k.lower() == p.lower():
                node = v
                break
        else:
            return None
    return node


def put(node, key, value):
    for item in node:
        if item[0].lower() == key.lower():
            item[1] = value
            return
    node.append([key, value])


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return parse(f.read())
    except OSError:
        return None


def write(path, tree):
    shutil.copy2(path, path + ".tv-mode-backup")
    tmp = path + ".tv-mode-tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(dump(tree))
    os.replace(tmp, path)


# ------------------------------------------------------------------------ steam

def find_root(override):
    for r in ([override] if override else ROOTS):
        if r and os.path.isfile(os.path.join(r, "config", "loginusers.vdf")):
            return os.path.realpath(r)
    return None


def find_registry(override):
    for r in ([override] if override else REGISTRIES):
        if r and os.path.isfile(r):
            return r
    return None


def steam_pid(registry):
    """Steam's pid while it runs, else 0."""
    cands = []
    reg = read(registry) if registry else None
    if reg:
        try:
            cands.append(int(get(reg, "Registry", "HKLM", "Software", "Valve", "Steam", "SteamPID") or 0))
        except ValueError:
            pass
    try:
        with open(os.path.join(HOME, ".steam", "steam.pid")) as f:
            cands.append(int(f.read().strip() or 0))
    except (OSError, ValueError):
        pass
    for pid in cands:
        if pid <= 0:
            continue
        try:
            with open(f"/proc/{pid}/comm") as f:
                if f.read().strip().lower().startswith("steam"):
                    return pid
        except OSError:
            continue
    return 0


def users(root):
    tree = read(os.path.join(root, "config", "loginusers.vdf")) or []
    return tree, get(tree, "users") or []


def current_account(root, registry, running):
    _, us = users(root)
    reg = read(registry) if registry else None
    if running and reg:
        active = get(reg, "Registry", "HKCU", "Software", "Valve", "Steam", "ActiveProcess", "ActiveUser")
        try:
            aid = int(active or 0)
        except ValueError:
            aid = 0
        if aid:
            for sid, u in us:
                if isinstance(u, list) and sid.isdigit() and int(sid) - STEAMID64 == aid:
                    return get(u, "AccountName") or ""
    if reg:
        auto = get(reg, "Registry", "HKCU", "Software", "Valve", "Steam", "AutoLoginUser")
        if auto:
            return auto
    for sid, u in us:
        if isinstance(u, list) and (get(u, "MostRecent") == "1" or get(u, "AutoLogin") == "1"):
            return get(u, "AccountName") or ""
    return ""


def cmd_list(root, registry):
    running = steam_pid(registry) > 0
    _, us = users(root)
    accounts = []
    for sid, u in us:
        if not isinstance(u, list):
            continue
        name = get(u, "AccountName") or ""
        if not name:
            continue
        avatar = os.path.join(root, "config", "avatarcache", f"{sid}.png")
        accounts.append({
            "id": sid,
            "account": name,
            "persona": get(u, "PersonaName") or name,
            "avatar": avatar if os.path.isfile(avatar) else "",
            "remembered": get(u, "RememberPassword") == "1",
            "lastUsed": int(get(u, "Timestamp") or 0),
        })
    print(json.dumps({"accounts": accounts, "current": current_account(root, registry, running),
                      "running": running}), flush=True)


def emit(**kw):
    print(json.dumps(kw), flush=True)


def cmd_switch(root, registry, account, test):
    tree, us = users(root)
    if not any(isinstance(u, list) and (get(u, "AccountName") or "").lower() == account.lower() for _, u in us):
        emit(e="error", msg="unknown account")
        return 1
    pid = steam_pid(registry)
    cur = current_account(root, registry, pid > 0)
    if cur.lower() == account.lower() and (pid > 0 or not registry or
                                           get(read(registry), "Registry", "HKCU", "Software", "Valve", "Steam", "AutoLoginUser") == cur):
        emit(e="same")
        return 0

    if pid > 0:
        emit(e="stopping")
        if not test:
            subprocess.Popen(["steam", "-shutdown"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                             start_new_session=True)
        deadline = time.monotonic() + 60
        while time.monotonic() < deadline and steam_pid(registry) > 0:
            time.sleep(0.5)
        if steam_pid(registry) > 0:
            emit(e="error", msg="Steam didn't close")
            return 1
        # Steam writes its files as it exits: let it finish.
        time.sleep(1.5)
        tree, us = users(root)

    for _, u in us:
        if not isinstance(u, list):
            continue
        me = (get(u, "AccountName") or "").lower() == account.lower()
        put(u, "AutoLogin", "1" if me else "0")
        if get(u, "MostRecent") is not None or me:
            put(u, "MostRecent", "1" if me else "0")
        if me:
            put(u, "AllowAutoLogin", "1")
    write(os.path.join(root, "config", "loginusers.vdf"), tree)

    if registry:
        reg = read(registry)
        node = get(reg, "Registry", "HKCU", "Software", "Valve", "Steam")
        if isinstance(node, list):
            put(node, "AutoLoginUser", account)
            put(node, "RememberPassword", "1")
            write(registry, reg)
    emit(e="switched")
    return 0


def main():
    args = sys.argv[1:]
    root_o = reg_o = None
    test = False
    rest = []
    i = 0
    while i < len(args):
        if args[i] == "--root" and i + 1 < len(args):
            root_o = args[i + 1]
            i += 2
        elif args[i] == "--registry" and i + 1 < len(args):
            reg_o = args[i + 1]
            i += 2
        elif args[i] == "--test":
            test = True
            i += 1
        else:
            rest.append(args[i])
            i += 1
    root = find_root(root_o)
    registry = find_registry(reg_o)
    if not root:
        if rest[:1] == ["list"]:
            print(json.dumps({"accounts": [], "current": "", "running": False}), flush=True)
            return 0
        emit(e="error", msg="Steam isn't set up")
        return 1
    if rest[:1] == ["list"]:
        cmd_list(root, registry)
        return 0
    if rest[:1] == ["switch"] and len(rest) > 1:
        return cmd_switch(root, registry, rest[1], test)
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
