#!/usr/bin/env python3
"""Where TV mode's sound goes (Settings -> TV -> Sound).

  audio.py list                     the outputs, as JSON [{name, label}]
  audio.py apply MODE MODEL         switch: MODE is "display" (the TV's own HDMI/DP
                                    sound, found by its MODEL), "default" or a sink name
  audio.py restore                  back to what the desktop used before

The desktop's output is remembered once per session and put back on restore.
"""
import json
import os
import subprocess
import sys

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


def pick(mode, model):
    all_ = sinks()
    if mode == "display":
        model = model.strip().lower()
        # PipeWire names the HDMI/DP output after the screen: "... (HDMI) [VG259Q3A]".
        for s in all_:
            if model and model in s.get("description", "").lower():
                return s["name"]
        return None
    return mode if any(s["name"] == mode for s in all_) else None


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
    elif cmd == "apply":
        mode = sys.argv[2] if len(sys.argv) > 2 else "display"
        model = sys.argv[3] if len(sys.argv) > 3 else ""
        if mode == "default":
            restore()
            return
        target = pick(mode, model)
        if not target:
            return
        if not os.path.exists(STATE):
            os.makedirs(os.path.dirname(STATE), exist_ok=True)
            with open(STATE, "w") as f:
                f.write(pactl("get-default-sink").strip())
        pactl("set-default-sink", target)
    elif cmd == "restore":
        restore()


if __name__ == "__main__":
    main()
