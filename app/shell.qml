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
// On Caelestia TV OS (Os.enabled) TV mode is the whole system: no desktop behind it to
// claim the screen from or tell anything, and it never closes by itself.
ShellRoot {
    id: shell

    // The output TV mode is on: the one it was opened for, else the configured TV,
    // else the first screen.
    property string wanted: Quickshell.env("TV_SCREEN") || TvConfig.data.outputName || ""
    readonly property var target: {
        const screens = Quickshell.screens;
        // (Caelestia TV OS: whichever screen there is, and the wanted one as soon as it's back.)
        return screens.find(s => s.name === shell.wanted) ?? (shell.wanted === "" || Os.enabled ? screens[0] : null) ?? null;
    }
    property bool sawTarget: false

    // (1.7.2 switched the whole PC's output; any switch it left is undone on quit.
    // Sound now goes to the TV per stream: services/Launcher.qml, helpers/windows.py.)
    readonly property string audioHelper: (Quickshell.env("TV_PLUGIN_DIR") || "") + "/helpers/audio.py"
    readonly property string screenHelper: (Quickshell.env("TV_PLUGIN_DIR") || "") + "/helpers/tvscreen.py"
    // The TV's screen is TV mode's while it is open: Caelestia's bar, wallpaper and pop-ups
    // step off it (helpers/tvscreen.py; given back on quit, or at the desktop's next start).
    function claimScreen(): void {
        if (shell.target && !Os.enabled)
            Quickshell.execDetached(["python3", "-I", shell.screenHelper, "claim", shell.target.name]);
    }

    // A desktop notification (not in the test harness: TV_DRY_RUN).
    function notify(title: string, body: string): void {
        if (Os.enabled)
            return;
        if (!Quickshell.env("TV_DRY_RUN"))
            Quickshell.execDetached(["notify-send", "-a", "TV mode", "-i", "folder-download", "-h", "boolean:suppress-sound:true", title].concat(body ? [body] : []));
        else
            console.warn("[tv] notify (dry run): " + title);
    }

    function quit(): void {
        if (Os.enabled)
            return;
        Stats.flush();
        DesktopNotifs.hold(false);
        Quickshell.execDetached(["python3", "-I", shell.audioHelper, "restore"]);
        Quickshell.execDetached(["python3", "-I", shell.screenHelper, "release"]);
        Qt.quit();
    }


    onTargetChanged: {
        if (target) {
            sawTarget = true;
            TvState.screenName = target.name;
            TvState.screenModel = target.model ?? "";
            TvState.readMode();
            shell.claimScreen();
        } else if (sawTarget && !Os.enabled && TvConfig.data.exitOnDisconnect) {
            // The TV was turned off or unplugged: back to the desktop (downloads carry on
            // hidden; there's no screen to ask on).
            if (TvState.downloading)
                TvState.toBackground();
            else
                shell.quit();
        }
    }

    Component.onCompleted: {
        // A system update replaces these files while TV mode runs: they're for its next start.
        if (Os.enabled)
            Quickshell.watchFiles = false;
        if (target) {
            sawTarget = true;
            TvState.screenName = target.name;
            TvState.screenModel = target.model ?? "";
            TvState.readMode();
            shell.claimScreen();
        }
    }

    Connections {
        target: TvState

        function onExitRequested(): void {
            quitTimer.start();
        }

        // In the background the desktop gets its screen and sound back; opening TV mode
        // again takes them again.
        function onBackgroundChanged(): void {
            if (TvState.background) {
                Quickshell.execDetached(["python3", "-I", shell.audioHelper, "restore"]);
                Quickshell.execDetached(["python3", "-I", shell.screenHelper, "release"]);
                shell.notify(qsTr("TV mode is downloading in the background"), qsTr("It closes by itself when the downloads are done. Open TV mode to see them."));
            } else {
                shell.claimScreen();
                Launcher.sendAudio();
            }
        }
    }

    // Done while hidden: said on the desktop, since TV mode's own note can't be seen.
    Connections {
        target: Downloads

        function onFinished(text: string, icon: string): void {
            if (TvState.background)
                shell.notify(text, "");
        }
    }

    Timer {
        id: quitTimer

        // The fade-out, and the closing sound (0.6 s) to its end.
        interval: 650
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
            TvState.background = false;
        }

        // "asking", "background" or "leaving" (bin/tv-mode waits unless it's leaving).
        function exit(): string {
            return TvState.exit(false);
        }

        // Hidden, finishing its downloads.
        function hidden(): bool {
            return TvState.background;
        }

        // Send a navigation action, as the controller would: up down left right accept
        // back options details x prevTab nextTab homeTap homeHold.
        function nav(action: string): void {
            Input.send(action, false);
        }

        // What's on screen: "setup:welcome", "home", "settings:system" ... (TvRoot.where).
        function where(): string {
            return tvRoot.where();
        }

        // Caelestia TV OS: text for the keyboard on screen (tests).
        function type(text: string): void {
            if (Os.enabled)
                Link.keyboard?.type(text);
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
        // A game or Steam window TV mode opened goes on top of it (TV mode drops below
        // windows meanwhile, still on screen and frozen: onScreen is false, so nothing
        // animates or redraws). Plain mpv (the fallback player) still hides it.
        visible: shell.target !== null && !(TvState.steppedAside && Player.external && !Os.enabled) && !(TvState.background && TvState.presence === 0)
        readonly property bool live: visible && !TvState.steppedAside
        onLiveChanged: TvState.onScreen = live
        Component.onCompleted: TvState.onScreen = live
        // See-through, so TV mode fades in over the desktop and out to it. (Black when
        // there is no desktop, so nothing else ever shows.)
        color: Os.enabled ? "black" : "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: TvState.steppedAside ? WlrLayer.Bottom : WlrLayer.Overlay
        // A name KWin knows as an on-screen display: as a "normal" window, desktop effects
        // that round windows would cut its corners off and show the desktop there.
        WlrLayershell.namespace: "on-screen-display"
        WlrLayershell.keyboardFocus: TvState.steppedAside ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive

        TvRoot {
            id: tvRoot

            anchors.fill: parent
        }
    }

    // The screen stays on while a video plays.
    IdleInhibitor {
        window: win
        enabled: Player.playing && win.visible
    }
}
