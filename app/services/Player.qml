pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Runs the video player (bin/tv-player) as its own process on the TV. A video that
// overloads or crashes takes only the player down: TV mode comes straight back.
// The player reports positions on stdout; they go into History for Resume.
Singleton {
    id: root

    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""
    readonly property string runtime: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/caelestia-tv-mode"
    readonly property bool running: proc.running || waiting
    property var current: null
    property int serial: 0

    function play(playlist: var): void {
        if (!playlist?.items?.length || root.running)
            return;
        root.current = playlist.items[playlist.index ?? 0];
        playlist.autoplayNext = TvConfig.data.autoplayNext;
        playlist.dynamicColour = TvConfig.dynamicColour;
        playlist.accent = String(Colours.palette.m3primary);
        root.serial++;
        const path = `${root.runtime}/playlist-${root.serial}.json`;
        listFile.path = path;
        proc.command = [root.pluginDir + "/bin/tv-player", "run", TvState.screenName, path];
        root.waiting = true;
        // TV mode fades to black first; the player opens black and fades its video in,
        // so there's no cut between the two.
        TvState.curtain = true;
        // Starts once the playlist is on disk (onSaved).
        listFile.setText(JSON.stringify(playlist));
        History.played(root.current.id);
    }

    property bool waiting: false

    // Commands to the running player ("act pause", "quit").
    function send(line: string): void {
        if (proc.running)
            proc.write(line + "\n");
    }

    FileView {
        id: listFile

        printErrors: false
        atomicWrites: true
        onSaved: {
            if (!root.waiting)
                return;
            root.waiting = false;
            proc.running = true;
            // Hidden when the player says its window is up; this is only a fallback.
            handOver.restart();
        }
        onSaveFailed: {
            root.waiting = false;
            TvState.curtain = false;
        }
    }

    Process {
        id: proc

        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (m.e === "ready") {
                    handOver.stop();
                    TvState.steppedAside = true;
                } else if (m.e === "pos" && m.d > 0) {
                    History.update(m.id, { position: m.t, duration: m.d, lastPlayed: Math.floor(Date.now() / 1000), watched: m.t / m.d > 0.95 });
                } else if (m.e === "item") {
                    History.played(m.id);
                } else if (m.e === "done") {
                    History.update(m.id, { watched: true, position: 0, duration: m.d ?? 0, lastPlayed: Math.floor(Date.now() / 1000) });
                }
            }
        }
        onExited: {
            handOver.stop();
            root.current = null;
            Quickshell.execDetached(["sh", "-c", `rm -f '${root.runtime}'/playlist-*.json`]);
            // Back under the curtain (the player faded to black), then lift it.
            TvState.steppedAside = false;
            lift.restart();
        }
    }

    Timer {
        id: handOver

        interval: 6000
        onTriggered: if (proc.running) TvState.steppedAside = true
    }

    Timer {
        id: lift

        interval: 140
        onTriggered: TvState.curtain = false
    }
}
