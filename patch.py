#!/usr/bin/env python3
"""Caelestia TV Mode patcher for the Caelestia shell.

Caelestia's plugin API has no hook for a page in Settings, so this script adds one:

* copies shell/TvModePage.qml into modules/nexus/pages/display/
* adds a "TV Mode" entry under Display & Sound, right after Displays

Every change is wrapped in marker comments that also store the original text
(base64), so `revert` restores the files byte for byte. The plugin runs `apply`
on every shell start: after a Caelestia update replaces the files, it patches
them again. It is all-or-nothing: if the snippet no longer matches, every file
is put back to stock instead of leaving a half-patched shell. TV mode itself
never runs inside the shell and is not affected by any of this.

Usage:
    patch.py apply  <shell dir>  -> OK | PATCHED | FAILED[+RELOAD]: <reason>
    patch.py revert <shell dir>  -> REVERTED | NOTHING
    patch.py status <shell dir>  -> APPLIED | PARTIAL | MISSING
    patch.py watchdog <shell dir> -> OK | REVERTED | NOTHING  (run by systemd after an adapted patch)
"""

import base64
import os
import re
import sys
import tempfile

TAG = "caelestia-tv-mode"
VERSION = "1"
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import heal  # noqa: E402  (self-repair when Caelestia changes a little)

try:
    import json as _json
    NAME = _json.load(open(os.path.join(HERE, "metadata.json"))).get("name") or TAG
except (OSError, ValueError):
    NAME = TAG
MANAGED = f"// {TAG}:managed"
CREATED = {
    "modules/nexus/pages/display/TvModePage.qml": os.path.join(HERE, "shell", "TvModePage.qml"),
}
BLOCK_RE = re.compile(
    r"^// " + TAG + r":begin[^\n]*\n.*?^// " + TAG + r":orig ([A-Za-z0-9+/=]*)\n// " + TAG + r":end\n",
    re.S | re.M,
)

# (file, exact original snippet, replacement). Snippets are whole lines.
OPS = [
    (
        "modules/nexus/PageCompRegistry.qml",
        '                SubPage { key: "displayModes"; label: qsTr("Display Modes"); keywords: ["resolution", "mode", "refresh rate", "hz"]; Component { DisplayModesPage {} } }\n'
        "            }\n",
        '                SubPage { key: "displayModes"; label: qsTr("Display Modes"); keywords: ["resolution", "mode", "refresh rate", "hz"]; Component { DisplayModesPage {} } }\n'
        "            }\n"
        "\n"
        "            // Caelestia TV Mode: its settings, as a page of its own.\n"
        "            Page {\n"
        '                key: "tvMode"\n'
        '                label: qsTr("TV Mode")\n'
        '                icon: "tv"\n'
        '                description: qsTr("A full-screen, controller-first home for your TV: games, movies, shows and apps")\n'
        '                keywords: ["tv", "tv mode", "big picture", "console", "controller", "gamepad", "couch", "hdmi", "living room", "steam", "movies"]\n'
        "                component: Component { TvModePage {} }\n"
        "            }\n",
    ),
]


def block(original: str, replacement: str) -> str:
    b64 = base64.b64encode(original.encode()).decode()
    return f"// {TAG}:begin v{VERSION}\n{replacement}// {TAG}:orig {b64}\n// {TAG}:end\n"


def strip(text: str) -> str:
    return BLOCK_RE.sub(lambda m: base64.b64decode(m.group(1)).decode(), text)


def read(path: str):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except FileNotFoundError:
        return None


def write_atomic(path: str, text: str) -> None:
    mode = os.stat(path).st_mode & 0o7777 if os.path.exists(path) else 0o644
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix="." + os.path.basename(path) + ".")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
        os.chmod(tmp, mode)
        os.replace(tmp, path)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


RETIRED_FILES = []


