//@ pragma Env QSG_RENDER_LOOP=threaded
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.ui

// Caelestia TV Mode: its own Quickshell process (see bin/tv-mode), so nothing here can
// take the desktop shell down. One full-screen overlay on the TV output.
ShellRoot {
    id: shell

    // The output TV mode is on: the one it was opened for, else the configured TV,
    // else the first screen.
    property string wanted: Quickshell.env("TV_SCREEN") || TvConfig.data.outputName || ""
    readonly property var target: {
        const screens = Quickshell.screens;
        return screens.find(s => s.name === shell.wanted) ?? (shell.wanted === "" ? screens[0] : null) ?? null;
    }
    property bool sawTarget: false

    // Sound to the chosen output while TV mode is open (Settings -> TV -> Sound), and
    // back to the desktop's own when it closes.
    readonly property string audioHelper: (Quickshell.env("TV_PLUGIN_DIR") || "") + "/helpers/audio.py"
    readonly property string audioMode: TvConfig.data.audioOutput ?? "display"

    function applyAudio(): void {
        if (shell.target)
            Quickshell.execDetached(["python3", "-I", shell.audioHelper, "apply", shell.audioMode, shell.target.model ?? ""]);
    }

    function quit(): void {
        Quickshell.execDetached(["python3", "-I", shell.audioHelper, "restore"]);
        Qt.quit();
    }

    onAudioModeChanged: {
        Quickshell.execDetached(["sh", "-c", 'python3 -I "$0" restore; python3 -I "$0" apply "$1" "$2"', shell.audioHelper, shell.audioMode, shell.target?.model ?? ""]);
    }

    onTargetChanged: {
        if (target) {
            sawTarget = true;
            TvState.screenName = target.name;
            TvState.readMode();
            shell.applyAudio();
        } else if (sawTarget && TvConfig.data.exitOnDisconnect) {
            // The TV was turned off or unplugged: back to the desktop.
            shell.quit();
        }
    }

    Component.onCompleted: {
        if (target) {
            sawTarget = true;
            TvState.screenName = target.name;
            TvState.readMode();
            shell.applyAudio();
        }
    }

    Connections {
        target: TvState

        function onExitRequested(): void {
            quitTimer.start();
        }
    }

    Timer {
        id: quitTimer

        interval: 560
        onTriggered: shell.quit()
    }

    IpcHandler {
        target: "tv"

        function ping(): string {
            return "pong";
        }

        // Open (or move) TV mode on a screen; "" keeps the current one.
        function show(screen: string): void {
            if (screen && screen !== shell.wanted)
                shell.wanted = screen;
            TvState.steppedAside = false;
            TvState.leaving = false;
        }

        function exit(): void {
            TvState.exit();
        }

        // Send a navigation action, as the controller would: up down left right accept
        // back options details x prevTab nextTab homeTap homeHold.
        function nav(action: string): void {
            Input.send(action, false);
        }

        // To the running video player: "act <action>" or "quit".
        function player(line: string): void {
            Player.send(line);
        }

        function playing(): bool {
            return Player.running;
        }
    }

    PanelWindow {
        id: win

        screen: shell.target
        // Hidden for a game once it has faded out, and for plain mpv (the fallback player)
        // as soon as it shows (black on black, so nothing flashes).
        visible: shell.target !== null && (!TvState.steppedAside || (!Player.external && TvState.presence > 0.001))
        // See-through, so TV mode fades in over the desktop and out to it.
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "caelestia-tv"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        TvRoot {
            anchors.fill: parent
        }
    }

    // The screen stays on while a video plays.
    IdleInhibitor {
        window: win
        enabled: Player.playing && win.visible
    }
}
