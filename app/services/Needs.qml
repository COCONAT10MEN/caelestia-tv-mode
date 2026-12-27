pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The programs features need that aren't installed (helpers/needs.py), and installing them.
Singleton {
    id: root

    property var missing: []
    property bool can: false
    // Known by now (the first look takes a moment).
    property bool checked: false
    // "", "declined", "failed" or "busy": how the last try went.
    property string error: ""
    readonly property bool installing: proc.running && proc.install
    // Asked already, and "Not now": only what's missing since then is asked about again.
    readonly property bool ask: root.missing.some(x => !(TvConfig.data.needsSkipped ?? "").split(" ").includes(x))

    // What goes missing with it, in a few words.
    readonly property var uses: ({
        "sdl3": qsTr("controllers"),
        "python-gobject": qsTr("games and other apps in front of TV mode"),
        "mpv": qsTr("playing videos"), "mpvqt": qsTr("playing videos"), "cmake": qsTr("playing videos"), "ninja": qsTr("playing videos"), "gcc": qsTr("playing videos"), "extra-cmake-modules": qsTr("playing videos"),
        "ffmpeg": qsTr("downloads and lengths"), "ffmpegthumbnailer": qsTr("episode pictures"),
        "yt-dlp": qsTr("web videos and trailers"),
        "chromaprint": qsTr("Skip intro and Skip credits by listening")
    })
    readonly property var lost: [...new Set(root.missing.map(x => root.uses[x] ?? x))]

    function check(): void {
        if (!proc.running)
            root.run(false);
    }
    function install(): void {
        if (proc.running)
            return;
        // The system's password box comes up in front.
        TvState.steppedAside = true;
        root.run(true);
    }
    function skip(): void {
        TvConfig.data.needsSkipped = root.missing.join(" ");
    }
    function run(install: bool): void {
        proc.install = install;
        root.error = "";
        proc.command = ["python3", "-I", SourcePlugins.pluginDir + "/helpers/needs.py", install ? "install" : "check"];
        proc.running = true;
    }

    Component.onCompleted: if (SourcePlugins.pluginDir) root.check()

    Process {
        id: proc

        property bool install: false

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    root.missing = r.missing;
                    root.can = r.can;
                    root.error = r.error;
                } catch (e) {
                    root.error = proc.install ? "failed" : "";
                }
            }
        }
        onExited: {
            root.checked = true;
            if (!proc.install)
                return;
            TvState.steppedAside = false;
            Skips.missing = root.missing.includes("chromaprint") ? "chromaprint" : "";
            Input.reread();
            // The player is made here once its parts are in.
            Quickshell.execDetached(["nice", "-n", "10", SourcePlugins.pluginDir + "/bin/tv-player", "build"]);
        }
    }
}
