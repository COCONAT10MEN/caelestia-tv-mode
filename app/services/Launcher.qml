pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Starts games from TV mode. TV mode shows "Starting ..." and steps aside as
// soon as the new window appears (helpers/windows.py moves it to the TV), then comes
// back by itself when the last of its windows closes. A Home tap brings TV mode back
// over a running game; "Resume" steps aside again.
Singleton {
    id: root

    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""

    // What is running right now (null when nothing is).
    property var current: null
    property bool starting: false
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
        Stats.launched(item);
        root.error = "";
        root.current = item;
        root.starting = true;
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

    // Steps aside again for the game that is still running.
    function resume(): void {
        if (root.current && root.windows > 0)
            TvState.steppedAside = true;
    }

    function cancel(): void {
        root.status = "";
        send({ cmd: "disarm" });
        root.starting = false;
        root.current = null;
        root.windows = 0;
        TvState.steppedAside = false;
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
    // steps aside, so TV mode never sits on top of it: after a few seconds, or for Steam
    // (which can take a while to start a game) after 25. Home brings TV mode back.
    Timer {
        id: stepAside

        interval: root.current?.source === "steam" ? 25000 : 6000
        onTriggered: {
            if (root.starting && root.windows === 0) {
                root.starting = false;
                root.status = "";
                TvState.steppedAside = true;
            }
        }
    }

    // Wait a moment after the last window closes: games often swap a launcher window
    // for the game window.
    Timer {
        id: comeBack

        interval: 2500
        onTriggered: {
            if (root.windows === 0) {
                root.current = null;
                root.starting = false;
                TvState.steppedAside = false;
            }
        }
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

    // Steam's window closed and the game isn't up yet: "Starting …" again, unless the
    // game's window arrives in a moment (it usually follows right away).
    Timer {
        id: helperBack

        interval: 1500
        onTriggered: {
            if (root.helpers === 0 && root.windows === 0 && root.starting) {
                root.status = "";
                TvState.steppedAside = false;
            }
        }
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
                    root.starting = false;
                    comeBack.stop();
                    TvState.steppedAside = true;
                    break;
                case "helper":
                    // Steam needs you (an account, an update): show it. Its sign-in window
                    // only if it's still there after a while (a password or Steam Guard):
                    // signing in to an account it remembers is just "Launching …" here.
                    root.helpers = m.helpers;
                    helperBack.stop();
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
                    if (m.helpers === 0 && root.windows === 0)
                        helperBack.restart();
                    break;
                case "closed":
                    root.windows = m.tracked;
                    if (m.tracked === 0)
                        comeBack.restart();
                    break;
                case "timeout":
                    // Still waiting with nothing seen: back, with why. Already stepped
                    // aside (the game may be up, just not recognised): stay out of the way.
                    if (root.windows === 0 && root.starting) {
                        root.error = qsTr("%1 didn't open a window").arg(root.current?.title ?? "");
                        root.current = null;
                        root.starting = false;
                        TvState.steppedAside = false;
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
