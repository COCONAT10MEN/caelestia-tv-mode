#!/usr/bin/env python3
"""Makes TV mode's own sound effects (app/assets/sounds/*.wav), in the style of
Caelestia's: short, soft sine tones with a quick attack and a fast fade, around E5.
The rest (move, select, back, the notification chime) are Caelestia's own, played
from the installed shell. Run again after changing a sound: python3 tools/make-sounds.py
"""
import os
import struct
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "app", "assets", "sounds")


def note(f0, f1, dur, peak=0.5, attack=0.004, harmonic=0.18):
    """A tone gliding from f0 to f1 Hz, with a little second harmonic for warmth."""
    n = int(SR * dur)
    t = np.arange(n) / SR
    f = np.linspace(f0, f1, n)
    phase = 2 * np.pi * np.cumsum(f) / SR
    x = np.sin(phase) + harmonic * np.sin(2 * phase)
    env = np.minimum(1, t / attack) * np.exp(-t / (dur / 4.5))
    return peak * x * env / (1 + harmonic)


def seq(*parts, gap=0.0):
    out = []
    for p in parts:
        out.append(p)
        out.append(np.zeros(int(SR * gap)))
    return np.concatenate(out[:-1])


def mix(total, *parts):
    """Notes laid over each other: (start in seconds, tone)."""
    out = np.zeros(int(SR * total))
    for start, x in parts:
        i = int(SR * start)
        out[i:i + len(x)] += x[: len(out) - i]
    return out


def write(name, x):
    # The last few ms fade to silence, so the end doesn't click.
    k = int(SR * 0.006)
    x = x.copy()
    x[-k:] *= np.linspace(1, 0, k)
    x = np.concatenate([x, np.zeros(int(SR * 0.01))])
    x = np.clip(x, -1, 1)
    with wave.open(os.path.join(OUT, name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in x))


E5, G5, B5, E6, B4 = 659.3, 784.0, 987.8, 1318.5, 493.9
GS5 = 830.6
SOUNDS = {
    # LB / RB, LT / RT: a soft upward pop.
    "tab.wav": note(880, 1320, 0.07, peak=0.42),
    # Your menu (and pages) opening: two quick notes up.
    "open.wav": seq(note(E5, E5, 0.07, peak=0.4), note(B5, B5, 0.11, peak=0.4)),
    # A volume step: a short blip.
    "volume.wav": note(E6, E6, 0.045, peak=0.35, harmonic=0.08),
    # A warning ("press again ..."): two notes down.
    "warn.wav": seq(note(B5, B5, 0.09, peak=0.42), note(E5, E5, 0.16, peak=0.42), gap=0.02),
    # TV mode starting (with the logo): E major rising, each note left ringing.
    "boot.wav": mix(1.25, (0.0, note(E5 / 2, E5 / 2, 1.1, peak=0.22, attack=0.02)), (0.0, note(E5, E5, 1.0, peak=0.24, attack=0.01)),
                    (0.11, note(GS5, GS5, 0.95, peak=0.22, attack=0.01)), (0.22, note(B5, B5, 0.9, peak=0.22, attack=0.01)),
                    (0.33, note(E6, E6, 0.9, peak=0.2, attack=0.01))),
    # TV mode closing: the same notes falling, shorter (it fits the fade-out).
    "shutdown.wav": mix(0.6, (0.0, note(E6, E6, 0.4, peak=0.2)), (0.08, note(B5, B5, 0.4, peak=0.22)),
                        (0.16, note(GS5, GS5, 0.4, peak=0.22)), (0.24, note(E5, E5, 0.36, peak=0.26))),
    # A profile picked: a bright chord that opens up.
    "profile.wav": mix(0.5, (0.0, note(B5, B5, 0.45, peak=0.24)), (0.0, note(E5, E5, 0.45, peak=0.24)),
                       (0.07, note(E6, E6, 0.42, peak=0.24)), (0.07, note(GS5, GS5, 0.42, peak=0.2))),
    # Something went wrong: two low notes.
    "error.wav": seq(note(B4, B4, 0.08, peak=0.45, harmonic=0.35), note(B4 * 0.84, B4 * 0.84, 0.16, peak=0.45, harmonic=0.35), gap=0.03),
}

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, x in SOUNDS.items():
        write(name, x)
        print(name, f"{len(x) / SR:.2f}s")
