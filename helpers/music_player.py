#!/usr/bin/env python3
"""Background music for Caelestia TV Mode: one audio-only mpv, driven over its IPC
socket. Lives as long as TV mode does (stdin closing stops the music).

stdin, one JSON object per line:
  {"cmd": "play", "files": [...], "index": 0}   replace the queue and start
  {"cmd": "toggle"} | {"cmd": "pause", "on": true} | {"cmd": "next"} | {"cmd": "prev"}
  {"cmd": "jump", "index": 3} | {"cmd": "seek", "sec": 10} | {"cmd": "seekTo", "sec": 42}
  {"cmd": "shuffle", "on": true} | {"cmd": "repeat", "mode": "off" | "all" | "one"}
  {"cmd": "volume", "value": 80} | {"cmd": "stop"}
  {"cmd": "add", "files": [...], "next": true}   play next / add to the end of the queue
  {"cmd": "remove", "index": 3}                 take a song (index as given) out of the queue
  {"cmd": "stopAfter", "on": true}              pause when this song ends
TV_MUSIC_SILENT=1 plays to no audio device (tests).

stdout, one JSON object per line:
  {"e": "ready"}
  {"e": "state", "playing": bool, "index": n, "pos": s, "dur": s, "idle": bool, ...}
  {"e": "order", "order": [...]}    the songs (indices as given) in the order they play
  {"e": "stopped-after"}            the sleep timer's "end of this song" happened
"""

import json
import os
import random
import selectors
import socket
import subprocess
import sys
import tempfile
import time

SOCK = os.path.join(tempfile.gettempdir(), f"caelestia-tv-music-{os.getpid()}.sock")

state = {"paused": False, "index": -1, "pos": 0.0, "dur": 0.0, "idle": True}
queue = {"files": [], "order": [], "shuffle": False, "repeat": "off", "stopAfter": False}
last_emit = [0.0]


