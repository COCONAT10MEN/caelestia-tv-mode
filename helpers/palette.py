#!/usr/bin/env python3
"""A dark Material 3 palette from a picture, for Caelestia TV OS, where the `caelestia`
command isn't there to make one ("Colours from the artwork").

  palette.py [PICTURE]     (or TV_ART in the environment: a file, or a link, which stays
                           out of the process list) prints {"mode", "colours": {name: hex}}
                           in the names of Caelestia's scheme.json

The picture's main colour gives the hue; each role then gets its Material tone (L* in
CIELAB is Material's tone), so text keeps its contrast on any picture. Only ffmpeg and
the standard library: it takes a moment on an old laptop, and TV mode keeps the result.
"""
import json
import math
import os
import subprocess
import sys
import urllib.request

W, H = 48, 27

# role: (which palette, tone), as Material's tonal spot scheme in the dark.
ROLES = {
    "primary": ("p", 80), "onPrimary": ("p", 20), "primaryContainer": ("p", 30), "onPrimaryContainer": ("p", 90),
    "inversePrimary": ("p", 40), "surfaceTint": ("p", 80),
    "secondary": ("s", 80), "onSecondary": ("s", 20), "secondaryContainer": ("s", 30), "onSecondaryContainer": ("s", 90),
    "tertiary": ("t", 80), "onTertiary": ("t", 20), "tertiaryContainer": ("t", 30), "onTertiaryContainer": ("t", 90),
    "error": ("e", 80), "onError": ("e", 20), "errorContainer": ("e", 30), "onErrorContainer": ("e", 90),
    "background": ("n", 6), "onBackground": ("n", 90), "surface": ("n", 6), "onSurface": ("n", 90),
    "surfaceDim": ("n", 6), "surfaceBright": ("n", 24), "surfaceContainerLowest": ("n", 4), "surfaceContainerLow": ("n", 10),
    "surfaceContainer": ("n", 12), "surfaceContainerHigh": ("n", 17), "surfaceContainerHighest": ("n", 22),
    "inverseSurface": ("n", 90), "inverseOnSurface": ("n", 20),
    "surfaceVariant": ("v", 30), "onSurfaceVariant": ("v", 80), "outline": ("v", 60), "outlineVariant": ("v", 30),
    "shadow": ("n", 0), "scrim": ("n", 0),
}


def linear(c):
    c /= 255
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


LINEAR = [linear(i) for i in range(256)]


def to_lab(r, g, b):
    r, g, b = LINEAR[r], LINEAR[g], LINEAR[b]
    xyz = ((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047, 0.2126 * r + 0.7152 * g + 0.0722 * b, (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883)
    x, y, z = (v ** (1 / 3) if v > 0.008856 else 7.787 * v + 16 / 116 for v in xyz)
    return 116 * y - 16, 500 * (x - y), 200 * (y - z)


def to_rgb(tone, hue, chroma):
    """The colour as 0..1 channels, or None when no screen can show it."""
    fy = (tone + 16) / 116
    fx = fy + chroma * math.cos(hue) / 500
    fz = fy - chroma * math.sin(hue) / 200
    x, y, z = (v ** 3 if v ** 3 > 0.008856 else (v - 16 / 116) / 7.787 for v in (fx, fy, fz))
    x, z = x * 0.95047, z * 1.08883
    out = (3.2406 * x - 1.5372 * y - 0.4986 * z, -0.9689 * x + 1.8758 * y + 0.0415 * z, 0.0557 * x - 0.2040 * y + 1.0570 * z)
    if min(out) < -0.002 or max(out) > 1.002:
        return None
    return [min(1, max(0, 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055)) for c in out]


def colour(tone, hue, chroma):
    """hex; the tone always holds, the chroma gives way when it can't be shown."""
    if tone <= 0:
        return "000000"
    while True:
        rgb = to_rgb(tone, hue, chroma)
        if rgb or chroma <= 0:
            return "%02x%02x%02x" % tuple(round(c * 255) for c in rgb or [tone / 100] * 3)
        chroma = max(0, chroma - 2)


def pixels(source):
    data = None
    if source.startswith(("http://", "https://")):
        with urllib.request.urlopen(source, timeout=10) as r:
            data = r.read(32 << 20)
    r = subprocess.run(["ffmpeg", "-v", "error", "-i", "file:" + source if data is None else "pipe:0", "-frames:v", "1",
                        "-vf", f"scale={W}:{H}:flags=area", "-f", "rawvideo", "-pix_fmt", "rgb24", "pipe:1"],
                       input=data or b"", capture_output=True, timeout=30)
    if len(r.stdout) < W * H * 3:
        raise ValueError(r.stderr.decode(errors="replace").strip()[-200:] or "no picture")
    return [tuple(r.stdout[i:i + 3]) for i in range(0, W * H * 3, 3)]


def seed(px):
    """(hue, how colourful 0..1) of the picture's main colour: the hue most of its
    colourful pixels are near, washed-out and near-black ones counting little."""
    bins = [[0.0, 0.0, 0.0] for _ in range(36)]
    for p in px:
        tone, a, b = to_lab(*p)
        chroma = math.hypot(a, b)
        if chroma < 6 or tone < 8 or tone > 97:
            continue
        w = min(chroma, 60)
        i = int(math.degrees(math.atan2(b, a)) % 360 // 10) % 36
        bins[i][0] += w
        bins[i][1] += a * w
        bins[i][2] += b * w
    score = [bins[i - 1][0] * 0.6 + bins[i][0] + bins[(i + 1) % 36][0] * 0.6 for i in range(36)]
    i = max(range(36), key=score.__getitem__)
    # Hardly any colour (a black and white cover): TV mode's own blue, greyer.
    if score[i] < 0.6 * len(px):
        return math.radians(285), 0.25
    near = [bins[(i + d) % 36] for d in (-1, 0, 1)]
    return math.atan2(sum(n[2] for n in near), sum(n[1] for n in near)), 1.0


def palette(px):
    hue, k = seed(px)
    kinds = {"p": (hue, 38 * k), "s": (hue, 14 * k), "t": (hue + math.radians(60), 24 * k),
             "n": (hue, 4 * k), "v": (hue, 7 * k), "e": (math.radians(35), 60)}
    return {name: colour(tone, *kinds[kind]) for name, (kind, tone) in ROLES.items()}


def main():
    source = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("TV_ART", "")
    try:
        print(json.dumps({"mode": "dark", "colours": palette(pixels(source))}))
    except (OSError, ValueError, subprocess.SubprocessError) as e:
        print(f"palette: {e}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
