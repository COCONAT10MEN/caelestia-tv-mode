import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import qs.services
import qs.components.misc
import "updater"

// Caelestia TV Mode, the part that lives in the shell. It is small on purpose:
// TV mode itself is a separate process (bin/tv-mode), so a heavy game, video or
// crash on the TV can never take the desktop shell down with it. This file:
//   * adds the TV Mode page to Settings (patch.py, re-applied after updates),
//   * owns the shortcut (Meta+Alt+T by default) that opens or closes TV mode on
//     the screen you are working on, plus Meta+T+V (hold Meta, press T, then V)
//     through the KDE Key Chords add-on, which it installs and keeps running,
//   * opens TV mode when the chosen TV is connected or switched on.
Scope {
    id: root

    readonly property string pluginDir: decodeURIComponent(Qt.resolvedUrl(".").toString().replace(/^file:\/\//, "")).replace(/\/$/, "")
    readonly property string tvBin: root.pluginDir + "/bin/tv-mode"

    function restartShell(): void {
        Quickshell.execDetached(["sh", root.pluginDir + "/restart-shell.sh", Quickshell.shellPath("shell.qml")]);
    }

    function handle(output: string): void {
        const result = output.trim();
        if (result === "PATCHED") {
            console.info("[caelestia-tv-mode] added the TV Mode page to Settings, restarting the shell");
            root.restartShell();
        } else if (result === "OK") {
            console.info("[caelestia-tv-mode] Settings page already in place");
        } else {
            // TV mode and its shortcut still work; only the Settings page is missing.
            console.warn("[caelestia-tv-mode] " + result);
            Toaster.toast(qsTr("TV Mode"), qsTr("Caelestia changed in its last update, so the TV Mode page is missing from Settings for now. TV mode itself still works. Checking for a fix..."), "warning");
            updater.checkNow();
            if (result.startsWith("FAILED+RELOAD"))
                root.restartShell();
        }
    }

    Process {
        running: true
        command: ["python3", "-I", root.pluginDir + "/patch.py", "apply", Quickshell.shellDir]
        stdout: StdioCollector {
            onStreamFinished: root.handle(text)
        }
    }

    // ------------------------------------------------------------------ settings

    property var cfg: ({})

    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/caelestia/tv-mode.json"
        watchChanges: true
        printErrors: false
        onLoaded: {
            try {
                root.cfg = JSON.parse(text() || "{}") ?? {};
            } catch (e) {
                root.cfg = {};
            }
        }
        onLoadFailed: root.cfg = {}
        onFileChanged: reload()
    }

    // ------------------------------------------------------------------ shortcut

    function focusedScreen(): string {
        return Kwin.cursorOutputName?.() || Kwin.focusedMonitor?.name || "";
    }

    CustomShortcut {
        name: "tvMode"
        description: qsTr("TV mode: open or close it on the focused screen")
        key: "Meta+Alt+T"
        onPressed: Quickshell.execDetached([root.tvBin, "toggle", root.focusedScreen()])
    }

    // Meta+T+V: KDE can't do this two-step shortcut on its own, so TV mode sets up the
    // free KDE Key Chords add-on (bin/key-chords-setup). Offline? It tries again later.
    Process {
        id: chordSetup

        running: true
        command: ["sh", root.pluginDir + "/bin/key-chords-setup"]
        stdout: StdioCollector {
            onStreamFinished: {
                const result = text.trim();
                if (result === "INSTALLED") {
                    console.info("[caelestia-tv-mode] installed KDE Key Chords for Meta+T+V");
                    Toaster.toast(qsTr("TV Mode"), qsTr("Meta+T+V now opens TV mode: hold Meta, press T, then V. Meta+T and Meta+V on their own work as before."), "keyboard");
                } else if (result !== "READY") {
                    console.warn("[caelestia-tv-mode] Meta+T+V is not set up yet: " + result.replace(/^FAILED:/, ""));
                    chordRetry.start();
                }
            }
        }
    }

    Timer {
        id: chordRetry

        interval: 600000
        onTriggered: chordSetup.running = true
    }

    IpcHandler {
        target: "tvMode"

        function toggle(): void {
            Quickshell.execDetached([root.tvBin, "toggle", root.focusedScreen()]);
        }

        function open(screen: string): void {
            Quickshell.execDetached([root.tvBin, "open", screen || root.focusedScreen()]);
        }

        function close(): void {
            Quickshell.execDetached([root.tvBin, "close"]);
        }
    }

    // ------------------------------------------------------------------ TV connected

    function screenKey(s: var): string {
        return s && (s.model || s.serialNumber) ? `${s.model ?? ""}|${s.serialNumber ?? ""}` : "";
    }

    function isTv(s: var): bool {
        const name = root.cfg.outputName ?? "";
        if (name === "")
            return /^HDMI/i.test(s.name);
        if (s.name === name)
            return true;
        const edid = root.cfg.outputEdid ?? "";
        return edid !== "" && root.screenKey(s) === edid;
    }

    // Screens present last time; only a screen that appears (plugged in or
    // switched on) opens TV mode, never one that was already there when the
    // shell started, so restarting the shell does not throw you into TV mode.
    property var known: []

    // Compile the player's video module ahead of time (only when it is missing or out of
    // date), a little after the shell starts, so videos play inside TV mode from the start.
    Timer {
        running: true
        interval: 30000
        onTriggered: Quickshell.execDetached(["nice", "-n", "15", root.pluginDir + "/bin/tv-player", "build"])
    }

    Component.onCompleted: {
        root.known = Quickshell.screens.map(s => s.name);
        iconFile.setText(iconSvg);
        // TV mode had the TV's screen and isn't running any more (a crash, a reboot):
        // give the screen and the sound back to the desktop.
        Quickshell.execDetached(["sh", "-c", '"$0" running || { python3 -I "$1/helpers/tvscreen.py" release; python3 -I "$1/helpers/audio.py" restore; }', root.tvBin, root.pluginDir]);
    }

    Connections {
        target: Quickshell

        function onScreensChanged(): void {
            settle.restart();
        }
    }

    // Outputs flicker while a TV wakes up; wait for them to settle.
    Timer {
        id: settle

        interval: 1500
        onTriggered: {
            const now = Quickshell.screens;
            const added = now.filter(s => root.known.indexOf(s.name) < 0);
            root.known = now.map(s => s.name);
            if (root.cfg.autoStart === false)
                return;
            const tv = added.find(s => root.isTv(s));
            if (tv) {
                console.info("[caelestia-tv-mode] TV connected on " + tv.name + ", opening TV mode");
                Quickshell.execDetached([root.tvBin, "open", tv.name]);
            }
        }
    }

    // ------------------------------------------------------------------ controller

    // Settings -> TV: a controller turning on starts TV mode (on the TV, when one is
    // connected), and its logo button (Xbox / PS) opens it. Steam takes that button for
    // itself unless its "Guide button focuses Steam" option is off.
    function openForPad(always: bool): void {
        const tv = Quickshell.screens.find(s => root.isTv(s));
        if (!tv && !always)
            return;
        Quickshell.execDetached(["sh", "-c", '"$0" running || "$0" open "$1"', root.tvBin, tv ? tv.name : root.focusedScreen()]);
    }

    Process {
        id: padWatch

        running: (root.cfg.padStart ?? false) || (root.cfg.guideOpens ?? false)
        command: ["python3", "-I", root.pluginDir + "/helpers/gamepad.py", "--watch"]
        stdout: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (m.e === "added" && root.cfg.padStart)
                    root.openForPad(false);
                else if (m.e === "home" && m.k === "tap" && root.cfg.guideOpens)
                    root.openForPad(true);
            }
        }
    }

    // ------------------------------------------------------------------ icon

    // Generated from the live palette (see focus-aware-fullscreen for why).
    readonly property string glyphPath: "M162.9 189.3Q123.9 189.3 96.5 216.7Q69.1 244.2 69.1 283.1V757.8Q69.1 796.7 96.5 824.1Q123.9 851.5 162.9 851.5H797.1Q836.1 851.5 863.5 824.1Q890.9 796.7 890.9 757.8V283.1Q890.9 244.2 863.5 216.7Q836.1 189.3 797.1 189.3H647.3V155.4Q647.3 135.6 633.7 122.1Q620.1 108.5 600.4 108.5H359.6Q339.9 108.5 326.3 122.1Q312.7 135.6 312.7 155.4V189.3ZM162.9 283.1H797.1Q797.1 283.1 797.1 283.1Q797.1 283.1 797.1 283.1V757.8Q797.1 757.8 797.1 757.8Q797.1 757.8 797.1 757.8H162.9Q162.9 757.8 162.9 757.8Q162.9 757.8 162.9 757.8V283.1Q162.9 283.1 162.9 283.1Q162.9 283.1 162.9 283.1ZM162.9 283.1Q162.9 283.1 162.9 283.1Q162.9 283.1 162.9 283.1V757.8Q162.9 757.8 162.9 757.8Q162.9 757.8 162.9 757.8H797.4Q797.4 757.8 797.4 757.8Q797.4 757.8 797.4 757.8V283.1Q797.4 283.1 797.4 283.1Q797.4 283.1 797.4 283.1Z"

    function hex(c: color): string {
        const h = v => Math.round(v * 255).toString(16).padStart(2, "0");
        return "#" + h(c.r) + h(c.g) + h(c.b);
    }

    readonly property string iconSvg: {
        const fg = Colours.palette.m3onSecondaryContainer;
        return '<svg xmlns="http://www.w3.org/2000/svg" width="192" height="192" viewBox="0 0 48 48">'
            + '<path transform="translate(12.3725 35.6275) scale(0.024224 -0.024224)" fill="' + hex(fg) + '" d="' + glyphPath + '"/>'
            + '</svg>\n';
    }

    onIconSvgChanged: iconFile.setText(iconSvg)
    Component.onDestruction: Quickshell.execDetached(["rm", "-f", root.pluginDir + "/icon.svg"])

    FileView {
        id: iconFile

        path: root.pluginDir + "/icon.svg"
        printErrors: false
    }

    // Opt-in updates: asks before changing anything (see updater/update.sh).
    Updater {
        id: updater

        pluginDir: root.pluginDir
    }
}
