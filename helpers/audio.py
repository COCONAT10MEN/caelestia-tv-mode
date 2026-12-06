#!/usr/bin/env python3
"""Where TV mode's sound goes (Settings -> TV -> Sound).

  audio.py list                     the outputs, as JSON [{name, label}]
  audio.py restore                  undo 1.7.2's whole-PC switch, if one is left over

Since 1.8.0 the PC's default output is never changed: helpers/windows.py moves only
TV mode's own sound (and what it started) to the chosen output, using pick() here.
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
    elif cmd == "restore":
        restore()


if __name__ == "__main__":
    main()