def plan(shell: str):
    """Current, stock and patched text of every touched file."""
    files = sorted({op[0] for op in OPS} | {f for f in RETIRED_FILES if os.path.exists(os.path.join(shell, f))})
    current = {}
    for rel in files:
        text = read(os.path.join(shell, rel))
        if text is None:
            raise FileNotFoundError(rel)
        current[rel] = text
    stock = {rel: strip(text) for rel, text in current.items()}
    return current, stock


def patched(stock: dict):
    """(patched texts, files that needed adapting to this Caelestia)."""
    return heal.patch_ops(OPS, stock, block, TAG)


def created_state(shell: str):
    """[(dest, wanted text, current text or None, ours?)]"""
    res = []
    for rel, src in CREATED.items():
        with open(src, encoding="utf-8") as f:
            want = f.read().replace("@PLUGIN_DIR@", HERE)
        dest = os.path.join(shell, rel)
        cur = read(dest)
        res.append((dest, want, cur, cur is None or MANAGED in cur))
    return res


def remove_created(shell: str) -> bool:
    changed = False
    for dest, _want, cur, ours in created_state(shell):
        if cur is not None and ours:
            os.unlink(dest)
            changed = True
    return changed


def main() -> int:
    if len(sys.argv) != 3 or sys.argv[1] not in ("apply", "revert", "status", "watchdog"):
        print(__doc__.strip())
        return 2
    action, shell = sys.argv[1], sys.argv[2]
    heal.hold_shell_lock()  # other plugins patch at the same moment

    try:
        current, stock = plan(shell)
    except FileNotFoundError as e:
        print(f"FAILED: shell file missing: {e}")
        return 1

    def write_stock():
        cur, stk = plan(shell)
        for rel, text in stk.items():
            if text != cur[rel]:
                write_atomic(os.path.join(shell, rel), text)
        remove_created(shell)

    guard = heal.Guard(TAG, os.path.abspath(__file__), shell, NAME)
    if action == "watchdog":
        print(guard.watchdog(write_stock))
        return 0

    if action == "status":
        n = sum(len(BLOCK_RE.findall(t)) for t in current.values())
        made = all(cur is not None and ours for _d, _w, cur, ours in created_state(shell))
        print("APPLIED" if n == len(OPS) and made else ("MISSING" if n == 0 and not made else "PARTIAL"))
        return 0

    if action == "revert":
        changed = False
        for rel, text in stock.items():
            if text != current[rel]:
                write_atomic(os.path.join(shell, rel), text)
                changed = True
        changed = remove_created(shell) or changed
        print("REVERTED" if changed else "NOTHING")
        return 0

    # apply
    try:
        want, healed = patched(stock)
        if guard.refused(stock, healed):
            raise ValueError("adapting to this Caelestia failed before, so it stays off until a plugin update")
    except ValueError as e:
        # All-or-nothing: put everything back to stock so the shell stays sane.
        changed = False
        for rel, text in stock.items():
            if text != current[rel]:
                write_atomic(os.path.join(shell, rel), text)
                changed = True
        changed = remove_created(shell) or changed
        print(f"FAILED{'+RELOAD' if changed else ''}: {e}")
        return 1

    for dest, _w, cur, ours in created_state(shell):
        if cur is not None and not ours:
            print(f"FAILED: {dest} exists and is not ours; not touching it")
            return 1

    changed = False
    for dest, wanted, cur, _ours in created_state(shell):
        if cur != wanted:
            write_atomic(dest, wanted)
            changed = True
    touched = [rel for rel, text in want.items() if text != current[rel]]
    for rel in touched:
        write_atomic(os.path.join(shell, rel), want[rel])
        changed = True
    if changed:
        # Watch every file just patched: if Caelestia doesn't come back right, undo.
        guard.record(stock, touched or healed)
        print("PATCHED")
        return 0
    failed = guard.check(write_stock)
    if failed:
        print(failed)
        return 1
    print("OK")
    return 0


if __name__ == "__main__":
    # (On Caelestia TV OS there is no Caelestia shell to change.)
    sys.exit(0 if os.environ.get("TV_OS") == "1" else main())
