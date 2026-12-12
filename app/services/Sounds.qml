pragma Singleton

import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io

// Sound effects as you move around (Settings -> TV -> Sound effects). Moving, picking
// and going back use Caelestia's own sounds, from the installed shell (so they match the
// desktop's); the rest are TV mode's own in the same style (tools/make-sounds.py). Quiet
// over a video or a game. With TV_DRY_RUN (the test copy) nothing plays: `last` and
// `played` say what would have.
Singleton {
    id: root

    readonly property bool dry: (Quickshell.env("TV_DRY_RUN") || "") !== ""
    readonly property string shellSounds: "file://" + (Quickshell.env("CAELESTIA_SHELL_DIR") || (Quickshell.env("HOME") + "/.config/quickshell/caelestia")) + "/assets/sounds/"
    readonly property bool on: TvConfig.data.sounds && TvState.onScreen && !TvState.steppedAside && !Player.running && !TvState.booting

    property string last: ""
    property int played: 0
    property real lastMove: 0

    // The chime picked in Caelestia's settings (Settings -> Sounds), if any.
    property string chime: "Drip.wav"

    readonly property var effects: ({
            move: moveFx,
            select: selectFx,
            back: backFx,
            tab: tabFx,
            open: openFx,
            volume: volumeFx,
            warn: warnFx,
            error: errorFx,
            notify: notifyFx
        })

    function play(name: string): void {
        if (!root.on)
            return;
        // Holding a direction repeats fast: a tick at most every 45 ms.
        if (name === "move") {
            const now = Date.now();
            if (now - root.lastMove < 45)
                return;
            root.lastMove = now;
        }
        root.last = name;
        root.played++;
        if (!root.dry)
            root.effects[name]?.play();
    }

    // What a button press sounds like (TvRoot, before it acts on it).
    function forAction(a: string): void {
        switch (a) {
        case "up":
        case "down":
        case "left":
        case "right":
            root.play("move");
            break;
        case "accept":
            root.play("select");
            break;
        case "back":
            root.play("back");
            break;
        case "prevTab":
        case "nextTab":
        case "prevPage":
        case "nextPage":
            root.play("tab");
            break;
        }
    }

    Connections {
        target: Volume

        function onPoked(): void {
            root.play(Volume.warning ? "warn" : "volume");
        }
    }

    SoundEffect {
        id: moveFx

        source: root.shellSounds + "Effect_Tick.wav"
        volume: 0.25
    }

    SoundEffect {
        id: selectFx

        source: root.shellSounds + "Unlock.wav"
        volume: 0.9
    }

    SoundEffect {
        id: backFx

        source: root.shellSounds + "Lock.wav"
        volume: 0.7
    }

    SoundEffect {
        id: notifyFx

        source: root.shellSounds + "notifications/" + root.chime
        volume: 0.6
    }

    SoundEffect {
        id: tabFx

        source: Qt.resolvedUrl("../assets/sounds/tab.wav")
        volume: 0.6
    }

    SoundEffect {
        id: openFx

        source: Qt.resolvedUrl("../assets/sounds/open.wav")
        volume: 0.6
    }

    SoundEffect {
        id: volumeFx

        source: Qt.resolvedUrl("../assets/sounds/volume.wav")
        volume: 0.6
    }

    SoundEffect {
        id: warnFx

        source: Qt.resolvedUrl("../assets/sounds/warn.wav")
        volume: 0.6
    }

    SoundEffect {
        id: errorFx

        source: Qt.resolvedUrl("../assets/sounds/error.wav")
        volume: 0.6
    }

    // Caelestia's own settings file, for the chime picked there (a name, never a path).
    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/caelestia/shell.json"
        printErrors: false
        onLoaded: {
            try {
                const n = JSON.parse(text())?.audio?.sounds?.notificationSound ?? "";
                if (n && !n.includes("/"))
                    root.chime = n;
            } catch (e) {}
        }
    }
}
