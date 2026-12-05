pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Starts games and apps from TV mode. TV mode shows "Starting ..." and steps aside as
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
        root.error = "";
        root.current = item;
        root.starting = true;
        root.windows = 0;
        History.played(item.id);

        const arm = {
            cmd: "arm",
            title: item.title,
            fullscreen: !!opts.fullscreen,
            seconds: item.source === "steam" ? 180 : 90,
            loose: !!opts.loose
        };
        if (item.source === "steam" && item.appid)
            arm.steamAppId = item.appid;
        if (opts.cls)
            arm.cls = opts.cls;
        send(arm);

        if (opts.tracked) {
            // Keep the process as our child so its own windows can be matched by pid.
            runner.command = item.launch;
            runner.running = true;
        } else {
            // Apps start in their own folder, or home (not TV mode's folder).
            Quickshell.execDetached({
                command: item.launch,
                workingDirectory: item.workingDirectory || Quickshell.env("HOME")
            });
        }
        stepAside.restart();
    }

    // Steps aside again for the game that is still running.
    function resume(): void {
        if (root.current && root.windows > 0)
            TvState.steppedAside = true;
    }

    function cancel(): void {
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
    }

    // A launch that opens no window of its own (or opens it somewhere we can't see)
    // still steps aside after a few seconds, so nothing sits on top of it.
    Timer {
        id: stepAside

        interval: 6000
        onTriggered: {
            if (root.starting && root.windows === 0 && root.current?.source !== "steam") {
                root.starting = false;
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
                case "ready":
                    root.send({ cmd: "output", name: TvState.screenName });
                    break;
                case "placed":
                    root.windows = m.tracked;
                    root.starting = false;
                    comeBack.stop();
                    TvState.steppedAside = true;
                    break;
                case "closed":
                    root.windows = m.tracked;
                    if (m.tracked === 0)
                        comeBack.restart();
                    break;
                case "timeout":
                    if (root.windows === 0) {
                        if (root.starting)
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
