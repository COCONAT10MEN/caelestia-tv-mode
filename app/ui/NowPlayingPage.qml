import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components

// Now playing, full screen: big cover over its own blurred colours, the song, a
// progress bar and the controls. Works for your music and for another app's player.
//   A play/pause · ◀ ▶ previous/next · LB/RB seek 10 s · X shuffle · Y repeat
TvPage {
    id: root

    readonly property var now: Music.now
    // Focused control: 0 shuffle, 1 previous, 2 play/pause, 3 next, 4 repeat
    property int control: 2
    readonly property var controls: [
        { id: "shuffle", icon: "shuffle", shown: root.now?.ours ?? false, on: Music.shuffle },
        { id: "prev", icon: "skip_previous", shown: root.now?.canPrev ?? false },
        { id: "toggle", icon: root.now?.playing ? "pause" : "play_arrow", shown: true, big: true },
        { id: "next", icon: "skip_next", shown: root.now?.canNext ?? false },
        { id: "repeat", icon: Music.repeat === "one" ? "repeat_one" : "repeat", shown: root.now?.ours ?? false, on: Music.repeat !== "off" }
    ]

    backdrop: now?.cover ?? ""
    readonly property bool softBackdrop: true
    scrim: "page"
    backLabel: qsTr("Back")
    hints: [
        { button: "accept", label: root.controls[root.control]?.id === "toggle" ? (root.now?.playing ? qsTr("Pause") : qsTr("Play")) : qsTr("Select") },
        { button: "x", label: qsTr("Shuffle") },
        { button: "details", label: qsTr("Repeat") },
        { button: "back", label: qsTr("Back") }
    ].filter(h => (h.button !== "x" && h.button !== "details") || (root.now?.ours ?? false))

    // Nothing left to show: back to where it was opened.
    onNowChanged: if (!now) root.closed()

    function run(id: string): void {
        switch (id) {
        case "toggle":
            Music.toggle();
            break;
        case "prev":
            Music.previous();
            break;
        case "next":
            Music.next();
            break;
        case "shuffle":
            Music.setShuffle(!Music.shuffle);
            break;
        case "repeat":
            Music.cycleRepeat();
            break;
        }
    }

    function step(dir: int): void {
        for (let k = root.control + dir; k >= 0 && k < root.controls.length; k += dir)
            if (root.controls[k].shown) {
                root.control = k;
                return;
            }
    }

    function nav(a: string): bool {
        switch (a) {
        case "left":
            root.step(-1);
            return true;
        case "right":
            root.step(1);
            return true;
        case "accept":
            root.run(root.controls[root.control].id);
            return true;
        case "prevPage":
        case "prevTab":
            Music.seek(-10);
            return true;
        case "nextPage":
        case "nextTab":
            Music.seek(10);
            return true;
        case "x":
            if (root.now?.ours)
                Music.setShuffle(!Music.shuffle);
            return true;
        case "details":
            if (root.now?.ours)
                Music.cycleRepeat();
            return true;
        case "up":
        case "down":
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.35)
    }

    ClippingRectangle {
        id: art

        x: 180
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -10
        width: 600
        height: 600
        radius: 40
        color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

        Image {
            anchors.fill: parent
            source: root.now?.cover ?? ""
            sourceSize.width: Math.ceil(600 * root.pixelScale)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }

    Symbol {
        anchors.centerIn: art
        visible: !(root.now?.cover)
        text: "music_note"
        size: 160
        color: Qt.alpha(Colours.palette.m3onSurface, 0.5)
    }

    Column {
        x: art.x + art.width + 100
        anchors.verticalCenter: art.verticalCenter
        width: 1920 - x - 160
        spacing: 12

        TText {
            text: (root.now?.playing ? qsTr("NOW PLAYING") : qsTr("PAUSED")) + " · " + (root.now?.source ?? "").toUpperCase()
            font.pixelSize: 16
            font.weight: 700
            font.letterSpacing: 1.6
            color: Colours.palette.m3primary
        }

        TText {
            width: parent.width
            text: root.now?.title ?? ""
            wrapMode: Text.Wrap
            maximumLineCount: 2
            font.pixelSize: 64
            font.weight: 700
            font.letterSpacing: -1.4
        }

        TText {
            width: parent.width
            text: [root.now?.artist ?? "", root.now?.album ?? ""].filter(x => x).join(" · ")
            font.pixelSize: 26
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
        }

        Item {
            width: 1
            height: 30
        }

        // Progress
        Item {
            width: parent.width
            height: 50
            visible: (root.now?.length ?? 0) > 0

            Rectangle {
                width: parent.width
                height: 8
                radius: 4
                color: Qt.alpha(Colours.palette.m3onSurface, 0.16)

                Rectangle {
                    width: parent.width * Math.min(1, (root.now?.position ?? 0) / Math.max(1, root.now?.length ?? 1))
                    height: parent.height
                    radius: 4
                    color: Colours.palette.m3primary

                    Behavior on width {
                        NumberAnimation {
                            duration: 500
                        }
                    }
                }
            }

            TText {
                y: 20
                text: Music.time(root.now?.position ?? 0)
                font.pixelSize: 18
                color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
            }

            TText {
                y: 20
                anchors.right: parent.right
                text: Music.time(root.now?.length ?? 0)
                font.pixelSize: 18
                color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
            }
        }

        Item {
            width: 1
            height: 16
        }

        // Controls
        Row {
            spacing: 26

            Repeater {
                model: root.controls

                Item {
                    id: ctl

                    required property var modelData
                    required property int index
                    readonly property bool on: root.control === index

                    visible: modelData.shown
                    width: modelData.big ? 112 : 80
                    height: 112

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width
                        height: width
                        radius: width / 2
                        color: ctl.modelData.big ? Colours.palette.m3primary : ctl.modelData.on ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, ctl.on ? 0.16 : 0.08)
                        scale: ctl.on ? 1.08 : 1

                        Behavior on scale {
                            Anim {
                                type: Anim.FastSpatial
                            }
                        }

                        Behavior on color {
                            CAnim {}
                        }

                        FocusRing {
                            anchors.fill: parent
                            radius: width / 2
                            gap: 3
                            shown: ctl.on
                        }

                        Symbol {
                            anchors.centerIn: parent
                            text: ctl.modelData.icon
                            fill: 1
                            size: ctl.modelData.big ? 56 : 38
                            color: ctl.modelData.big ? Colours.palette.m3onPrimary : ctl.modelData.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.control = ctl.index;
                            root.run(ctl.modelData.id);
                        }
                    }
                }
            }
        }

        // Up next (yours only)
        Column {
            visible: (root.now?.ours ?? false) && Music.queue.length > 1
            topPadding: 40
            spacing: 6

            TText {
                text: qsTr("UP NEXT")
                font.pixelSize: 14
                font.weight: 700
                font.letterSpacing: 1.4
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }

            TText {
                text: {
                    const q = Music.queue;
                    if (!q.length || Music.index < 0)
                        return "";
                    // In shuffle the next song isn't known ahead.
                    if (Music.shuffle)
                        return qsTr("Shuffled");
                    const n = q[(Music.index + 1) % q.length];
                    return Music.index + 1 < q.length || Music.repeat === "all" ? [n.title, n.artist].filter(x => x).join(" · ") : qsTr("Nothing: this is the last song");
                }
                font.pixelSize: 20
                color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
            }
        }
    }
}
