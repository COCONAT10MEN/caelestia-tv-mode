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
import re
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


CHOOSER = re.compile(r'("AlwaysShowUserChooser"\s+)"1"')


def quiet_chooser(root):
    """Steam's "Ask which account to use on startup" (config.vdf, WebStorage/Auth):
    while it is on, Steam shows its own account chooser at every start and ignores the
    account set to sign in automatically. TV mode asks instead, so it is turned off."""
    path = os.path.join(root, "config", "config.vdf")
    try:
        with open(path, encoding="utf-8", errors="surrogateescape") as f:
            text = f.read()
    except OSError:
        return False
    new, n = CHOOSER.subn(r'\1"0"', text)
    if not n:
        return False
    shutil.copy2(path, path + ".tv-mode-backup")
    tmp = path + ".tv-mode-tmp"
    with open(tmp, "w", encoding="utf-8", errors="surrogateescape") as f:
        f.write(new)
    os.replace(tmp, path)
    return True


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


def is_steam_client(pid):
    """The Steam client itself (not steamwebhelper, not a reused pid)."""
    try:
        with open(f"/proc/{pid}/comm") as f:
            if f.read().strip() != "steam":
                return False
        exe = os.path.realpath(f"/proc/{pid}/exe")
    except OSError:
        return False
    return os.path.basename(exe) == "steam" and "/proc/" not in exe


def scan_steam():
    try:
        pids = [int(d) for d in os.listdir("/proc") if d.isdigit()]
    except OSError:
        return 0
    for pid in pids:
        if pid != os.getpid() and is_steam_client(pid):
            return pid
    return 0


def steam_pid(registry):
    """Steam's pid while it runs, else 0. The pid files can be stale (and the number
    reused), so the running processes are what count."""
    if TEST_PID is not None:
        return TEST_PID()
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
        if pid > 0 and is_steam_client(pid):
            return pid
    return scan_steam()


TEST_PID = None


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
    # Already signed in to it: nothing to do. Not running: the files are still written,
    # so Steam can't fall back to asking which account.
    if pid > 0 and cur.lower() == account.lower():
        emit(e="same")
        return 0

    if pid > 0:
        emit(e="stopping")
        if not test:
            subprocess.Popen(["steam", "-shutdown"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                             start_new_session=True)
        deadline = time.monotonic() + 45
        asked_again = False
        while time.monotonic() < deadline and steam_pid(registry) > 0:
            time.sleep(0.5)
            # Steam sometimes ignores the first request while it is busy starting up.
            if not asked_again and not test and time.monotonic() > deadline - 30:
                asked_again = True
                subprocess.Popen(["steam", "-shutdown"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                 start_new_session=True)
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
        put(u, "MostRecent", "1" if me else "0")
        if me:
            put(u, "AllowAutoLogin", "1")
            put(u, "RememberPassword", "1")
            put(u, "WantsOfflineMode", "0")
            put(u, "SkipOfflineModeWarning", "0")
    write(os.path.join(root, "config", "loginusers.vdf"), tree)

    if registry:
        reg = read(registry)
        node = get(reg, "Registry", "HKCU", "Software", "Valve", "Steam")
        if isinstance(node, list):
            put(node, "AutoLoginUser", account)
            put(node, "RememberPassword", "1")
            write(registry, reg)
    if quiet_chooser(root):
        print("turned off Steam's account chooser at startup", file=sys.stderr, flush=True)
    print(f"switched Steam to {account}", file=sys.stderr, flush=True)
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
