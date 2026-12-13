pragma Singleton

import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io

// Sound effects and controller vibration as you move around (Settings -> TV -> Sound
// effects / Controller vibration). Moving, picking and going back use Caelestia's own
// sounds, from the installed shell (so they match the desktop's); the rest are TV mode's
// own in the same style (tools/make-sounds.py). Sounds stay quiet over a video or a game,
// vibration over a game. With TV_DRY_RUN (the test copy) nothing plays or buzzes: `last`,
// `played` and `buzzed` say what would have.
Singleton {
    id: root

    readonly property bool dry: (Quickshell.env("TV_DRY_RUN") || "") !== ""
    readonly property string shellSounds: "file://" + (Quickshell.env("CAELESTIA_SHELL_DIR") || (Quickshell.env("HOME") + "/.config/quickshell/caelestia")) + "/assets/sounds/"
    readonly property bool allowed: TvConfig.data.sounds && TvState.onScreen && !TvState.steppedAside && !Player.running
    readonly property bool on: allowed && !TvState.booting
    readonly property bool rumbleOn: TvConfig.data.rumble && Input.usingPad && Input.pads > 0 && TvState.onScreen && !TvState.steppedAside

    // All effects, under the media's own volume (they were louder than a video at a normal
    // level), and never boosted: the effects play through the same output, so past 100%
    // they're turned down by just as much (the output's volume is cubic: 200% is 8x).
    readonly property real level: 0.35 * root.unboost
    // Known for the output the effects come out of: the one TV mode moved its sound to
    // (Launcher.sink; "" = the PC's default, left as it is).
    readonly property bool volumeKnown: Volume.vol.volume !== undefined && (TvConfig.data.audioOutput === "default" || Launcher.sinkKnown && (Launcher.sink === "" || Volume.vol.name === Launcher.sink))
    readonly property real unboost: Volume.level > 100 ? Math.pow(100 / Volume.level, 3) : 1
    // Asked for before the output's volume was read (the boot chime): played once it is.
    property var held: []

    property string last: ""
    property int played: 0
    property int buzzed: 0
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
            notify: notifyFx,
            boot: bootFx,
            shutdown: shutdownFx,
            profile: profileFx
        })

    // Vibration for each: steps of [low motor, high motor (0-65535), ms, pause after ms].
    readonly property var buzzes: ({
            move: [[0, 9000, 22, 0]],
            select: [[12000, 22000, 40, 0]],
            back: [[7000, 12000, 32, 0]],
            tab: [[5000, 18000, 28, 0]],
            open: [[10000, 18000, 35, 50], [10000, 22000, 45, 0]],
            volume: [[0, 8000, 20, 0]],
            warn: [[22000, 26000, 90, 60], [22000, 26000, 120, 0]],
            error: [[34000, 30000, 80, 50], [34000, 30000, 140, 0]],
            notify: [[6000, 16000, 60, 0]],
            boot: [[6000, 3000, 140, 0], [14000, 8000, 160, 0], [24000, 16000, 260, 0]],
            shutdown: [[26000, 14000, 160, 0], [12000, 6000, 160, 0], [5000, 2000, 160, 0]],
            profile: [[16000, 26000, 60, 70], [20000, 30000, 110, 0]]
        })

    function play(name: string): void {
        // Holding a direction repeats fast: a tick at most every 45 ms.
        if (name === "move") {
            const now = Date.now();
            if (now - root.lastMove < 45)
                return;
            root.lastMove = now;
        }
        root.buzz(name);
        if (!(name === "boot" || name === "shutdown" ? root.allowed : root.on))
            return;
        if (!root.volumeKnown && !heldTimer.fired) {
            root.held = root.held.concat([name]);
            heldTimer.start();
            return;
        }
        root.sound(name);
    }

    function sound(name: string): void {
        root.last = name;
        root.played++;
        if (name === "profile")
            selectFx.stop(); // the chord instead of the plain "pick"
        if (!root.dry)
            root.effects[name]?.go();
    }

    function buzz(name: string): void {
        const steps = root.buzzes[name];
        if (!steps || !root.rumbleOn)
            return;
        root.buzzed++;
        buzzer.steps = steps.slice();
        buzzer.next();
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

    // The controller is found a moment after the logo shows: its buzz then.
    property bool bootBuzzed: false

    Connections {
        target: Input

        function onPadsChanged(): void {
            if (TvState.booting && Input.pads > 0 && !root.bootBuzzed) {
                root.bootBuzzed = true;
                root.buzz("boot");
            }
        }
    }

    Connections {
        target: TvState

        function onExitRequested(): void {
            root.play("shutdown");
        }
    }

    // A vibration pattern, a step at a time.
    Timer {
        id: buzzer

        property var steps: []

        function next(): void {
            const s = buzzer.steps.shift();
            if (!s)
                return;
            if (!root.dry)
                Input.rumble(s[0], s[1], s[2]);
            buzzer.interval = s[2] + s[3];
            buzzer.restart();
        }

        onTriggered: next()
    }

    // Holding Home: a buzz that grows until the hold counts (0.8 s), then a thump.
    Timer {
        id: holdRamp

        property real from: 0

        interval: 90
        repeat: true
        running: Input.homeDown && root.rumbleOn
        onRunningChanged: from = Date.now()
        onTriggered: {
            const k = Math.min(1, (Date.now() - from) / 800);
            if (k < 1 && !root.dry)
                Input.rumble(Math.round(4000 + k * 22000), Math.round(2000 + k * 12000), 120);
        }
    }

    onVolumeKnownChanged: if (root.volumeKnown) root.playHeld()

    function playHeld(): void {
        const h = root.held;
        root.held = [];
        for (const n of h)
            root.sound(n);
    }

    // Not known in 3 s (the window helper never said where the sound went): those are
    // dropped rather than played at whatever the output is boosted to, and later ones play
    // at the level that was read.
    Timer {
        id: heldTimer

        property bool fired: false

        interval: 3000
        onTriggered: {
            fired = true;
            root.held = [];
        }
    }

    // Loads early; a sound asked for before it's loaded plays once it is.
    component Fx: SoundEffect {
        property bool want: false

        function go(): void {
            if (status === SoundEffect.Ready)
                play();
            else
                want = true;
        }

        onStatusChanged: if (want && status === SoundEffect.Ready) {
            want = false;
            play();
        }
    }

    Fx {
        id: moveFx

        source: root.shellSounds + "Effect_Tick.wav"
        volume: 0.25 * root.level
    }

    Fx {
        id: selectFx

        source: root.shellSounds + "Unlock.wav"
        volume: 0.9 * root.level
    }

    Fx {
        id: backFx

        source: root.shellSounds + "Lock.wav"
        volume: 0.7 * root.level
    }

    Fx {
        id: notifyFx

        source: root.shellSounds + "notifications/" + root.chime
        volume: 0.6 * root.level
    }

    Fx {
        id: tabFx

        source: Qt.resolvedUrl("../assets/sounds/tab.wav")
        volume: 0.6 * root.level
    }

    Fx {
        id: openFx

        source: Qt.resolvedUrl("../assets/sounds/open.wav")
        volume: 0.6 * root.level
    }

    Fx {
        id: volumeFx

        source: Qt.resolvedUrl("../assets/sounds/volume.wav")
        volume: 0.6 * root.level
    }

    Fx {
        id: warnFx

        source: Qt.resolvedUrl("../assets/sounds/warn.wav")
        volume: 0.6 * root.level
    }

    Fx {
        id: errorFx

        source: Qt.resolvedUrl("../assets/sounds/error.wav")
        volume: 0.6 * root.level
    }

    Fx {
        id: bootFx

        source: Qt.resolvedUrl("../assets/sounds/boot.wav")
        volume: 0.6 * root.level
    }

    Fx {
        id: shutdownFx

        source: Qt.resolvedUrl("../assets/sounds/shutdown.wav")
        volume: 0.6 * root.level
    }

    Fx {
        id: profileFx

        source: Qt.resolvedUrl("../assets/sounds/profile.wav")
        volume: 0.6 * root.level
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