def emit(obj):
    try:
        sys.stdout.write(json.dumps(obj) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        shutdown(0)


def emit_state(force=False):
    now = time.monotonic()
    if not force and now - last_emit[0] < 0.5:
        return
    last_emit[0] = now
    # index: position in the files list as given (not the shuffled order).
    i = state["index"]
    real = queue["order"][i] if 0 <= i < len(queue["order"]) else -1
    emit({"e": "state", "playing": not state["paused"] and not state["idle"], "index": real, "pos": round(state["pos"], 1),
          "dur": round(state["dur"], 1), "idle": state["idle"], "shuffle": queue["shuffle"],
          "repeat": queue["repeat"]})


mpv = subprocess.Popen(
    ["mpv", "--no-video", "--idle=yes", "--no-terminal", "--force-window=no", "--audio-display=no",
     "--input-ipc-server=" + SOCK, "--no-config", "--volume=100", "--gapless-audio=weak",
     "--keep-open=no", "--msg-level=all=no"] + (["--ao=null"] if os.environ.get("TV_MUSIC_SILENT") == "1" else []),
    stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)

conn = None
for _ in range(100):
    try:
        conn = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        conn.connect(SOCK)
        break
    except OSError:
        conn = None
        time.sleep(0.05)
if conn is None:
    emit({"e": "error", "msg": "mpv didn't start"})
    mpv.kill()
    sys.exit(1)


def shutdown(code):
    try:
        mpv.terminate()
        mpv.wait(timeout=3)
    except Exception:
        try:
            mpv.kill()
        except Exception:
            pass
    try:
        os.unlink(SOCK)
    except OSError:
        pass
    os._exit(code)


def send(*args):
    try:
        conn.sendall((json.dumps({"command": list(args)}) + "\n").encode())
    except OSError:
        shutdown(1)


for i, prop in enumerate(["pause", "time-pos", "duration", "playlist-pos", "idle-active"]):
    send("observe_property", i + 1, prop)


def apply_repeat():
    r = queue["repeat"]
    send("set_property", "loop-file", "inf" if r == "one" else "no")
    send("set_property", "loop-playlist", "inf" if r == "all" else "no")


def emit_order():
    emit({"e": "order", "order": queue["order"]})


def load(start_real):
    files = queue["files"]
    order = list(range(len(files)))
    if queue["shuffle"]:
        rest = [i for i in order if i != start_real]
        random.shuffle(rest)
        order = ([start_real] if 0 <= start_real < len(files) else []) + rest
    queue["order"] = order
    send("playlist-clear")
    send("stop")
    for n, i in enumerate(order):
        send("loadfile", files[i], "append-play" if n == 0 else "append")
    start = order.index(start_real) if start_real in order else 0
    send("set_property", "playlist-pos", start)
    send("set_property", "pause", False)
    apply_repeat()
    emit_order()


def on_command(m):
    c = m.get("cmd")
    if c == "play":
        queue["files"] = [f for f in m.get("files", []) if f]
        if queue["files"]:
            load(int(m.get("index", 0)))
    elif c == "toggle":
        send("cycle", "pause")
    elif c == "pause":
        send("set_property", "pause", bool(m.get("on", True)))
    elif c == "next":
        send("playlist-next", "force")
    elif c == "prev":
        # Like every player: back to the start first, the song before only near the start.
        if state["pos"] > 4:
            send("seek", 0, "absolute")
        else:
            send("playlist-prev", "force")
    elif c == "jump":
        real = int(m.get("index", 0))
        if real in queue["order"]:
            send("set_property", "playlist-pos", queue["order"].index(real))
            send("set_property", "pause", False)
    elif c == "seek":
        send("seek", float(m.get("sec", 0)), "relative")
    elif c == "seekTo":
        send("seek", float(m.get("sec", 0)), "absolute")
    elif c == "shuffle":
        on = bool(m.get("on"))
        if on != queue["shuffle"] and queue["files"]:
            i = state["index"]
            real = queue["order"][i] if 0 <= i < len(queue["order"]) else 0
            pos = state["pos"]
            paused = state["paused"]
            queue["shuffle"] = on
            load(real)
            if pos > 1:
                send("seek", pos, "absolute")
            if paused:
                send("set_property", "pause", True)
        queue["shuffle"] = on
        emit_state(True)
    elif c == "repeat":
        queue["repeat"] = m.get("mode", "off")
        apply_repeat()
        emit_state(True)
    elif c == "volume":
        send("set_property", "volume", float(m.get("value", 100)))
    elif c == "device":
        # The output TV mode's sound goes to ("" = the PC's default).
        if os.environ.get("TV_MUSIC_SILENT") != "1":
            send("set_property", "audio-device", "pulse/" + m["name"] if m.get("name") else "auto")
    elif c == "add":
        files = [f for f in m.get("files", []) if f]
        if not files:
            return
        if not queue["files"] or state["idle"]:
            queue["files"] = files
            load(0)
            return
        cur = state["index"] if 0 <= state["index"] < len(queue["order"]) else len(queue["order"]) - 1
        at = cur + 1 if m.get("next") else len(queue["order"])
        for k, f in enumerate(files):
            real = len(queue["files"])
            queue["files"].append(f)
            send("loadfile", f, "append")
            # mpv appended it last; move it into place.
            pos = at + k
            if pos < len(queue["order"]):
                send("playlist-move", len(queue["order"]), pos)
            queue["order"].insert(pos, real)
        emit_order()
    elif c == "remove":
        real = int(m.get("index", -1))
        if real in queue["order"]:
            pos = queue["order"].index(real)
            send("playlist-remove", pos)
            queue["order"].pop(pos)
            emit_order()
    elif c == "stopAfter":
        queue["stopAfter"] = bool(m.get("on"))
    elif c == "stop":
        send("stop")
        queue["files"], queue["order"] = [], []
    elif c == "quit":
        shutdown(0)


def on_mpv(m):
    if m.get("event") != "property-change":
        return
    name, v = m.get("name"), m.get("data")
    if name == "pause":
        state["paused"] = bool(v)
        emit_state(True)
    elif name == "time-pos":
        state["pos"] = v or 0.0
        emit_state()
    elif name == "duration":
        state["dur"] = v or 0.0
        emit_state(True)
    elif name == "playlist-pos":
        new = v if isinstance(v, int) else -1
        # Sleep timer, "end of this song": the next one starts paused at its beginning.
        if queue["stopAfter"] and new != state["index"] and state["index"] >= 0 and new >= 0:
            queue["stopAfter"] = False
            send("set_property", "pause", True)
            send("seek", 0, "absolute")
            emit({"e": "stopped-after"})
        state["index"] = new
        emit_state(True)
    elif name == "idle-active":
        state["idle"] = bool(v)
        emit_state(True)


sel = selectors.DefaultSelector()
sel.register(sys.stdin, selectors.EVENT_READ, "in")
sel.register(conn, selectors.EVENT_READ, "mpv")
buf = b""
inbuf = b""
emit({"e": "ready"})
while True:
    for key, _ in sel.select(timeout=1):
        if key.data == "in":
            # Raw reads: several commands can arrive at once, and a buffered readline
            # would leave the rest waiting for the next input.
            chunk = os.read(sys.stdin.fileno(), 65536)
            if not chunk:
                shutdown(0)
            inbuf += chunk
            while b"\n" in inbuf:
                line, inbuf = inbuf.split(b"\n", 1)
                try:
                    on_command(json.loads(line))
                except ValueError:
                    pass
        else:
            data = conn.recv(65536)
            if not data:
                shutdown(1)
            buf += data
            while b"\n" in buf:
                line, buf = buf.split(b"\n", 1)
                try:
                    on_mpv(json.loads(line))
                except ValueError:
                    pass
    if mpv.poll() is not None:
        shutdown(1)
