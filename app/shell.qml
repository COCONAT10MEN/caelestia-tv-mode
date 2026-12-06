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

    onTargetChanged: {
        if (target) {
            sawTarget = true;
            TvState.screenName = target.name;
            TvState.readMode();
        } else if (sawTarget && TvConfig.data.exitOnDisconnect) {
            // The TV was turned off or unplugged: back to the desktop.
            Qt.quit();
        }
    }

    Component.onCompleted: {
        if (target) {
            sawTarget = true;
            TvState.screenName = target.name;
            TvState.readMode();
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
        onTriggered: Qt.quit()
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
