import QtQuick
import qs.services
import qs.components

// A short note in the top right for a few seconds: a download finished, a game Steam
// was updating is ready. Several wait their turn. Laid out at 1920x1080.
Item {
    id: root

    property var queue: []
    property var shown: null
    // What's on the pill while it fades out too.
    property var last: null

    onShownChanged: if (root.shown) root.last = root.shown

    function show(text: string, icon: string): void {
        Sounds.buzz("notify"); // a buzz on the pad, no sound
        root.queue = root.queue.concat([{ text: text, icon: icon }]);
        if (!root.shown)
            root.next();
    }

    function next(): void {
        root.shown = root.queue[0] ?? null;
        root.queue = root.queue.slice(1);
        if (root.shown)
            stay.restart();
    }

    Connections {
        target: Downloads

        function onFinished(text: string, icon: string): void {
            root.show(text, icon);
        }
    }

    Connections {
        target: Power

        function onFailed(message: string): void {
            root.show(message, "error");
        }
    }

    Connections {
        target: Link

        function onSay(text: string, icon: string): void {
            root.show(text, icon);
        }
    }

    Timer {
        id: stay

        interval: 4500
        onTriggered: {
            root.shown = null;
            gap.restart();
        }
    }

    // A moment between two, so the second reads as new.
    Timer {
        id: gap

        interval: 400
        onTriggered: if (root.queue.length) root.next()
    }

    Rectangle {
        id: pill

        anchors.right: parent.right
        anchors.rightMargin: root.shown ? 96 : 60
        y: 124
        width: row.implicitWidth + 48
        height: 64
        radius: 32
        color: Qt.alpha(Colours.palette.m3surfaceContainerHigh, 0.97)
        opacity: root.shown ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 220
            }
        }

        Behavior on anchors.rightMargin {
            Anim {
                type: Anim.FastSpatial
            }
        }

        Row {
            id: row

            anchors.centerIn: parent
            spacing: 14

            Symbol {
                anchors.verticalCenter: parent.verticalCenter
                text: root.last?.icon ?? "download_done"
                fill: 1
                size: 28
                color: Colours.palette.m3primary
            }

            TText {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 620)
                elide: Text.ElideRight
                text: root.last?.text ?? ""
                font.pixelSize: 20
                font.weight: 500
            }
        }
    }
}
