#!/usr/bin/env python3
"""Control Steam's downloads from Caelestia TV Mode.

Steam has no command line for its download queue, so this drives Steam's own UI
scripting (SteamClient.Downloads, the same calls Steam's Downloads page makes) through
its local CEF debugging port, the way Decky Loader does. Steam only opens that port when
the empty flag file <Steam>/.cef-enable-remote-debugging exists, and reads it at start:
after `enable`, Steam needs one restart. The port only listens on this PC.

    steam_ctl.py enable | disable     add / remove the flag file
    steam_ctl.py status               {"flag", "running", "connected"}
    steam_ctl.py pause | resume       all of Steam's downloads
    steam_ctl.py first <appid>        that game to the front of Steam's queue, going
    steam_ctl.py remove <appid>       that game out of Steam's download queue
    steam_ctl.py restart              Steam closed and started again, quietly

Prints one JSON object: {"ok": true} or {"ok": false, "error": "..."} (status: its
fields). TV_STEAM_ROOT picks the Steam folder, TV_STEAM_CDP the port (host:port), and
with TV_DRY_RUN restart only says what it would do.
"""

import base64
import json
import os
import shutil
import socket
import subprocess
import sys
import time
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from library import steam_root  # noqa: E402

CDP = os.environ.get("TV_STEAM_CDP") or "127.0.0.1:8080"
FLAG = ".cef-enable-remote-debugging"


def out(obj):
    print(json.dumps(obj))


def root():
    return os.environ.get("TV_STEAM_ROOT") or steam_root()


def running():
    return subprocess.run(["pgrep", "-x", "steam"], stdout=subprocess.DEVNULL).returncode == 0


def target():
    """Steam's main script context (where SteamClient lives), or None."""
    try:
        with urllib.request.urlopen(f"http://{CDP}/json", timeout=2) as r:
            pages = json.load(r)
    except (OSError, ValueError):
        return None
    return next((p["webSocketDebuggerUrl"] for p in pages if p.get("title") == "SharedJSContext" and p.get("webSocketDebuggerUrl")), None)


def recv_exact(s, n):
    b = b""
    while len(b) < n:
        chunk = s.recv(n - len(b))
        if not chunk:
            raise OSError("Steam closed the connection")
        b += chunk
    return b


def evaluate(url, expr):
    """Runs EXPR in Steam's context over a bare WebSocket (no extra modules needed)."""
    u = urllib.parse.urlparse(url)
    s = socket.create_connection((u.hostname, u.port or 80), timeout=8)
    try:
        key = base64.b64encode(os.urandom(16)).decode()
        s.sendall((f"GET {u.path} HTTP/1.1\r\nHost: {u.hostname}:{u.port}\r\nUpgrade: websocket\r\n"
                   f"Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode())
        head = b""
        while b"\r\n\r\n" not in head:
            head += recv_exact(s, 1)
        if b" 101 " not in head.split(b"\r\n", 1)[0]:
            raise OSError("Steam refused the connection")
        msg = json.dumps({"id": 1, "method": "Runtime.evaluate",
                          "params": {"expression": expr, "awaitPromise": True, "returnByValue": True}}).encode()
        mask = os.urandom(4)
        n = len(msg)
        hdr = bytes([0x81]) + (bytes([0x80 | n]) if n < 126 else bytes([0x80 | 126]) + n.to_bytes(2, "big") if n < 65536
                               else bytes([0x80 | 127]) + n.to_bytes(8, "big"))
        s.sendall(hdr + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(msg)))
        data = b""
        while True:
            b0, b1 = recv_exact(s, 2)
            ln = b1 & 0x7F
            if ln == 126:
                ln = int.from_bytes(recv_exact(s, 2), "big")
            elif ln == 127:
                ln = int.from_bytes(recv_exact(s, 8), "big")
            payload = recv_exact(s, ln)
            if b0 & 0x0F in (0x1, 0x0):
                data += payload
                if b0 & 0x80:
                    reply = json.loads(data)
                    data = b""
                    if reply.get("id") == 1:
                        return reply
            elif b0 & 0x0F == 0x8:
                raise OSError("Steam closed the connection")
    finally:
        s.close()


# The calls Steam's own Downloads page makes. Each checks they're still there (Steam's
# updates rename things now and then), so a change says so instead of doing nothing.
CALLS = {
    "pause": ("SuspendDownloads", "D.SuspendDownloads(true)"),
    "resume": ("SuspendDownloads", "D.SuspendDownloads(false)"),
    "first": ("SetQueueIndex", "try { D.QueueAppUpdate(A); } catch (e) {} D.SetQueueIndex(A, 0); D.SuspendDownloads(false)"),
    "remove": ("RemoveFromDownloadList", "D.RemoveFromDownloadList(A)"),
}


def call(action, appid):
    url = target()
    if not url:
        return {"ok": False, "error": "notConnected"}
    fn, body = CALLS[action]
    expr = (f"(async () => {{ const D = SteamClient.Downloads; const A = {int(appid)};"
            f" if (typeof D?.{fn} !== 'function') return 'changed'; {body}; return 'ok'; }})()")
    try:
        r = evaluate(url, expr)
    except (OSError, ValueError) as e:
        return {"ok": False, "error": str(e)}
    v = (r.get("result") or {}).get("result", {}).get("value")
    if v == "ok":
        return {"ok": True}
    return {"ok": False, "error": "steamChanged" if v == "changed" else "failed"}


def restart():
    if os.environ.get("TV_DRY_RUN"):
        return {"ok": True, "dry": "steam -shutdown, then steam -silent"}
    steam = shutil.which("steam")
    if not steam:
        return {"ok": False, "error": "noSteam"}
    if running():
        subprocess.run([steam, "-shutdown"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20)
        for _ in range(60):
            if not running():
                break
            time.sleep(0.5)
    subprocess.Popen([steam, "-silent"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    return {"ok": True}


def main():
    args = sys.argv[1:]
    cmd = args[0] if args else ""
    r = root()
    if cmd in ("enable", "disable"):
        if not r:
            return out({"ok": False, "error": "noSteam"})
        path = os.path.join(r, FLAG)
        try:
            if cmd == "enable":
                open(path, "a").close()
            elif os.path.exists(path):
                os.remove(path)
        except OSError as e:
            return out({"ok": False, "error": str(e)})
        return out({"ok": True})
    if cmd == "status":
        return out({"flag": bool(r) and os.path.exists(os.path.join(r, FLAG)), "running": running(), "connected": target() is not None})
    if cmd in ("pause", "resume"):
        return out(call(cmd, 0))
    if cmd in ("first", "remove") and len(args) > 1 and args[1].isdigit():
        return out(call(cmd, args[1]))
    if cmd == "restart":
        return out(restart())
    print(__doc__)


if __name__ == "__main__":
    main()
