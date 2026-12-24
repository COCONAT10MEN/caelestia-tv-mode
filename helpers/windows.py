#!/usr/bin/env python3
"""Window placement and tracking for Caelestia TV Mode.

Loads a small KWin script (helpers/kwin-tv.js) that asks this process about every new
window. While TV mode has just launched something ("armed"), matching windows are moved
to the TV output (and made fullscreen for apps), and TV mode is told when the last of
them closes, so it can come back. Windows that have nothing to do with the launch,
for example on another monitor, are never touched.

stdin, one JSON object per line:
  {"cmd": "output", "name": "HDMI-A-1"}
  {"cmd": "arm", "title": "...", "steamAppId": 123, "cls": "firefox", "pid": 4242,
   "fullscreen": false, "seconds": 120}
  {"cmd": "disarm"}
  {"cmd": "audio", "mode": "display" | "default" | <sink name>, "model": "LG TV"}

Sound: while TV mode is open, the PC's default output is the one picked in Settings
(audio.switch_to), so everything plays there; TV mode puts the one from before back
as it closes (audio.py restore). With TV_DRY_RUN (the test copy) it's only logged.

stdout, one JSON object per line:
  {"e": "ready"} | {"e": "placed", "id", "cls", "caption", "tracked"}
  {"e": "closed", "id", "tracked"} | {"e": "timeout"} | {"e": "error", "msg"}
  {"e": "helper", "id", "caption", "helpers"} | {"e": "helperClosed", "id", "helpers"}
      Steam's own windows during a Steam launch (signing in, choosing an account,
      "Preparing to launch", an update): shown on the TV and on top, but not the game.
"""

import json
import os
import re
import signal
import subprocess
import sys
import tempfile
import time

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import audio  # noqa: E402
SERVICE = f"org.caelestia.TvMode.p{os.getpid()}"
PATH = "/org/caelestia/TvMode"
IFACE = "org.caelestia.TvMode"
SCRIPT_NAME = f"caelestia-tv-mode-{os.getpid()}"
IGNORED = {"quickshell", "org.quickshell", "plasmashell", "org.kde.plasmashell", "krunner",
           "org.kde.krunner", "kwin", "kwin_wayland", "xwaylandvideobridge", "org.kde.polkit-kde-authentication-agent-1"}

XML = f"""
<node>
  <interface name="{IFACE}">
    <method name="Place">
      <arg type="s" name="id" direction="in"/>
      <arg type="i" name="pid" direction="in"/>
      <arg type="s" name="cls" direction="in"/>
      <arg type="s" name="caption" direction="in"/>
      <arg type="s" name="on" direction="in"/>
      <arg type="b" name="move" direction="out"/>
      <arg type="s" name="output" direction="out"/>
      <arg type="i" name="mode" direction="out"/>
    </method>
    <method name="Activated">
      <arg type="s" name="id" direction="in"/>
      <arg type="i" name="pid" direction="in"/>
      <arg type="s" name="cls" direction="in"/>
      <arg type="s" name="caption" direction="in"/>
      <arg type="s" name="on" direction="in"/>
      <arg type="b" name="move" direction="out"/>
      <arg type="s" name="output" direction="out"/>
      <arg type="i" name="mode" direction="out"/>
    </method>
    <method name="Closed">
      <arg type="s" name="id" direction="in"/>
    </method>
  </interface>
</node>
"""

state = {
    "output": "",
    "arm": None,        # dict while armed
    "armed_until": 0.0,
    "tracked": {},      # window id -> cls
    "helpers": {},      # Steam's own windows shown during a launch
    "script_id": None,
    # Steam's library window tends to pop up around a game TV mode started (and after
    # it closes): tucked away until this time.
    "steam_quiet_until": 0.0,
    "audio": {"mode": "display", "model": ""},
    "tv_apps": set(),   # Steam app / game ids TV mode launched (their sound goes to the TV)
    "moved": set(),     # sink-input indexes moved to the TV (moved back on close)
}


# ------------------------------------------------------------------ sound

_route_pending = [False]


