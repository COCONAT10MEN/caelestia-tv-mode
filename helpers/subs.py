#!/usr/bin/env python3
"""Makes any subtitle file playable in TV mode's player (mpv).

  subs.py prepare FILE CACHE_DIR    -> prints {"path": ..., "note": ...} or {"error": ...}

mpv (through FFmpeg) already reads most formats as they are: SRT, ASS/SSA, WebVTT,
MicroDVD and SubViewer .sub, VobSub .idx/.sub, Blu-ray .sup, SAMI .smi, RealText,
MPL2, JACOsub, PJS, STL, LRC, SCC ... Those are passed straight through. The rest are
converted to SRT here: TTML / DFXP / XML (Netflix, Disney+, Amazon), YouTube's SBV,
srv1/srv2/srv3 and json3, USF, MPEG-4 timed text (.ttxt), and plain "[00:01:02]" text.
Zipped or gzipped subtitles are unpacked first.
"""

import gzip
import hashlib
import html
import json
import os
import re
import shutil
import subprocess
import sys
import zipfile
import xml.etree.ElementTree as ET

NATIVE = {"srt", "ass", "ssa", "vtt", "webvtt", "sub", "idx", "sup", "smi", "sami", "rt", "mpl",
          "mpl2", "jss", "js", "pjs", "stl", "lrc", "scc", "aqt", "txt", "mks", "ttxt_native"}
CONVERT = {"ttml", "dfxp", "xml", "sbv", "srv1", "srv2", "srv3", "json3", "json", "usf", "ttxt",
           "ytt", "ass2", "smil"}
SUB_EXTS = sorted(NATIVE | CONVERT | {"zip", "gz"})


def out(**kw):
    print(json.dumps(kw), flush=True)


def ts(sec):
    sec = max(0.0, sec)
    ms = int(round(sec * 1000))
    h, ms = divmod(ms, 3600000)
    m, ms = divmod(ms, 60000)
    s, ms = divmod(ms, 1000)
    return f"{h:02d}:{m:02d}:{s:02d},{ms:03d}"


def write_srt(cues, path):
    cues = [c for c in cues if c[2].strip()]
    cues.sort(key=lambda c: c[0])
    with open(path, "w", encoding="utf-8") as f:
        for i, (a, b, text) in enumerate(cues, 1):
            if b <= a:
                b = a + 2
            f.write(f"{i}\n{ts(a)} --> {ts(b)}\n{text.strip()}\n\n")
    return len(cues)


def read_text(path):
    raw = open(path, "rb").read()
    for bom, enc in ((b"\xef\xbb\xbf", "utf-8"), (b"\xff\xfe", "utf-16-le"), (b"\xfe\xff", "utf-16-be")):
        if raw.startswith(bom):
            return raw[len(bom):].decode(enc, "replace")
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:
        pass
    # A guess needs some text to go on; short files are most likely Western.
    if len(raw) > 2000:
        try:
            import charset_normalizer  # optional
            best = charset_normalizer.from_bytes(raw).best()
            if best:
                return str(best)
        except Exception:
            pass
    for enc in ("cp1252", "cp1256", "cp1251", "latin-1"):
        try:
            return raw.decode(enc)
        except UnicodeDecodeError:
            continue
    return raw.decode("latin-1", "replace")


# ------------------------------------------------------------------ time formats

def clock(value, frame_rate=30.0, tick_rate=10000000.0):
    """TTML / XML times: 00:01:02.345, 00:01:02:12 (frames), 62.3s, 62300ms, 1234t."""
    v = (value or "").strip()
    if not v:
        return None
    m = re.fullmatch(r"([\d.]+)(h|m|s|ms|f|t)", v)
    if m:
        n, unit = float(m.group(1)), m.group(2)
        return {"h": n * 3600, "m": n * 60, "s": n, "ms": n / 1000, "f": n / frame_rate, "t": n / tick_rate}[unit]
    parts = v.split(":")
    try:
        if len(parts) == 4:
            h, mi, s, fr = parts
            return int(h) * 3600 + int(mi) * 60 + float(s) + float(fr) / frame_rate
        if len(parts) == 3:
            h, mi, s = parts
            return int(h) * 3600 + int(mi) * 60 + float(s.replace(",", "."))
        if len(parts) == 2:
            mi, s = parts
            return int(mi) * 60 + float(s.replace(",", "."))
        return float(v)
    except ValueError:
        return None


