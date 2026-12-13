pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The one volume: of where TV mode's sound goes (Settings -> TV -> Sound), the same in the
// menu, the video player and the music player. helpers/audio.py does the work.
Singleton {
    id: root

    // { name, label, volume, muted } once read.
    property var vol: ({})
    readonly property int level: root.vol.volume ?? 0
    // Like VLC: 0-200, past 100 boosts the output (helpers/audio.py MAX).
    readonly property int max: 200
    // Past this it stops once and warns; pressing louder again (while the warning shows)
    // goes on. Back at or under it, it warns again next time.
    readonly property int warnAt: 125
    property bool boostOk: false
    property bool warning: false

    // Any change from TV mode (the pop-up volume bar shows).
    signal poked

    onLevelChanged: if (root.level <= root.warnAt) root.boostOk = false

    // A step louder (1) or quieter (-1).
    function step(d: int): void {
        const now = root.level + root.pendingDelta;
        if (d > 0 && now + 5 > root.warnAt && !root.boostOk) {
            if (!root.warning) {
                root.warn();
                // Up to the line itself first (from 123, say).
                if (now < root.warnAt)
                    root.set("=" + root.warnAt);
                root.poked();
                return;
            }
            root.boostOk = true;
            root.warning = false;
        }
        root.set(d > 0 ? "+5" : "-5");
        root.poked();
    }

    // Straight to n % (clicking along a bar).
    function setTo(n: int): void {
        n = Math.max(0, Math.min(root.max, n));
        if (n > root.warnAt && !root.boostOk) {
            if (!root.warning) {
                root.warn();
                n = root.warnAt;
            } else {
                root.boostOk = true;
                root.warning = false;
            }
        }
        root.set("=" + n);
        root.poked();
    }

    function toggleMute(): void {
        root.set("mute");
        root.poked();
    }

    function warn(): void {
        root.warning = true;
        warnTimer.restart();
    }

    Timer {
        id: warnTimer

        interval: 5000
        onTriggered: root.warning = false
    }
    readonly property bool muted: root.vol.muted ?? false
    readonly property string mode: TvConfig.data.audioOutput ?? "display"
    readonly property string helper: (Quickshell.env("TV_PLUGIN_DIR") || "") + "/helpers/audio.py"

    // Presses that come in while the last one is still being applied add up.
    property int pendingDelta: 0
    property string pendingOther: ""

    // "" reads it; "+5" / "-5" / "=N" / "mute" change it.
    function set(arg: string): void {
        if (proc.running) {
            if (arg === "+5" || arg === "-5")
                root.pendingDelta += arg === "+5" ? 5 : -5;
            else if (arg)
                root.pendingOther = arg;
            return;
        }
        proc.command = ["python3", "-I", root.helper, "vol", root.mode, TvState.screenModel].concat(arg ? [arg] : []);
        proc.running = true;
    }

    onModeChanged: root.set("")

    // Read again once the TV is known and TV mode's sound has moved to it (at start it can
    // only see the PC's default output, at its own volume).
    Connections {
        target: TvState

        function onScreenModelChanged(): void {
            root.set("");
        }
    }

    Connections {
        target: Launcher

        function onSinkChanged(): void {
            root.set("");
        }
    }
    Component.onCompleted: root.set("")

    Process {
        id: proc

        onExited: {
            if (root.pendingOther) {
                const a = root.pendingOther;
                root.pendingOther = "";
                Qt.callLater(() => root.set(a));
            } else if (root.pendingDelta !== 0) {
                const d = root.pendingDelta;
                root.pendingDelta = 0;
                Qt.callLater(() => root.set((d > 0 ? "+" : "") + d));
            }
        }

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.vol = JSON.parse(text);
                } catch (e) {}
            }
        }
    }
}
