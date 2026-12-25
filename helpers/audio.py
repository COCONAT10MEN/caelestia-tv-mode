#!/usr/bin/env python3
"""Where TV mode's sound goes (Settings -> TV -> Sound).

  audio.py list                     the outputs, as JSON [{name, label}]
  audio.py restore                  undo 1.7.2's whole-PC switch, if one is left over
  audio.py vol MODE MODEL [+N|-N|=N|mute]   the volume of where TV mode's sound goes
                                    (0-150 %: past 100 is boosted)
                                    (changed first if asked), as JSON

While TV mode is open the PC's default output is the one picked in Settings (so every
sound, games and all, plays there): helpers/windows.py switches it with switch_to() as
TV mode opens (and when the TV's output appears), and restore() puts the one from
before back as it closes (or, after a crash, when the desktop starts).
"""
import json
import os
import subprocess
import sys

# The top of the one volume (menu, video and music player): 100 is the output at full.
MAX = 150
STATE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "caelestia-tv-mode", "audio-before")


def pactl(*args):
    try:
        return subprocess.run(["pactl", *args], capture_output=True, text=True, timeout=5).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def sinks():
    try:
        return json.loads(pactl("-f", "json", "list", "sinks") or "[]")
    except ValueError:
        return []


def plugged(s):
    port = s.get("active_port")
    return not port or any(p.get("name") == port and p.get("availability") != "not available" for p in s.get("ports", []))


def pick(mode, model, all_=None):
    """The sink for MODE ("display": the TV's own, found by its MODEL; or a sink name)."""
    all_ = sinks() if all_ is None else all_
    if mode == "display":
        model = model.strip().lower()
        # PipeWire names the HDMI/DP output after the screen: "... (HDMI 2) [LG TV]".
        for s in all_:
            if model and model in s.get("description", "").lower() and plugged(s):
                return s
        return None
    return next((s for s in all_ if s["name"] == mode), None)


def switch_to(name):
    """The PC's default output to NAME. The one before is kept (once) for restore()."""
    cur = pactl("get-default-sink").strip()
    if not name or cur == name:
        return
    if cur and not os.path.exists(STATE):
        try:
            os.makedirs(os.path.dirname(STATE), exist_ok=True)
            with open(STATE, "w") as f:
                f.write(cur)
        except OSError:
            pass
    pactl("set-default-sink", name)


def restore():
    try:
        with open(STATE) as f:
            before = f.read().strip()
        os.remove(STATE)
    except OSError:
        return
    if before:
        pactl("set-default-sink", before)


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "list":
        print(json.dumps([{"name": s["name"], "label": s.get("description") or s["name"]} for s in sinks()]))
    elif cmd == "vol":
        mode = sys.argv[2] if len(sys.argv) > 2 else "display"
        model = sys.argv[3] if len(sys.argv) > 3 else ""
        arg = sys.argv[4] if len(sys.argv) > 4 else ""
        all_ = sinks()
        sink = pick(mode, model, all_) if mode != "default" else None
        if not sink:
            default = pactl("get-default-sink").strip()
            sink = next((x for x in all_ if x["name"] == default), None)
        if not sink:
            print("{}")
            return
        if arg[:1] in ("+", "-", "=") and arg[1:].isdigit():
            pactl("set-sink-mute", sink["name"], "0")
            if arg[0] == "=":
                pactl("set-sink-volume", sink["name"], f"{max(0, min(MAX, int(arg[1:])))}%")
            else:
                cur = [v.get("value_percent", "0%") for v in (sink.get("volume") or {}).values()]
                try:
                    now = round(sum(int(v.rstrip("%")) for v in cur) / max(1, len(cur)))
                except ValueError:
                    now = 0
                want = max(0, min(MAX, min(MAX, now) + int(arg)))  # (from over MAX, - still goes down)
                pactl("set-sink-volume", sink["name"], f"{want}%")
        elif arg == "mute":
            pactl("set-sink-mute", sink["name"], "toggle")
        if arg:
            sink = next((x for x in sinks() if x["name"] == sink["name"]), sink)
        vols = [v.get("value_percent", "0%") for v in (sink.get("volume") or {}).values()]
        try:
            pct = round(sum(int(v.rstrip("%")) for v in vols) / max(1, len(vols)))
        except ValueError:
            pct = 0
        print(json.dumps({"name": sink["name"], "label": sink.get("description", sink["name"]), "volume": min(pct, MAX), "muted": bool(sink.get("mute"))}))
    elif cmd == "restore":
        restore()


if __name__ == "__main__":
    main()
