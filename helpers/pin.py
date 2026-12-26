#!/usr/bin/env python3
"""Profile PINs (Settings → Profile → PIN), checked inside TV mode's own UI.

  pin.py set ID     PIN on stdin    store it (a salted PBKDF2 hash, never the PIN)
  pin.py check ID   PIN on stdin    prints {"ok": true|false}
  pin.py clear ID                   forget it

The hash goes into your KDE Wallet ("caelestia-tv-mode" folder) when the wallet is
open, so nothing ever asks for the wallet's password; otherwise into a file only you
can read (~/.local/share/caelestia-tv-mode/pins.json). On Caelestia TV OS (TV_OS=1)
there is no wallet: always the file, in ~/.local/state/caelestia-tv-mode/.
"""
import hashlib
import hmac
import json
import os
import secrets
import subprocess
import sys

FOLDER = "caelestia-tv-mode"
OS = os.environ.get("TV_OS") == "1"
BASE = (os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")) if OS else (os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"))
FILE = os.path.join(BASE, "caelestia-tv-mode", "pins.json")
ROUNDS = 300_000


def run(args, data=None):
    try:
        return subprocess.run(args, input=data, capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return None


def wallet():
    """The open KDE wallet's name, or None (never opens one: that would ask)."""
    if OS:
        return None
    for svc, path in (("org.kde.kwalletd6", "/modules/kwalletd6"), ("org.kde.kwalletd5", "/modules/kwalletd5")):
        r = run(["qdbus6", svc, path, "org.kde.KWallet.localWallet"])
        name = r.stdout.strip() if r and r.returncode == 0 else ""
        if name:
            o = run(["qdbus6", svc, path, "org.kde.KWallet.isOpen", name])
            if o and o.stdout.strip() == "true":
                return name
    return None


def load_file():
    try:
        with open(FILE) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save_file(d):
    os.makedirs(os.path.dirname(FILE), exist_ok=True)
    fd = os.open(FILE + ".tmp", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(d, f)
    os.replace(FILE + ".tmp", FILE)


def read(pid):
    w = wallet()
    if w:
        r = run(["kwallet-query", "-f", FOLDER, "-r", pid, w])
        if r and r.returncode == 0 and r.stdout.strip().startswith("pbkdf2$"):
            return r.stdout.strip()
    return load_file().get(pid)


def write(pid, value):
    w = wallet()
    d = load_file()
    if w and value:
        r = run(["kwallet-query", "-f", FOLDER, "-w", pid, w], value)
        if r and r.returncode == 0:
            d.pop(pid, None)
            save_file(d)
            return
    if value:
        d[pid] = value
    else:
        d.pop(pid, None)
        if w:
            run(["kwallet-query", "-f", FOLDER, "-w", pid, w], "")
    save_file(d)


def digest(pin, salt, rounds=ROUNDS):
    return hashlib.pbkdf2_hmac("sha256", pin.encode(), bytes.fromhex(salt), rounds).hex()


def main():
    cmd, pid = (sys.argv[1:3] + ["", ""])[:2]
    pid = "".join(c for c in pid if c.isalnum() or c in "-_")[:64]
    if not pid:
        return
    if cmd == "clear":
        write(pid, "")
        print(json.dumps({"ok": True}))
        return
    pin = sys.stdin.readline().strip()
    if not pin.isdigit() or not 4 <= len(pin) <= 8:
        print(json.dumps({"ok": False}))
        return
    if cmd == "set":
        salt = secrets.token_hex(16)
        write(pid, f"pbkdf2${ROUNDS}${salt}${digest(pin, salt)}")
        print(json.dumps({"ok": True}))
    elif cmd == "check":
        try:
            _, rounds, salt, want = (read(pid) or "").split("$")
            ok = hmac.compare_digest(digest(pin, salt, int(rounds)), want)
        except ValueError:
            ok = False
        print(json.dumps({"ok": ok}))


if __name__ == "__main__":
    main()
