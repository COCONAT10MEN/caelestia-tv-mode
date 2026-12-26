pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Starts games from TV mode. TV mode shows "Starting ..." until the new window appears
// (helpers/windows.py moves it to the TV), then "You're playing ..." and stays full screen
// under it. When the last of its windows closes, that screen is what's there, and it goes
// away to where you were. A Home tap brings it up over a running game.
Singleton {
    id: root

    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""

    // What is running right now (null when nothing is).
    property var current: null
    property bool starting: false
    // The "You're playing ..." screen is up: under the game, or over it after a Home tap.
    property bool playing: false
    readonly property bool covering: starting || playing
    // The game's windows are gone: that screen is about to go away.
    readonly property bool closing: comeBack.running
    // Its window just opened: TV mode drops under it once there is something to see.
    readonly property bool arriving: settle.running
    // A game, not a page of Steam or a launcher of its own.
    property bool game: true
    // Kept for a launcher that closes well before its game shows up.
    property var last: null
    property int windows: 0
    property string error: ""

    // TV_DRY_RUN=1: nothing is launched (used when testing TV mode).
    readonly property bool dryRun: Quickshell.env("TV_DRY_RUN") === "1"

    function launch(item: var, opts: var): void {
        if (!item || !item.launch || item.launch.length === 0)
            return;
        if (root.dryRun) {
            console.warn("[dry run] would launch " + item.title + ": " + JSON.stringify(item.launch));
            return;
        }
        opts = opts ?? {};
        if (item.source !== "system")
            Stats.launched(item);
        root.error = "";
        comeBack.stop();
        settle.stop();
        root.current = item;
        root.last = item;
        root.game = !opts.loose && item.source !== "steam-client";
        root.starting = true;
        root.playing = false;
        root.windows = 0;
        if (!opts.noHistory)
            History.played(item.id);

        const arm = {
            cmd: "arm",
            title: item.title,
            fullscreen: !!opts.fullscreen,
            maximize: !!opts.maximize,
            // Also take a window that is already open, when it is brought forward.
            existing: !!opts.existing,
            seconds: item.source === "steam" ? 180 : 90,
            loose: !!opts.loose
        };
        if (item.source === "steam" && item.appid)
            arm.steamAppId = item.appid;
        // A non-Steam game added to Steam: no app id; whatever Steam starts for it counts.
        else if (item.source === "steam") {
            arm.steamShortcut = true;
            const gid = /rungameid\/(\d+)/.exec((item.launch ?? []).join(" "));
            if (gid)
                arm.steamGameId = gid[1];
        }
        if (opts.cls)
            arm.cls = opts.cls;
        send(arm);

        if (opts.tracked) {
            // Keep the process as our child so its own windows can be matched by pid.
            runner.command = item.launch;
            runner.environment = root.launchEnv(item);
            runner.running = true;
        } else {
            // Shortcuts start in their own folder, or home (not TV mode's folder).
            Quickshell.execDetached({
                command: item.launch,
                workingDirectory: item.workingDirectory || Quickshell.env("HOME"),
                environment: root.launchEnv(item)
            });
        }
        stepAside.restart();
    }

    // A Steam game on a given Steam account: Steam is closed and reopened on that
    // account first if it is signed in to another one (no password needed for accounts
    // Steam remembers).
    property string status: ""

    function launchSteamAs(game: var, account: string): void {
        const acc = Profiles.steamAccount(account);
        if (!acc || (Profiles.steamRunning && Profiles.steamCurrent.toLowerCase() === account.toLowerCase())) {
            root.launch(game, { fullscreen: false });
            return;
        }
        root.error = "";
        root.current = game;
        root.starting = true;
        root.status = qsTr("Signing in to Steam as %1…").arg(acc.persona);
        switcher.game = game;
        switcher.lines = [];
        switcher.command = ["python3", "-I", root.pluginDir + "/helpers/steam_accounts.py", "switch", acc.account].concat(Profiles.testArgs);
        switcher.running = true;
    }

    Process {
        id: switcher

        property var game: null
        property var lines: []

        stderr: SplitParser {
            onRead: line => console.warn("[tv] steam accounts:", line)
        }
        stdout: SplitParser {
            onRead: line => {
                console.warn("[tv] steam accounts:", line);
                try {
                    const m = JSON.parse(line);
                    switcher.lines = switcher.lines.concat([m]);
                    if (m.e === "stopping")
                        root.status = qsTr("Closing Steam to switch accounts…");
                } catch (e) {}
            }
        }
        onExited: {
            const last = switcher.lines[switcher.lines.length - 1] ?? {};
            Profiles.refreshSteam();
            if (!root.starting || root.current !== switcher.game)
                return; // cancelled
            root.status = "";
            if (last.e === "switched" || last.e === "same") {
                root.starting = false;
                root.launch(switcher.game, { fullscreen: false });
            } else {
                root.starting = false;
                root.current = null;
                root.error = qsTr("Couldn't switch Steam accounts") + (last.msg ? ": " + last.msg : "");
            }
        }
    }

    // Brings Steam up on the TV: its Downloads page ("downloads"), or the game's page
    // in the library ("game"), where its update shows. TV mode steps aside until the
    // Steam window is closed.
    function openSteam(game: var, where: string): void {
        const url = where === "downloads" ? "steam://open/downloads" : "steam://nav/games/details/" + game.appid;
        root.launch({
            id: game.id + ":steam",
            title: "Steam",
            source: "steam-client",
            launch: ["xdg-open", url]
        }, { cls: "steam", maximize: true, existing: true, noHistory: true });
    }

    // A steam:// link that opens something in the Steam client (the store, a game's
    // controller layout, verifying its files ...): TV mode steps aside for Steam.
    function openSteamUrl(id: string, url: string): void {
        root.launch({
            id: id + ":steam",
            title: "Steam",
            source: "steam-client",
            launch: ["xdg-open", url]
        }, { cls: "steam", maximize: true, existing: true, noHistory: true });
    }

    // Caelestia TV OS's terminal: TV mode steps aside until it's closed. (Not only
    // Os.run(["terminal"]): it would open under TV mode.)
    function openTerminal(): void {
        root.launch({
            id: "os:terminal",
            title: qsTr("Terminal"),
            source: "system",
            launch: [Os.helper, "terminal"]
        }, { loose: true, cls: "foot", fullscreen: true, noHistory: true });
    }

    function play(): void {
        root.playing = true;
        root.starting = false;
        root.status = "";
        TvState.steppedAside = true;
    }

    // "You're playing ...", over the game that is still running.
    function show(): void {
        root.playing = true;
        TvState.steppedAside = false;
    }

    // From there: into TV mode, with the game left running behind it. One whose windows
    // were never seen can't be told from one that's closed, so it's let go.
    function browse(): void {
        root.playing = false;
        if (root.windows === 0)
            root.finish();
    }

    function finish(): void {
        comeBack.stop();
        settle.stop();
        root.playing = false;
        root.starting = false;
        root.current = null;
        TvState.steppedAside = false;
    }

    function cancel(): void {
        root.status = "";
        send({ cmd: "disarm" });
        root.windows = 0;
        root.finish();
    }

    function send(obj: var): void {
        if (win.running)
            win.write(JSON.stringify(obj) + "\n");
    }

    Connections {
        target: TvState

        function onScreenNameChanged(): void {
            root.send({ cmd: "output", name: TvState.screenName });
        }

        function onScreenModelChanged(): void {
            root.sendAudio();
        }
    }

    // The output TV mode's sound goes to ("" = the PC's default). windows.py moves what
    // TV mode started there, and back when TV mode closes. Nothing is pinned through the
    // environment: Steam (or any launcher) started from here keeps running after TV
    // mode, and everything it starts later would inherit it.
    property string sink: ""
    // windows.py has said where the sound goes (sink may still be "": no such output).
    property bool sinkKnown: false
    readonly property string token: String(Date.now())

    // What a launch gets: none of TV mode's own settings (scaling, Qt, the plugin), and
    // a mark windows.py knows this session's games by. Not for a hand-off through
    // xdg-open: that may start a launcher that outlives TV mode (Steam games are known
    // by their Steam id instead).
    function launchEnv(item: var): var {
        const env = { TV_PLUGIN_DIR: null, TV_SCREEN: null, QT_SCALE_FACTOR: null, CAELESTIA_SHELL_DIR: null,
            QML_IMPORT_PATH: null, QSG_RHI_BACKEND: null, QS_NO_RELOAD_POPUP: null, QS_DISABLE_CRASH_HANDLER: null,
            QS_DROP_EXPENSIVE_FONTS: null, PULSE_SINK: null, PIPEWIRE_NODE: null };
        if ((item.launch ?? [])[0] !== "xdg-open")
            env.TV_MODE_LAUNCH = root.token;
        return env;
    }

    // TV mode's sound (and the games it starts) to the TV, or wherever Settings says.
    function sendAudio(): void {
        root.send({ cmd: "audio", mode: TvConfig.data.audioOutput ?? "display", model: TvState.screenModel, token: root.token });
    }

    Connections {
        target: TvConfig.data

        function onAudioOutputChanged(): void {
            root.sendAudio();
        }
    }

    // A launch that opens no window of its own (or one that isn't recognised) still
    // steps aside in the end, so TV mode never sits on top of it. Home brings TV mode back.
    Timer {
        id: stepAside

        interval: root.current?.source === "steam" ? 45000 : 20000
        onTriggered: {
            if (root.starting && root.windows === 0)
                root.play();
        }
    }

    // The game's first frames (and the desktop's opening animation) happen behind
    // "You're playing ...", so the desktop never shows through.
    Timer {
        id: settle

        interval: 250
        onTriggered: root.play()
    }

    // Wait a moment after the last window closes: games often swap a launcher window
    // for the game window ("You're playing ..." stays up meanwhile, not the desktop).
    Timer {
        id: comeBack

        interval: 1500
        onTriggered: if (root.windows === 0) root.finish()
    }

    Process {
        id: runner
    }

    // Steam's own windows showing during a launch.
    property int helpers: 0

    Timer {
        id: signInWait

        interval: 10000
        onTriggered: if (root.helpers > 0) TvState.steppedAside = true
    }

    Process {
        id: win

        running: root.pluginDir !== ""
        command: ["python3", "-I", root.pluginDir + "/helpers/windows.py"]
        stdinEnabled: true
        onStarted: Qt.callLater(() => root.send({ cmd: "output", name: TvState.screenName }))
        stdout: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                switch (m.e) {
                case "sink":
                    root.sink = m.name ?? "";
                    root.sinkKnown = true;
                    break;
                case "ready":
                    root.send({ cmd: "output", name: TvState.screenName });
                    root.sendAudio();
                    break;
                case "placed":
                    root.windows = m.tracked;
                    comeBack.stop();
                    root.current = root.current ?? root.last;
                    root.playing = true;
                    root.starting = false;
                    root.status = "";
                    if (!TvState.steppedAside)
                        settle.restart();
                    break;
                case "helper":
                    // Steam needs you (an account, an update): show it. Its sign-in window
                    // only if it's still there after a while (a password or Steam Guard):
                    // signing in to an account it remembers is just "Launching …" here.
                    root.helpers = m.helpers;
                    if (/sign|log ?in|connecting/i.test(m.caption ?? "")) {
                        signInWait.restart();
                    } else {
                        root.status = m.caption ? qsTr("Steam: %1").arg(m.caption) : "";
                        TvState.steppedAside = true;
                    }
                    break;
                case "helperClosed":
                    root.helpers = m.helpers;
                    if (m.helpers === 0)
                        signInWait.stop();
                    // The game isn't up yet: "Starting …" again, not the desktop.
                    if (m.helpers === 0 && root.windows === 0 && root.starting) {
                        root.status = "";
                        TvState.steppedAside = false;
                    }
                    break;
                case "closed":
                    root.windows = m.tracked;
                    if (m.tracked === 0) {
                        settle.stop();
                        // At once, so the desktop never shows between the game and TV mode.
                        TvState.steppedAside = false;
                        comeBack.restart();
                    }
                    break;
                case "timeout":
                    // Still waiting with nothing seen: back, with why. Already stepped
                    // aside (the game may be up, just not recognised): stay out of the way.
                    if (root.windows === 0 && root.starting) {
                        root.error = qsTr("%1 didn't open a window").arg(root.current?.title ?? "");
                        root.finish();
                    }
                    break;
                case "error":
                    console.warn("[tv] windows:", m.msg);
                    break;
                }
            }
        }
        onExited: restart.start()
    }

    Timer {
        id: restart

        interval: 3000
        onTriggered: win.running = true
    }
}
