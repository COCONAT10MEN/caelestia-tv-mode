import QtQuick
import qs.services
import qs.components

// After a while with nothing pressed (Settings -> TV -> Screensaver), the screen goes
// black and the Caelestia logo drifts around it like the old DVD logo, changing colour
// each time it hits an edge. Anything wakes it, and that press does nothing else.
// Never over a video or a game. With "Sleep when idle" the PC sleeps after the
// screensaver has run that long, unless music is playing or something is downloading.
// Covers the whole screen; the logo is sized for 1080p times `s`.
Item {
    id: root

    property real s: 1
    // TvRoot: nothing on screen that should keep it away (a video, a game, the boot).
    property bool allowed: true
    property bool on: false
    property real since: 0

    readonly property int minutes: TvConfig.data.screensaver ?? 10
    readonly property int sleepAfter: TvConfig.data.idleSleep ?? 0

    function wake(): void {
        root.on = false;
        Input.lastActive = Date.now();
    }

    function start(): void {
        // From somewhere new each time, heading somewhere new.
        mark.x = Math.random() * (root.width - mark.width * root.s);
        mark.y = Math.random() * (root.height - mark.height * root.s);
        mark.vx = Math.random() < 0.5 ? -mark.speed : mark.speed;
        mark.vy = Math.random() < 0.5 ? -mark.speed : mark.speed;
        root.since = Date.now();
        root.on = true;
    }

    onAllowedChanged: if (!root.allowed) root.on = false

    // Idle long enough?
    Timer {
        running: TvState.onScreen && !root.on && root.allowed && root.minutes > 0
        repeat: true
        interval: 5000
        onTriggered: if (Date.now() - Input.lastActive > root.minutes * 60000) root.start()
    }

    // Sleep when idle.
    Timer {
        running: root.on && root.sleepAfter > 0
        repeat: true
        interval: 30000
        onTriggered: {
            if (Date.now() - root.since < root.sleepAfter * 60000 || Music.playing || Downloads.busy)
                return;
            // Back from sleep it counts again from then.
            root.since = Date.now();
            Power.sleep();
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: root.on ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: root.on ? 900 : 250
            }
        }

        // The mouse moving or clicking wakes it too.
        MouseArea {
            anchors.fill: parent
            enabled: root.on
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            property point at: Qt.point(-1, -1)
            onPositionChanged: mouse => {
                if (at.x >= 0 && Math.abs(mouse.x - at.x) + Math.abs(mouse.y - at.y) > 12)
                    root.wake();
                at = Qt.point(mouse.x, mouse.y);
            }
            onPressed: root.wake()
            onEnabledChanged: at = Qt.point(-1, -1)
        }

        Item {
            id: mark

            readonly property real speed: 150
            property real vx: speed
            property real vy: speed
            property real hue: 0.55
            readonly property color colour: Qt.hsla(mark.hue % 1, 0.72, 0.64, 1)

            width: 320
            height: 200
            scale: root.s
            transformOrigin: Item.TopLeft

            function bounce(): void {
                // The golden-ratio step: every colour well apart from the last.
                mark.hue += 0.618;
            }

            Logo {
                id: logo

                anchors.horizontalCenter: parent.horizontalCenter
                width: 150
                height: 106
                showBadge: false
                topColour: mark.colour
                bottomColour: mark.colour
            }

            TText {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                text: "Caelestia"
                font.pixelSize: 52
                font.weight: 700
                font.letterSpacing: -0.5
                color: mark.colour
            }
        }

        FrameAnimation {
            running: root.on && TvState.onScreen
            onTriggered: {
                const dt = Math.min(0.1, frameTime);
                let x = mark.x + mark.vx * root.s * dt, y = mark.y + mark.vy * root.s * dt;
                const maxX = root.width - mark.width * root.s, maxY = root.height - mark.height * root.s;
                let hit = false;
                if (x <= 0 || x >= maxX) {
                    mark.vx = -mark.vx;
                    x = Math.max(0, Math.min(maxX, x));
                    hit = true;
                }
                if (y <= 0 || y >= maxY) {
                    mark.vy = -mark.vy;
                    y = Math.max(0, Math.min(maxY, y));
                    hit = true;
                }
                if (hit)
                    mark.bounce();
                mark.x = x;
                mark.y = y;
            }
        }
    }
}
