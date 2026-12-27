#!/usr/bin/env python3
"""The programs TV mode's features need: which are missing, and installing them.

    needs.py check     -> {"missing": [PACKAGE, ...], "can": whether install works here}
    needs.py install   installs all that is missing (the system asks for the password)
                       -> the same, and "error": "" | "declined" | "failed" | "busy"
    needs.py test      a self-check (installs nothing)

However TV mode got here (the zip, a link in Caelestia's Settings, an update), nothing
else installs these, so it asks for them itself the first time it opens.
"""

import ctypes.util
import glob
import importlib.util
import json
import os
import shutil
import subprocess
import sys

BUSY = "/var/lib/pacman/db.lck"
HAS = {
    "sdl3": lambda: ctypes.util.find_library("SDL3"),
    "python-gobject": lambda: importlib.util.find_spec("gi"),
    "mpv": lambda: shutil.which("mpv"),
    # The player is compiled here (player/CMakeLists.txt).
    "mpvqt": lambda: glob.glob("/usr/lib*/cmake/MpvQt") + glob.glob("/usr/lib/*/cmake/MpvQt"),
    "extra-cmake-modules": lambda: os.path.isdir("/usr/share/ECM"),
    "cmake": lambda: shutil.which("cmake"),
    "ninja": lambda: shutil.which("ninja"),
    "gcc": lambda: shutil.which("c++"),
    "ffmpeg": lambda: shutil.which("ffmpeg") and shutil.which("ffprobe"),
    "ffmpegthumbnailer": lambda: shutil.which("ffmpegthumbnailer"),
    "yt-dlp": lambda: shutil.which("yt-dlp"),
    "chromaprint": lambda: shutil.which("fpcalc"),
}


def missing():
    return [name for name, has in HAS.items() if not has()]


def can():
    # shortcut: Arch's names and pacman only (what Caelestia KDE runs on); add others when it runs elsewhere.
    return bool(shutil.which("pacman") and shutil.which("pkexec"))


def install(names):
    if os.path.exists(BUSY):
        return "busy"
    # No -y: packages newer than the rest of the system could break it.
    r = subprocess.run(["pkexec", "pacman", "-S", "--needed", "--noconfirm", *names], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    # (pkexec's own answers: 126 closed the password box, 127 not allowed)
    return "declined" if r.returncode in (126, 127) else "failed" if r.returncode or missing() else ""


def test():
    keep = dict(HAS)
    HAS.update({k: lambda: True for k in HAS})
    assert missing() == []
    HAS["chromaprint"] = lambda: None
    assert missing() == ["chromaprint"]
    HAS.update(keep)
    print("ok")


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "test":
        return test()
    if cmd not in ("check", "install"):
        print(__doc__)
        return
    error = install(missing()) if cmd == "install" and can() and missing() else ""
    print(json.dumps({"missing": missing(), "can": can(), "error": error}))


if __name__ == "__main__":
    main()