def local(tag):
    return tag.rsplit("}", 1)[-1].lower()


def node_text(el):
    """Text of an XML cue with <br/> as new lines and spans flattened."""
    parts = []

    def walk(e):
        if local(e.tag) == "br":
            parts.append("\n")
        if e.text:
            parts.append(e.text)
        for c in e:
            walk(c)
            if c.tail:
                parts.append(c.tail)
    walk(el)
    text = "".join(parts)
    text = re.sub(r"[ \t]*\n[ \t]*", "\n", text)
    return html.unescape(re.sub(r"[ \t]+", " ", text)).strip()


# ------------------------------------------------------------------ converters

def from_ttml(text):
    root = ET.fromstring(text.encode("utf-8") if isinstance(text, str) else text)
    attrs = {local(k): v for k, v in root.attrib.items()}
    fr = float(attrs.get("framerate", 30) or 30)
    mult = attrs.get("frameratemultiplier", "")
    if mult:
        try:
            a, b = mult.split()
            fr = fr * float(a) / float(b)
        except ValueError:
            pass
    tr = float(attrs["tickrate"]) if attrs.get("tickrate") else 10000000.0
    cues = []
    for el in root.iter():
        if local(el.tag) != "p":
            continue
        a = {local(k): v for k, v in el.attrib.items()}
        start = clock(a.get("begin"), fr, tr)
        end = clock(a.get("end"), fr, tr)
        if end is None and start is not None and a.get("dur"):
            d = clock(a.get("dur"), fr, tr)
            end = start + d if d is not None else None
        if start is None:
            continue
        cues.append((start, end if end is not None else start + 3, node_text(el)))
    return cues


def from_sbv(text):
    cues = []
    for block in re.split(r"\n\s*\n", text.replace("\r", "")):
        lines = block.strip().split("\n")
        if not lines or "," not in lines[0]:
            continue
        a, _, b = lines[0].partition(",")
        s, e = clock(a), clock(b)
        if s is None or e is None:
            continue
        cues.append((s, e, "\n".join(lines[1:])))
    return cues


def from_youtube_xml(text):
    root = ET.fromstring(text.encode("utf-8"))
    cues = []
    for el in root.iter():
        tag = local(el.tag)
        a = el.attrib
        if tag == "text" and "start" in a:  # srv1
            s = float(a["start"])
            cues.append((s, s + float(a.get("dur", 3)), node_text(el)))
        elif tag == "p" and "t" in a:  # srv3 (milliseconds)
            s = int(a["t"]) / 1000
            cues.append((s, s + int(a.get("d", 3000)) / 1000, node_text(el)))
    return cues


def from_json3(text):
    j = json.loads(text)
    cues = []
    for ev in j.get("events", []):
        segs = ev.get("segs")
        if not segs or "tStartMs" not in ev:
            continue
        s = ev["tStartMs"] / 1000
        line = "".join(x.get("utf8", "") for x in segs).strip()
        if line:
            cues.append((s, s + ev.get("dDurationMs", 3000) / 1000, line))
    return cues


def from_usf(text):
    root = ET.fromstring(text.encode("utf-8"))
    cues = []
    for el in root.iter():
        if local(el.tag) == "subtitle":
            s, e = clock(el.get("start")), clock(el.get("stop"))
            if s is not None:
                cues.append((s, e if e is not None else s + 3, node_text(el)))
    return cues


def from_ttxt(text):
    root = ET.fromstring(text.encode("utf-8"))
    samples = [(clock(el.get("sampleTime")), node_text(el)) for el in root.iter() if local(el.tag) == "textsample"]
    samples = [s for s in samples if s[0] is not None]
    cues = []
    for i, (s, t) in enumerate(samples):
        e = samples[i + 1][0] if i + 1 < len(samples) else s + 3
        cues.append((s, e, t))
    return cues


def from_bracket_text(text):
    """Plain transcripts: "[00:01:02] line" or "00:01:02 line"."""
    rows = []
    for line in text.splitlines():
        m = re.match(r"\s*\[?(\d{1,2}:\d{2}(?::\d{2})?(?:[.,]\d+)?)\]?\s*[-:]?\s*(.+)", line)
        if m:
            t = clock(m.group(1))
            if t is not None:
                rows.append((t, m.group(2)))
    cues = []
    for i, (s, t) in enumerate(rows):
        e = rows[i + 1][0] if i + 1 < len(rows) else s + 4
        cues.append((s, min(e, s + 8), t))
    return cues


