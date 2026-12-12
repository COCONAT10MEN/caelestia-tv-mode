#!/usr/bin/env python3
"""Controller input for Caelestia TV Mode.

Reads every connected game controller through SDL3's gamepad API (via ctypes, so
nothing needs compiling) and prints one JSON object per line on stdout:

  {"e": "nav", "k": "up"}            D-pad / left stick, with key repeat while held
  {"e": "btn", "k": "accept"}        a button press (accept, back, options, details,
                                     x, view, prevTab, nextTab, prevPage, nextPage,
                                     search: pressing the right stick)
  {"e": "home", "k": "tap"|"hold"}   Home / PS button: a short press, or held for 0.8 s
  {"e": "home", "k": "down"|"up"}    raw Home state, for the hold-progress ring
  {"e": "pads", "count": 1, "name": "DualSense Wireless Controller",
   "type": "ps5", "battery": 82, "charging": false}

stdin, one JSON object per line (not with --watch):
  {"rumble": [low, high, ms]}        vibrate the controller used last (motors 0-65535)

Background events are on, so the controller keeps working while another window
(a game) has focus. The process exits when its parent does.

With --watch (the shell plugin, while TV mode is closed) it only listens, without
taking the controller from Steam (no HIDAPI), and also prints
  {"e": "added"}                     a controller turned on (not ones there at start,
                                     not Steam's virtual ones)
"""

import ctypes
import ctypes.util
import json
import os
import signal
import sys
import threading
import time

# --------------------------------------------------------------------------- SDL3

SDL_INIT_GAMEPAD = 0x00002000
SDL_EVENT_QUIT = 0x100
SDL_EVENT_GAMEPAD_AXIS_MOTION = 0x650
SDL_EVENT_GAMEPAD_BUTTON_DOWN = 0x651
SDL_EVENT_GAMEPAD_BUTTON_UP = 0x652
SDL_EVENT_GAMEPAD_ADDED = 0x653
SDL_EVENT_GAMEPAD_REMOVED = 0x654

# SDL_GamepadButton
SOUTH, EAST, WEST, NORTH, BACK, GUIDE, START = 0, 1, 2, 3, 4, 5, 6
LSTICK, RSTICK, LSHOULDER, RSHOULDER = 7, 8, 9, 10
DUP, DDOWN, DLEFT, DRIGHT = 11, 12, 13, 14
# SDL_GamepadAxis
LEFTX, LEFTY, RIGHTX, RIGHTY, LTRIGGER, RTRIGGER = 0, 1, 2, 3, 4, 5

# SDL_GamepadType -> a short name the UI uses for button glyphs
TYPES = {0: "unknown", 1: "standard", 2: "xbox", 3: "xbox", 4: "ps", 5: "ps", 6: "ps",
         7: "switch", 8: "switch", 9: "switch", 10: "switch"}

# SDL_PowerState
POWER_ON_BATTERY, POWER_NO_BATTERY, POWER_CHARGING, POWER_CHARGED = 1, 2, 3, 4


class Event(ctypes.Union):
    _fields_ = [("type", ctypes.c_uint32), ("padding", ctypes.c_uint8 * 128)]


def load_sdl():
    for name in ("SDL3", "libSDL3.so.0"):
        path = ctypes.util.find_library(name) if "." not in name else name
        if not path:
            continue
        try:
            return ctypes.CDLL(path)
        except OSError:
            pass
    return None


def emit(obj):
    try:
        sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        os._exit(0)


def die_with_parent():
    try:
        libc = ctypes.CDLL(ctypes.util.find_library("c"))
        libc.prctl(1, signal.SIGTERM)  # PR_SET_PDEATHSIG
    except Exception:
        pass


BUTTONS = {
    SOUTH: "accept", EAST: "back", WEST: "x", NORTH: "details",
    START: "options", BACK: "view",
    LSHOULDER: "prevTab", RSHOULDER: "nextTab",
    RSTICK: "search",
}
DPAD = {DUP: "up", DDOWN: "down", DLEFT: "left", DRIGHT: "right"}

REPEAT_DELAY = 0.40
REPEAT_RATE = 0.085
STICK_ON = 16000      # of 32767
STICK_OFF = 11000
TRIGGER_ON = 20000
HOME_HOLD = 0.8


