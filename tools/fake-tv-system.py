#!/usr/bin/env python3
"""A stand-in for `caelestia-tv-system` (Caelestia TV OS's helper) with made-up answers, to
try the setup, install, update and system pages on any PC. Nothing on it is changed.

  TV_OS=1 TV_SYSTEM_HELPER=$PWD/tools/fake-tv-system.py bin/tv-mode open

What it was told is kept in $TV_FAKE_STATE (default: a file in the runtime folder; delete it to
start over), and every call is logged in <that>.log. TV_FAKE sets the scene, with commas:
  live         the live USB               setup       the first setup is done
  wired        a cable is plugged in      update      an update is ready
  rolledback   the last one was put back  nodisk      nothing to install on
  failinstall  failupdate  offline        things go wrong
  slow         long jobs take real time
"""

import json
import os
import sys
import time

STATE = os.environ.get("TV_FAKE_STATE") or os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "fake-tv-system.json")
SCENE = set(filter(None, os.environ.get("TV_FAKE", "").split(",")))
VERSION, NEXT = "4.0.0", "4.0.1"

DEFAULTS = {
    "setupDone": "setup" in SCENE, "hostname": "caelestia-tv", "wifi": True, "ssid": "", "saved": ["Upstairs"],
    "bt": True, "paired": ["E4:17:D8:00:00:01"], "btConnected": [], "mode": [1366, 768, 60.0], "sink": 47,
    "zone": "UTC", "ntp": True, "locale": "en_US", "keyboard": "us", "applied": False, "acked": False, "admin": "",
}
NETWORKS = [("Home Wi-Fi", 88, True), ("Upstairs", 63, True), ("Cafe Guest", 41, False), ("Neighbour 5G", 18, True), ("Home Wi-Fi", 35, True)]
DEVICES = [
    ("E4:17:D8:00:00:01", "8BitDo Pro 2", "controller"), ("0C:35:26:00:00:02", "Xbox Wireless Controller", "controller"),
    ("AC:80:0A:00:00:03", "WH-1000XM4", "audio"), ("5C:C1:D7:00:00:04", "TV remote", "remote"),
]
MODES = [[1366, 768, 60.0], [1280, 720, 60.0], [1024, 768, 60.0], [800, 600, 60.32]]
SINKS = [(47, "Laptop speakers", "speakers"), (52, "LG TV", "hdmi")]
ZONES = """Africa/Cairo Africa/Casablanca Africa/Johannesburg Africa/Lagos Africa/Nairobi Africa/Tunis
America/Argentina/Buenos_Aires America/Bogota America/Chicago America/Denver America/Los_Angeles America/Mexico_City
America/New_York America/Sao_Paulo America/Toronto Antarctica/Vostok Asia/Amman Asia/Baghdad Asia/Beirut Asia/Dubai
Asia/Jakarta Asia/Karachi Asia/Kolkata Asia/Kuwait Asia/Riyadh Asia/Seoul Asia/Shanghai Asia/Singapore Asia/Tokyo
Atlantic/Azores Atlantic/Reykjavik Australia/Melbourne Australia/Perth Australia/Sydney Europe/Amsterdam Europe/Berlin
Europe/Istanbul Europe/London Europe/Madrid Europe/Moscow Europe/Paris Europe/Rome Indian/Maldives Pacific/Auckland
Pacific/Honolulu UTC""".split()


def say(**o):
    print(json.dumps(o, ensure_ascii=False), flush=True)


def finish(error=None, **o):
    say(done=True, ok=error is None, error=error, **o)
    sys.exit(0 if error is None else 1)


def load():
    try:
        with open(STATE, encoding="utf-8") as f:
            return {**DEFAULTS, **json.load(f)}
    except (OSError, ValueError):
        return dict(DEFAULTS)


def save(s, **changes):
    s.update(changes)
    with open(STATE, "w", encoding="utf-8") as f:
        json.dump(s, f)