def convert(path, text, ext):
    head = text.lstrip()[:400].lower()
    if ext in ("json3", "json") or head.startswith("{"):
        return from_json3(text)
    if ext == "sbv" or re.match(r"\d+:\d{2}:\d{2}\.\d{3},\d+:\d{2}:\d{2}\.\d{3}", head):
        return from_sbv(text)
    if head.startswith("<") or ext in ("ttml", "dfxp", "xml", "srv1", "srv2", "srv3", "usf", "ttxt", "ytt", "smil"):
        if "<tt" in head or ext in ("ttml", "dfxp"):
            return from_ttml(text)
        if "<timedtext" in head or "<transcript" in head or ext.startswith("srv"):
            return from_youtube_xml(text)
        if "<usfsubtitles" in head or ext == "usf":
            return from_usf(text)
        if "<textstream" in head or ext == "ttxt":
            return from_ttxt(text)
        # Unknown XML: try TTML-style <p begin= end=>, then YouTube-style.
        cues = from_ttml(text)
        return cues or from_youtube_xml(text)
    return from_bracket_text(text)


# ------------------------------------------------------------------ main

def unpack(path, cache):
    """A zip or .gz holding subtitles: the first (or only) subtitle file inside."""
    low = path.lower()
    if low.endswith(".gz"):
        dest = os.path.join(cache, os.path.basename(path)[:-3])
        with gzip.open(path, "rb") as a, open(dest, "wb") as b:
            shutil.copyfileobj(a, b)
        return dest
    with zipfile.ZipFile(path) as z:
        names = [n for n in z.namelist() if not n.endswith("/") and n.rsplit(".", 1)[-1].lower() in (NATIVE | CONVERT)]
        if not names:
            raise ValueError("no subtitles inside")
        names.sort(key=lambda n: (n.rsplit(".", 1)[-1].lower() not in ("srt", "ass", "ssa", "vtt"), n))
        name = names[0]
        dest = os.path.join(cache, os.path.basename(name))
        with z.open(name) as a, open(dest, "wb") as b:
            shutil.copyfileobj(a, b)
        # VobSub: its .idx and .sub go together.
        if name.lower().endswith(".idx"):
            other = name[:-4] + ".sub"
            if other in z.namelist():
                with z.open(other) as a, open(dest[:-4] + ".sub", "wb") as b:
                    shutil.copyfileobj(a, b)
        return dest


def prepare(path, cache):
    if not os.path.isfile(path):
        return out(error="missing")
    os.makedirs(cache, exist_ok=True)
    key = hashlib.sha1((os.path.abspath(path) + str(os.path.getmtime(path))).encode()).hexdigest()[:12]
    work = os.path.join(cache, key)
    os.makedirs(work, exist_ok=True)
    try:
        ext = path.rsplit(".", 1)[-1].lower() if "." in os.path.basename(path) else ""
        if ext in ("zip", "gz"):
            path = unpack(path, work)
            ext = path.rsplit(".", 1)[-1].lower()
        binary = ext in ("sup", "idx", "mks") or (ext == "sub" and os.path.exists(path[:-4] + ".idx"))
        if binary:
            return out(path=path, note="as is")
        # Formats mpv reads itself (it also works out the text encoding).
        if ext in NATIVE and ext != "txt":
            return out(path=path, note="as is")
        text = read_text(path)
        cues = []
        try:
            cues = convert(path, text, ext)
        except Exception:
            cues = []
        if cues:
            dest = os.path.join(work, os.path.splitext(os.path.basename(path))[0] + ".srt")
            n = write_srt(cues, dest)
            return out(path=dest, note=f"converted ({n} lines)")
        # Last try: FFmpeg knows a few more.
        dest = os.path.join(work, "ffmpeg.srt")
        if shutil.which("ffmpeg") and subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, dest],
                                                     capture_output=True, timeout=60).returncode == 0 \
                and os.path.getsize(dest) > 0:
            return out(path=dest, note="converted with ffmpeg")
        # Let mpv have a go anyway (it may still know it).
        return out(path=path, note="as is")
    except Exception as e:
        return out(error=str(e)[:200])


def main():
    a = sys.argv[1:]
    if len(a) == 3 and a[0] == "prepare":
        prepare(a[1], a[2])
        return 0
    if a == ["exts"]:
        print(json.dumps(SUB_EXTS))
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
