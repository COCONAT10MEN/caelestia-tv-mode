#!/usr/bin/env python3
"""helpers/sources.py fetch: whole, going on after a pause, a server that can't, a cut line."""
import http.server
import os
import sys
import tempfile
import threading

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "helpers"))
import sources

DATA = os.urandom(3_500_000)


class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        start = int(self.headers["Range"][6:-1]) if self.headers["Range"] and self.path != "/norange" else 0
        if start >= len(DATA):
            self.send_response(416)
            self.send_header("Content-Range", f"bytes */{len(DATA)}")
            return self.end_headers()
        self.send_response(206 if start else 200)
        self.send_header("Content-Length", str(len(DATA) - start))
        self.end_headers()
        self.wfile.write(DATA[start:start + 1000] if self.path == "/cut" else DATA[start:])

    def log_message(self, *_):
        pass


srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
base = f"http://127.0.0.1:{srv.server_port}"
f = os.path.join(tempfile.mkdtemp(), "x")


def get(path, had, resume):
    open(f, "wb").write(had)
    seen = []
    sources.fetch(base + path, f, {}, lambda *a: seen.append(a), resume)
    assert open(f, "rb").read() == DATA, path
    return seen


get("/", b"", False)
get("/", b"old junk", False)
assert get("/", DATA[:2_000_000], True)[0][1] > 2_000_000
get("/norange", DATA[:2_000_000], True)
get("/", DATA, True)
try:
    get("/cut", b"", False)
    raise SystemExit("a cut download counted as done")
except OSError:
    pass
print("ok")