def tv_stream(pid):
    """TV mode's own sound (the player, music: under TV mode's process), and what it
    launched this session (marked, or a Steam game it started)."""
    if not pid:
        return False
    if descends_from(pid, os.getppid()):
        return True
    env = environ_of(pid)
    token = state["audio"].get("token")
    if token and env.get(b"TV_MODE_LAUNCH") == token.encode():
        return True
    ids = {env.get(b"SteamAppId", b"").decode(errors="ignore"), env.get(b"SteamGameId", b"").decode(errors="ignore")}
    return bool(ids & state["tv_apps"])


# Moving a stream makes WirePlumber remember that app's output for good (a game moved
# to the TV kept playing there on the desktop later). Every app moved is noted here, and
# its remembered output is cleared when TV mode closes (or, after a crash, next start).
PINNED = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "caelestia-tv-mode", "moved-streams.json")


def stream_key(props):
    for k in ("application.id", "application.name"):
        if props.get(k):
            return [k, props[k]]
    return None


def note_pinned(key):
    keys = load_pinned()
    if key and key not in keys:
        keys.append(key)
        try:
            os.makedirs(os.path.dirname(PINNED), exist_ok=True)
            with open(PINNED, "w") as f:
                json.dump(keys, f)
        except OSError:
            pass


def load_pinned():
    try:
        with open(PINNED) as f:
            return [k for k in json.load(f) if isinstance(k, list) and len(k) == 2]
    except (OSError, ValueError):
        return []


