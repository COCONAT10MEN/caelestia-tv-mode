#!/usr/bin/env python3
"""Shares app favourites with Caelestia's desktop launcher.

    apps.py favourite <desktop-id> on|off

Edits launcher.favouriteApps in ~/.config/caelestia/shell.json (keeping everything
else as it is) and replaces the file atomically, so the shell reloads it cleanly.
"""
import json
import os
import sys
import tempfile


def shell_json() -> str:
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    return os.path.join(base, "caelestia", "shell.json")


def favourite(app_id: str, on: bool) -> int:
    path = shell_json()
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        data = {}
    except (OSError, ValueError) as e:
        print(f"can't read {path}: {e}", file=sys.stderr)
        return 1
    launcher = data.setdefault("launcher", {})
    favs = [x for x in launcher.get("favouriteApps", []) if x != app_id]
    if on:
        favs.append(app_id)
    if favs == launcher.get("favouriteApps", []):
        return 0
    launcher["favouriteApps"] = favs
    d = os.path.dirname(path)
    os.makedirs(d, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".shell.json.", dir=d)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=4, ensure_ascii=False)
            f.write("\n")
        try:
            os.chmod(tmp, os.stat(path).st_mode & 0o777)
        except OSError:
            pass
        os.replace(tmp, path)
    except OSError as e:
        print(f"can't write {path}: {e}", file=sys.stderr)
        try:
            os.unlink(tmp)
        except OSError:
            pass
        return 1
    return 0


def main() -> int:
    if len(sys.argv) == 4 and sys.argv[1] == "favourite" and sys.argv[3] in ("on", "off"):
        return favourite(sys.argv[2], sys.argv[3] == "on")
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