def main():
    die_with_parent()
    sdl = load_sdl()
    if sdl is None:
        emit({"e": "error", "msg": "SDL3 is not installed"})
        # Stay alive quietly so the UI does not keep restarting us.
        signal.pause()
        return

    sdl.SDL_SetHint.argtypes = [ctypes.c_char_p, ctypes.c_char_p]
    sdl.SDL_SetHint(b"SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS", b"1")
    sdl.SDL_SetHint(b"SDL_NO_SIGNAL_HANDLERS", b"1")
    watch = "--watch" in sys.argv[1:]
    if watch:
        sdl.SDL_SetHint(b"SDL_JOYSTICK_HIDAPI", b"0")
    started = time.monotonic()
    sdl.SDL_Init.argtypes = [ctypes.c_uint32]
    sdl.SDL_Init.restype = ctypes.c_bool
    if not sdl.SDL_Init(SDL_INIT_GAMEPAD):
        sdl.SDL_GetError.restype = ctypes.c_char_p
        emit({"e": "error", "msg": (sdl.SDL_GetError() or b"").decode(errors="replace")})
        signal.pause()
        return

    sdl.SDL_OpenGamepad.argtypes = [ctypes.c_uint32]
    sdl.SDL_OpenGamepad.restype = ctypes.c_void_p
    sdl.SDL_CloseGamepad.argtypes = [ctypes.c_void_p]
    sdl.SDL_GetGamepadName.argtypes = [ctypes.c_void_p]
    sdl.SDL_GetGamepadName.restype = ctypes.c_char_p
    sdl.SDL_GetGamepadType.argtypes = [ctypes.c_void_p]
    sdl.SDL_GetGamepadType.restype = ctypes.c_int
    sdl.SDL_GetGamepadPowerInfo.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_int)]
    sdl.SDL_GetGamepadPowerInfo.restype = ctypes.c_int
    sdl.SDL_WaitEventTimeout.argtypes = [ctypes.POINTER(Event), ctypes.c_int32]
    sdl.SDL_WaitEventTimeout.restype = ctypes.c_bool
    sdl.SDL_RumbleGamepad.argtypes = [ctypes.c_void_p, ctypes.c_uint16, ctypes.c_uint16, ctypes.c_uint32]
    sdl.SDL_RumbleGamepad.restype = ctypes.c_bool
    for f in ("SDL_GetGamepadVendorForID", "SDL_GetGamepadProductForID"):
        getattr(sdl, f).argtypes = [ctypes.c_uint32]
        getattr(sdl, f).restype = ctypes.c_uint16

    pads = {}          # instance id -> SDL_Gamepad*
    order = []         # most recently used first
    held = {}          # direction -> (next repeat time)
    stick = {"x": 0, "y": 0}
    triggers = {"l": False, "r": False}
    home = {"down": None, "fired": False}
    last_report = {"v": None, "t": 0.0}

    def report(force=False):
        now = time.monotonic()
        if not force and now - last_report["t"] < 20:
            return
        info = {"e": "pads", "count": len(pads), "name": "", "type": "", "battery": -1, "charging": False}
        pid = next((p for p in order if p in pads), None)
        if pid is not None:
            gp = pads[pid]
            name = sdl.SDL_GetGamepadName(gp)
            info["name"] = name.decode(errors="replace") if name else ""
            info["type"] = TYPES.get(sdl.SDL_GetGamepadType(gp), "standard")
            pct = ctypes.c_int(-1)
            state = sdl.SDL_GetGamepadPowerInfo(gp, ctypes.byref(pct))
            if state in (POWER_ON_BATTERY, POWER_CHARGING, POWER_CHARGED):
                info["battery"] = pct.value if pct.value >= 0 else (100 if state == POWER_CHARGED else -1)
                info["charging"] = state in (POWER_CHARGING, POWER_CHARGED)
        last_report["t"] = now
        if force or info != last_report["v"]:
            last_report["v"] = info
            emit(info)

    def press(direction):
        emit({"e": "nav", "k": direction})
        held[direction] = time.monotonic() + REPEAT_DELAY

    def release(direction):
        held.pop(direction, None)

    def stick_dirs():
        x, y = stick["x"], stick["y"]
        dirs = set()
        for d, value, neg, pos in (("x", x, "left", "right"), ("y", y, "up", "down")):
            on = abs(value) > (STICK_OFF if (neg in stick_held or pos in stick_held) else STICK_ON)
            if on:
                dirs.add(neg if value < 0 else pos)
        # Only the dominant axis, so diagonals do not move two ways at once.
        if len(dirs) == 2:
            dirs = {("left" if x < 0 else "right")} if abs(x) > abs(y) else {("up" if y < 0 else "down")}
        return dirs

    def rumble_reader():
        # shortcut: rumbles from this thread while the main one reads events; SDL3 locks
        # its joysticks inside each call, and a pad closed meanwhile only loses one buzz.
        for line in sys.stdin:
            try:
                low, high, ms = (int(v) for v in json.loads(line)["rumble"])
            except (ValueError, KeyError, TypeError):
                continue
            pid = next((p for p in list(order) if p in pads), None)
            gp = pads.get(pid) if pid is not None else None
            if gp:
                sdl.SDL_RumbleGamepad(gp, max(0, min(65535, low)), max(0, min(65535, high)), max(0, min(2000, ms)))

    if not watch:
        threading.Thread(target=rumble_reader, daemon=True).start()

    stick_held = set()
    ev = Event()
    report(force=True)

    while True:
        now = time.monotonic()
        # Next deadline: a key repeat, or the Home hold.
        deadlines = list(held.values())
        if home["down"] is not None and not home["fired"]:
            deadlines.append(home["down"] + HOME_HOLD)
        timeout = 1000
        if deadlines:
            timeout = max(0, int((min(deadlines) - now) * 1000))
        got = sdl.SDL_WaitEventTimeout(ctypes.byref(ev), min(timeout, 1000))
        now = time.monotonic()

        if got:
            raw = bytes(ev.padding)
            etype = ev.type
            which = int.from_bytes(raw[16:20], "little")
            if etype == SDL_EVENT_QUIT:
                return
            if etype == SDL_EVENT_GAMEPAD_ADDED:
                # Steam's virtual controller (vendor 28de, product 11ff) is Steam starting.
                steam_virtual = sdl.SDL_GetGamepadVendorForID(which) == 0x28DE and sdl.SDL_GetGamepadProductForID(which) == 0x11FF
                if watch and now - started > 2 and not steam_virtual:
                    emit({"e": "added"})
                gp = sdl.SDL_OpenGamepad(which)
                if gp:
                    pads[which] = gp
                    order.insert(0, which)
                report(force=True)
            elif etype == SDL_EVENT_GAMEPAD_REMOVED:
                gp = pads.pop(which, None)
                if gp:
                    sdl.SDL_CloseGamepad(gp)
                held.clear()
                stick_held.clear()
                report(force=True)
            elif etype in (SDL_EVENT_GAMEPAD_BUTTON_DOWN, SDL_EVENT_GAMEPAD_BUTTON_UP):
                button = raw[20]
                down = etype == SDL_EVENT_GAMEPAD_BUTTON_DOWN
                if down and which in order and order[0] != which:
                    order.remove(which)
                    order.insert(0, which)
                    report(force=True)
                if button in DPAD:
                    (press if down else release)(DPAD[button])
                elif button == GUIDE:
                    if down:
                        home["down"], home["fired"] = now, False
                        emit({"e": "home", "k": "down"})
                    else:
                        if home["down"] is not None and not home["fired"]:
                            emit({"e": "home", "k": "tap"})
                        home["down"] = None
                        emit({"e": "home", "k": "up"})
                elif down and button in BUTTONS:
                    emit({"e": "btn", "k": BUTTONS[button]})
            elif etype == SDL_EVENT_GAMEPAD_AXIS_MOTION:
                axis = raw[20]
                value = int.from_bytes(raw[24:26], "little", signed=True)
                if axis in (LEFTX, LEFTY):
                    stick["x" if axis == LEFTX else "y"] = value
                    dirs = stick_dirs()
                    for d in stick_held - dirs:
                        release(d)
                    for d in dirs - stick_held:
                        press(d)
                    stick_held = dirs
                elif axis in (LTRIGGER, RTRIGGER):
                    side = "l" if axis == LTRIGGER else "r"
                    on = value > TRIGGER_ON
                    if on and not triggers[side]:
                        emit({"e": "btn", "k": "prevPage" if side == "l" else "nextPage"})
                    triggers[side] = on

        # Key repeat.
        for direction, due in list(held.items()):
            if now >= due:
                emit({"e": "nav", "k": direction, "repeat": True})
                held[direction] = now + REPEAT_RATE
        # Home hold.
        if home["down"] is not None and not home["fired"] and now - home["down"] >= HOME_HOLD:
            home["fired"] = True
            emit({"e": "home", "k": "hold"})
        report()


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
