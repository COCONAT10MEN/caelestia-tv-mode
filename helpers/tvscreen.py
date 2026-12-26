#!/usr/bin/env python3
"""The TV's screen belongs to TV mode while it is open.

  tvscreen.py claim OUTPUT   turn Caelestia's desktop (bar, wallpaper, pop-ups) off on
                             OUTPUT, so only TV mode and what it starts show there
  tvscreen.py release        give every claimed screen back exactly as it was
  tvscreen.py factor [OUTPUT] the Qt scale factor that makes OUTPUT look like 1920x1080
                             to TV mode (0.711 on a 1366x768 TV, 2 on a 4K one), so it
                             draws at the screen's real pixels instead of being shrunk
                             or stretched (sharp text and icons); prints nothing for 1

Uses Caelestia's own per-screen setting (~/.config/caelestia/monitors/<OUTPUT>/shell.json,
"enabled"). What was there before is remembered in ~/.local/state, so a reboot or a
crash in between can still be undone (the desktop plugin releases at start-up when TV
mode isn't running).
"""
import json
import os
import sys

CONF = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "caelestia", "monitors")
STATE_DIR = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "caelestia-tv-mode")
STATE = os.path.join(STATE_DIR, "claimed-screens.json")
MISSING = "__missing__"


def read_json(path, default):
    try:
        with open(path) as f:
            text = f.read().strip()
        return json.loads(text) if text else default
    except (OSError, ValueError):
        return default


def write_json(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(data, f, indent=4)
        f.write("\n")
    os.replace(tmp, path)


def screen_file(name):
    return os.path.join(CONF, name, "shell.json")


def claim(name):
    if os.environ.get("TV_OS") == "1":
        return  # (no desktop on it)
    if not name or "/" in name:
        return
    claimed = read_json(STATE, {})
    conf = read_json(screen_file(name), {})
    if not isinstance(conf, dict):
        return
    if name not in claimed:
        claimed[name] = conf.get("enabled", MISSING)
        write_json(STATE, claimed)
    if conf.get("enabled") is not False:
        conf["enabled"] = False
        write_json(screen_file(name), conf)


def release():
    claimed = read_json(STATE, {})
    for name, before in claimed.items():
        conf = read_json(screen_file(name), {})
        if not isinstance(conf, dict):
            continue
        if before == MISSING:
            conf.pop("enabled", None)
        else:
            conf["enabled"] = before
        write_json(screen_file(name), conf)
    try:
        os.remove(STATE)
    except OSError:
        pass


def factor(name):
    import subprocess
    try:
        out = subprocess.run(["kscreen-doctor", "-j"], capture_output=True, text=True, timeout=5).stdout
        outputs = [o for o in json.loads(out).get("outputs", []) if o.get("connected") and o.get("enabled", True)]
    except (OSError, ValueError, subprocess.SubprocessError):
        return None
    if not name:
        cfg = read_json(os.path.join(os.path.dirname(CONF), "tv-mode.json"), {})
        name = cfg.get("outputName", "") if isinstance(cfg, dict) else ""
    o = next((o for o in outputs if o.get("name") == name), None)
    # Caelestia TV OS always has a screen to be on: the first one, whichever was wanted.
    if not o and outputs and os.environ.get("TV_OS") == "1":
        o = outputs[0]
    if not o:
        return None
    mode = next((m for m in o.get("modes", []) if m.get("id") == o.get("currentModeId")), None)
    size = (mode or {}).get("size") or o.get("size") or {}
    w, h = size.get("width", 0), size.get("height", 0)
    if o.get("rotation") in (2, 8):
        w, h = h, w
    scale = o.get("scale") or 1
    if not w or not h:
        return None
    f = min(w / scale / 1920, h / scale / 1080)
    return None if abs(f - 1) < 0.01 else round(f, 6)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "claim":
        # One TV at a time: a different screen gets the previous one back first.
        claimed = read_json(STATE, {})
        target = sys.argv[2] if len(sys.argv) > 2 else ""
        if any(n != target for n in claimed):
            release()
        claim(target)
    elif cmd == "release":
        release()
    elif cmd == "factor":
        f = factor(sys.argv[2] if len(sys.argv) > 2 else "")
        if f:
            print(f)
    else:
        print(__doc__)
        sys.exit(2)
