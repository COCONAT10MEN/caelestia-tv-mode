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

    function step(d: int): void {
        root.set(d > 0 ? "+5" : "-5");
    }

    onModeChanged: root.set("")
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