def steps(stages, fail=None):
    n = 20
    for i in range(n):
        say(progress=round(i / n, 3), stage=stages[i * len(stages) // n])
        time.sleep(1.0 if "slow" in SCENE else 0.05)
        if fail and i == n * 2 // 3:
            finish(fail)


def main(a):
    s = load()
    with open(STATE + ".log", "a", encoding="utf-8") as f:
        f.write(" ".join(a) + "\n")
    two = " ".join(a[:2])
    arg = a[2] if len(a) > 2 else ""

    if a[:1] == ["info"]:
        finish(os="Caelestia TV", version=VERSION, snapshot="2026-12-20", live="live" in SCENE, installed="live" not in SCENE,
               hostname=s["hostname"], setupDone=s["setupDone"], adminPassword=bool(s["admin"]), cpu="Intel Core i3-3110M", gpu="Intel HD Graphics 4000", ram="4 GB")
    if two in ("setup done", "setup reset"):
        save(s, setupDone=a[1] == "done")
        finish()

    if two == "wifi state":
        finish(enabled=s["wifi"], connected=bool(s["ssid"]), ssid=s["ssid"], signal=88 if s["ssid"] else 0)
    if two == "wifi list":
        time.sleep(0.2)
        finish(networks=[{"ssid": n, "signal": q, "secure": sec, "connected": n == s["ssid"] and q > 40, "saved": n in s["saved"]} for n, q, sec in NETWORKS])
    if two == "wifi connect":
        password = sys.stdin.readline().rstrip("\n")
        time.sleep(0.2)
        net = next((n for n in NETWORKS if n[0] == arg), None)
        if not net:
            finish("That network isn't in range any more.")
        if net[2] and arg not in s["saved"] and len(password) < 8:
            finish("The password isn't right.")
        save(s, ssid=arg, saved=sorted(set(s["saved"]) | {arg}))
        finish(ssid=arg)
    if two == "wifi forget":
        save(s, saved=[x for x in s["saved"] if x != arg], ssid="" if s["ssid"] == arg else s["ssid"])
        finish()
    if two == "wifi enable":
        save(s, wifi=arg == "on", ssid=s["ssid"] if arg == "on" else "")
        finish()
    if two == "ethernet state":
        finish(connected="wired" in SCENE, device="enp0s1")

    def device(d):
        return {"mac": d[0], "name": d[1], "kind": d[2], "paired": d[0] in s["paired"], "connected": d[0] in s["btConnected"]}

    if two == "bt state":
        finish(enabled=s["bt"], available=True)
    if two == "bt enable":
        save(s, bt=arg == "on")
        finish(enabled=s["bt"], available=True)
    if two == "bt scan":
        for d in DEVICES:
            time.sleep(0.05)
            say(device=device(d))
        finish(devices=[device(d) for d in DEVICES])
    if two in ("bt pair", "bt connect"):
        save(s, paired=sorted(set(s["paired"]) | {arg}), btConnected=sorted(set(s["btConnected"]) | {arg}))
        finish()
    if two == "bt remove":
        save(s, paired=[x for x in s["paired"] if x != arg], btConnected=[x for x in s["btConnected"] if x != arg])
        finish()

    if two == "display list":
        w, h, hz = s["mode"]
        finish(outputs=[{"name": "eDP-1", "connected": True, "current": {"w": w, "h": h, "hz": hz}, "modes": [{"w": m[0], "h": m[1], "hz": m[2]} for m in MODES], "scale": 1}])
    if two == "display set":
        size, hz = a[3].split("@")
        w, h = size.split("x")
        if [int(w), int(h), float(hz)] not in MODES:
            finish("This screen can't show that.")
        save(s, mode=[int(w), int(h), float(hz)])
        finish()
    if two == "sound outputs":
        finish(outputs=[{"id": i, "name": n, "kind": k, "default": i == s["sink"]} for i, n, k in SINKS])
    if two == "sound set":
        save(s, sink=int(arg))
        finish()

    if two == "time zones":
        finish(zones=ZONES, current=s["zone"], ntp=s["ntp"])
    if two == "time set-zone":
        if arg not in ZONES:
            finish("There's no such time zone.")
        save(s, zone=arg)
        finish()
    if two == "time ntp":
        save(s, ntp=arg == "on")
        finish()
    if two in ("locale set", "keyboard set", "hostname set"):
        save(s, **{a[0]: arg})
        finish()
    if a[:1] == ["power"] and len(a) == 2 and a[1] in ("off", "reboot", "suspend"):
        finish()

    if two == "update check":
        if "offline" in SCENE:
            finish("Couldn't reach the update server. Is this TV online?")
        new = "update" in SCENE and not s["applied"]
        finish(available=new, current=VERSION, latest=NEXT if new else VERSION, downloadMB=184 if new else 0, system=new,
               notes="- Videos start faster on older laptops\n- The Wi-Fi list shows saved networks first\n- Fixes the clock after sleep" if new else "")
    if two == "update apply":
        steps(["Saving a copy to go back to", "Downloading", "Downloading", "Installing", "Finishing"],
              "The download stopped half-way." if "failupdate" in SCENE else None)
        save(s, applied=True)
        finish(needsRestart=True)
    if two == "update status":
        back = "rolledback" in SCENE and not s["acked"]
        finish(pending=s["applied"], rolledBack=back, **({"from": VERSION, "to": NEXT} if back else {"from": "", "to": ""}))
    if two == "update ack":
        save(s, acked=True)
        finish()
    if a[:1] == ["boot-ok"]:
        finish()

    if two == "install disks":
        finish(disks=[] if "nodisk" in SCENE else [
            {"path": "/dev/sdb", "model": "SanDisk Ultra", "sizeGB": 128, "removable": True, "isBootMedium": False},
            {"path": "/dev/sda", "model": "WDC WD5000LPVX", "sizeGB": 500, "removable": False, "isBootMedium": False}])
    if two == "install run":
        if a[3:] != ["--confirm", arg]:
            finish("The disk wasn't confirmed.")
        steps(["Preparing the disk", "Copying Caelestia TV", "Copying Caelestia TV", "Making it start by itself", "Finishing"],
              "The disk stopped answering." if "failinstall" in SCENE else None)
        finish(needsRestart=True)

    if two in ("admin-password set", "admin-password clear"):
        given = sys.stdin.read().removesuffix("\n").split("\n")
        setting = a[1] == "set"
        current = given[0] if len(given) == (2 if setting else 1) else ""
        if s["admin"] and current != s["admin"]:
            finish("That isn't the current admin password" if current else "Enter the current admin password")
        if setting and len(given[-1]) < 4:
            finish("Use at least 4 characters")
        save(s, admin=given[-1] if setting else "")
        finish()
    if a == ["terminal"]:
        finish()
    if a == ["logs"]:
        finish(lines=[f"Dec 26 16:{i // 60:02}:{i % 60:02} caelestia-tv systemd[1]: Line {i} of the journal" for i in range(200)])
    finish("unknown command")


if __name__ == "__main__":
    main(sys.argv[1:])