def unpin():
    """Forget the outputs TV mode gave apps: a short silent stream as each app (or the
    app's own stream, if it's still playing) has its remembered target removed."""
    keys = load_pinned()
    if not keys:
        return
    procs = []
    for k, v in keys:
        try:
            procs.append(subprocess.Popen(["pacat", "--playback", "--raw", f"--property={k}={v}", "/dev/zero"],
                                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
        except OSError:
            pass
    wanted = {(k, v) for k, v in keys}
    done = set()
    for _ in range(20):
        time.sleep(0.15)
        try:
            inputs = json.loads(audio.pactl("-f", "json", "list", "sink-inputs") or "[]")
        except ValueError:
            inputs = []
        for i in inputs:
            props = i.get("properties", {})
            key = stream_key(props)
            oid = props.get("object.id")
            if key and tuple(key) in wanted and oid and oid not in done:
                for m in ("target.object", "target.node"):
                    subprocess.run(["pw-metadata", "-n", "default", "-d", str(oid), m], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                done.add(oid)
        if len(done) >= len(procs):
            break
    time.sleep(0.6)
    for p in procs:
        p.terminate()
    try:
        os.unlink(PINNED)
    except OSError:
        pass


DRY = bool(os.environ.get("TV_DRY_RUN"))


def route():
    _route_pending[0] = False
    mode = state["audio"].get("mode") or "display"
    if mode == "default":
        if state.get("sink"):
            state["sink"] = ""
            emit({"e": "sink", "name": ""})
            # Switched to "System default" while open: the PC's own output back.
            if not DRY:
                audio.restore()
        return False
    all_ = audio.sinks()
    sink = audio.pick(mode, state["audio"].get("model", ""), all_)
    name = sink["name"] if sink else ""
    if name != state.get("sink"):
        # What TV mode starts next is started there directly (no jump from the default).
        state["sink"] = name
        emit({"e": "sink", "name": name})
    if not sink:
        return False
    # The whole PC's output, so nothing (a game, Steam, a browser) is left on the
    # desktop's speakers or headphones. Streams follow the default by themselves.
    if DRY:
        print(f"[tv] audio (dry run): default output -> {sink['name']}", file=sys.stderr)
    else:
        audio.switch_to(sink["name"])
    return False


def route_soon():
    if not _route_pending[0]:
        _route_pending[0] = True
        GLib.timeout_add(300, route)


def on_audio_event(chan, _cond):
    try:
        data = os.read(chan.unix_get_fd(), 65536)
    except OSError:
        data = b""
    if not data:
        return False
    # An output appearing (the TV turned on) or going: the default follows.
    if b"'new' on sink " in data or b"'remove' on sink " in data or b"'change' on card" in data:
        route_soon()
    return True


def watch_audio():
    try:
        p = subprocess.Popen(["pactl", "subscribe"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        return
    state["pactl"] = p
    GLib.io_add_watch(GLib.IOChannel.unix_new(p.stdout.fileno()), GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP, on_audio_event)


def emit(obj):
    try:
        sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        cleanup()
        os._exit(0)


def environ_of(pid):
    try:
        with open(f"/proc/{pid}/environ", "rb") as f:
            return dict(x.split(b"=", 1) for x in f.read().split(b"\0") if b"=" in x)
    except OSError:
        return {}


def descends_from(pid, root):
    seen = 0
    while pid and pid > 1 and seen < 64:
        if pid == root:
            return True
        try:
            with open(f"/proc/{pid}/stat") as f:
                stat = f.read()
            pid = int(stat[stat.rindex(")") + 2:].split()[1])
        except (OSError, ValueError, IndexError):
            return False
        seen += 1
    return False


STEAM_MAIN = {"steam", "friends list", "special offers", "steam - news"}


def steam_child(pid):
    """Started by Steam for a game: under its reaper, or with Steam's game variables
    (non-Steam games added to Steam, and games behind a launcher of their own, too)."""
    if is_steam(pid, ""):
        return False
    env = environ_of(pid)
    if env.get(b"SteamGameId") or env.get(b"SteamAppId", b"0") not in (b"", b"0"):
        return True
    seen = 0
    while pid and pid > 1 and seen < 64:
        try:
            with open(f"/proc/{pid}/comm") as f:
                if f.read().strip() == "reaper":
                    return True
            with open(f"/proc/{pid}/stat") as f:
                stat = f.read()
            pid = int(stat[stat.rindex(")") + 2:].split()[1])
        except (OSError, ValueError, IndexError):
            return False
        seen += 1
    return False


def steam_helper(pid, cls, caption):
    """One of Steam's own windows that a launch needs you to see (not its library)."""
    arm = state["arm"]
    if not arm or not (arm.get("steamAppId") or arm.get("steamShortcut")) or time.monotonic() > state["armed_until"]:
        return False
    lcls = (cls or "").lower()
    if lcls not in ("steam", "steamwebhelper"):
        try:
            exe = os.path.basename(os.path.realpath(f"/proc/{pid}/exe"))
        except OSError:
            exe = ""
        if exe not in ("steam", "steamwebhelper"):
            return False
    cap = (caption or "").strip().lower()
    # Before the game is up, Steam's main window may be what needs you (a sign-in, an
    # install or update, a cloud conflict): it shows. After, it's tucked away (guard).
    if not cap or cap.startswith("friends") or cap in ("friends list", "special offers", "steam - news"):
        return False
    return cap not in STEAM_MAIN or not state["tracked"]


def matches(pid, cls, loose=True):
    arm = state["arm"]
    lcls = (cls or "").lower()
    if not arm or lcls in IGNORED:
        return False
    # Surely this launch's, however late it comes (a launcher left open for a while, then
    # the game): it carries TV mode's own mark, or the Steam game's id.
    env = environ_of(pid)
    token = state["audio"].get("token")
    if token and env.get(b"TV_MODE_LAUNCH") == token.encode():
        return True
    ids = {str(arm[k]).encode() for k in ("steamAppId", "steamGameId") if arm.get(k)}
    if ids & {env.get(b"SteamAppId"), env.get(b"SteamGameId")}:
        return True
    if time.monotonic() > state["armed_until"]:
        return False
    if arm.get("steamShortcut"):
        return steam_child(pid)
    app = arm.get("steamAppId")
    if app:
        if lcls == f"steam_app_{app}":
            return True
        # Steam's own windows ("Steam", the update/launch dialogs) are not the game; any
        # other window Steam started for a game is.
        return steam_child(pid)
    if arm.get("pid") and descends_from(pid, int(arm["pid"])):
        return True
    want = (arm.get("cls") or "").lower()
    if want and (lcls == want or lcls.endswith("." + want) or want.endswith("." + lcls)):
        return True
    # Anything else that appears right after a launch with nothing more specific to go by.
    return loose and arm.get("loose", False)


def is_steam(pid, cls):
    if (cls or "").lower() in ("steam", "steamwebhelper"):
        return True
    try:
        return os.path.basename(os.path.realpath(f"/proc/{pid}/exe")) in ("steam", "steamwebhelper")
    except OSError:
        return False


def steam_session():
    arm = state["arm"]
    return bool(arm and (arm.get("steamAppId") or arm.get("steamShortcut"))) or time.monotonic() < state["steam_quiet_until"]


def guard(method, wid, pid, cls, caption, on):
    """The TV is TV mode's: what to do with a window TV mode didn't launch."""
    tv = state["output"]
    if not tv or (cls or "").lower() in IGNORED:
        return None
    # Steam's library ("Steam", friends, offers) popping up during or right after a
    # TV game: out of the way, on whichever screen it is.
    if is_steam(pid, cls) and steam_session() and (state["tracked"] or time.monotonic() > state["armed_until"]) and (caption or "").strip().lower() in STEAM_MAIN:
        return (False, tv, 3)
    if method == "Place" and on == tv:
        return (False, tv, 4)
    return None


def on_call(_conn, _sender, _path, _iface, method, params, invocation):
    if method in ("Place", "Activated"):
        wid, pid, cls, caption, on = params.unpack()
        # An existing window brought forward counts only for launches that ask for it
        # ("existing", e.g. Steam's own window), and only by its class or process.
        if method == "Activated":
            arm = state["arm"]
            ok = bool(arm and arm.get("existing")) and wid not in state["tracked"] and matches(pid, cls, loose=False)
        else:
            ok = matches(pid, cls)
        ok = ok and state["output"] != ""
        if not ok and state["output"] and wid not in state["helpers"] and steam_helper(pid, cls, caption):
            state["helpers"][wid] = caption
            state["armed_until"] = max(state["armed_until"], time.monotonic() + 120)
            emit({"e": "helper", "id": wid, "caption": caption, "helpers": len(state["helpers"])})
            invocation.return_value(GLib.Variant("(bsi)", (True, state["output"], 0)))
            return
        if ok:
            state["tracked"][wid] = cls
            # The game is here: no need to keep waiting for it.
            state["armed_until"] = max(state["armed_until"], time.monotonic() + 20)
            emit({"e": "placed", "id": wid, "cls": cls, "caption": caption, "tracked": len(state["tracked"])})
        if not ok:
            g = guard(method, wid, pid, cls, caption, on)
            if g:
                invocation.return_value(GLib.Variant("(bsi)", g))
                return
        mode = 0
        if ok and state["arm"]:
            mode = 1 if state["arm"].get("fullscreen") else 2 if state["arm"].get("maximize") else 0
        invocation.return_value(GLib.Variant("(bsi)", (ok, state["output"], mode)))
    elif method == "Closed":
        (wid,) = params.unpack()
        if state["tracked"].pop(wid, None) is not None:
            if state["arm"] and (state["arm"].get("steamAppId") or state["arm"].get("steamShortcut")):
                state["steam_quiet_until"] = time.monotonic() + 45
            emit({"e": "closed", "id": wid, "tracked": len(state["tracked"])})
        elif state["helpers"].pop(wid, None) is not None:
            # Give the game time to come up after Steam's window.
            if state["arm"]:
                state["armed_until"] = max(state["armed_until"], time.monotonic() + 60)
            emit({"e": "helperClosed", "id": wid, "helpers": len(state["helpers"])})
        invocation.return_value(None)
    else:
        invocation.return_dbus_error("org.freedesktop.DBus.Error.UnknownMethod", method)


def kwin(method, *args, path="/Scripting", iface="org.kde.kwin.Scripting"):
    cmd = ["gdbus", "call", "--session", "-d", "org.kde.KWin", "-o", path, "-m", f"{iface}.{method}", *args]
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=10)
    return r.stdout.strip() if r.returncode == 0 else None


def load_script():
    with open(os.path.join(HERE, "kwin-tv.js"), encoding="utf-8") as f:
        src = f.read().replace("%SERVICE%", SERVICE)
    tmp = os.path.join(tempfile.gettempdir(), f"{SCRIPT_NAME}.js")
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(src)
    kwin("unloadScript", SCRIPT_NAME)
    # Scripts left loaded by a TV mode that didn't close cleanly keep calling a process
    # that is gone: unload them.
    for name in os.listdir(tempfile.gettempdir()):
        m = re.fullmatch(r"caelestia-tv-mode-(\d+)\.js", name)
        if m and int(m.group(1)) != os.getpid() and not os.path.exists(f"/proc/{m.group(1)}"):
            kwin("unloadScript", name[:-3])
            try:
                os.remove(os.path.join(tempfile.gettempdir(), name))
            except OSError:
                pass
    out = kwin("loadScript", tmp, SCRIPT_NAME)
    if not out:
        emit({"e": "error", "msg": "KWin did not load the window script"})
        return
    try:
        sid = int(out.strip("()").split()[-1].rstrip(","))
    except ValueError:
        sid = -1
    state["script_id"] = sid
    # A loaded script only runs once asked to.
    if sid < 0 or kwin("run", path=f"/Scripting/Script{sid}", iface="org.kde.kwin.Script") is None:
        kwin("start")
    emit({"e": "ready"})


def unmove():
    """What TV mode moved to the TV and is still playing (a game left running) goes back
    to the PC's default output."""
    if not state["moved"]:
        return
    try:
        live = {i["index"] for i in json.loads(audio.pactl("-f", "json", "list", "sink-inputs") or "[]")}
    except ValueError:
        live = set()
    for idx in state["moved"] & live:
        audio.pactl("move-sink-input", str(idx), "@DEFAULT_SINK@")
    state["moved"] = set()


def cleanup():
    try:
        unmove()
    except Exception:
        pass
    try:
        unpin()
    except Exception:
        pass
    p = state.get("pactl")
    if p:
        try:
            p.terminate()
        except OSError:
            pass
    try:
        kwin("unloadScript", SCRIPT_NAME)
    except Exception:
        pass
    try:
        os.unlink(os.path.join(tempfile.gettempdir(), f"{SCRIPT_NAME}.js"))
    except OSError:
        pass


_buf = bytearray()


def on_stdin(*_):
    # Raw reads: one read can carry several commands.
    try:
        data = os.read(sys.stdin.fileno(), 65536)
    except OSError:
        data = b""
    if not data:
        cleanup()
        loop.quit()
        return False
    _buf.extend(data)
    while b"\n" in _buf:
        i = _buf.index(b"\n")
        line = bytes(_buf[:i])
        del _buf[: i + 1]
        # One that fails (no sound server, say) mustn't end the listening.
        try:
            handle(line)
        except Exception as e:
            emit({"e": "error", "msg": f"{type(e).__name__}: {e}"})
    return True


def handle(line):
    try:
        m = json.loads(line)
    except ValueError:
        return
    cmd = m.get("cmd")
    if cmd == "output":
        state["output"] = m.get("name", "")
    elif cmd == "audio":
        state["audio"] = {"mode": m.get("mode", "display"), "model": m.get("model", ""), "token": m.get("token", "")}
        route()  # at once: the sound moves as TV mode opens
    elif cmd == "arm":
        for k in ("steamAppId", "steamGameId"):
            if m.get(k):
                state["tv_apps"].add(str(m[k]))
        state["arm"] = m
        state["armed_until"] = time.monotonic() + float(m.get("seconds", 120))
        state["tracked"] = {}
        state["helpers"] = {}
    elif cmd == "disarm":
        state["arm"] = None
        state["tracked"] = {}
        state["helpers"] = {}


def tick():
    # Nothing showed up in time: let TV mode come back.
    if state["arm"] and not state["tracked"] and not state["helpers"] and time.monotonic() > state["armed_until"]:
        state["arm"] = None
        emit({"e": "timeout"})
    return True


def main():
    global loop
    try:
        import ctypes
        import ctypes.util
        ctypes.CDLL(ctypes.util.find_library("c")).prctl(1, signal.SIGTERM)
    except Exception:
        pass

    loop = GLib.MainLoop()
    node = Gio.DBusNodeInfo.new_for_xml(XML)

    def on_bus(conn, _name):
        conn.register_object(PATH, node.interfaces[0], on_call, None, None)

    def on_name(_conn, _name):
        load_script()

    Gio.bus_own_name(Gio.BusType.SESSION, SERVICE, Gio.BusNameOwnerFlags.NONE, on_bus, on_name, None)
    GLib.io_add_watch(GLib.IOChannel.unix_new(sys.stdin.fileno()), GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP, on_stdin)
    GLib.timeout_add_seconds(2, tick)
    # Left over from a TV mode that didn't close cleanly.
    try:
        unpin()
    except Exception:
        pass
    watch_audio()
    def stop(*_):
        cleanup()
        loop.quit()
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    loop.run()


if __name__ == "__main__":
    main()
