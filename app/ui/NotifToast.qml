import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.components

// A desktop notification, shown for a moment under the clock while you're browsing
// (never over a game or a video: `allowed` is off then). Clicking it opens the list.
Item {
    id: root

    property bool allowed: true
    property var current: null
    property var queue: []

    signal open

    width: 520
    height: card.height

    function iconFor(n: var): string {
        if (!n)
            return "";
        if (n.image)
            return n.image.startsWith("/") ? "file://" + n.image : n.image;
        if (n.appIcon)
            return n.appIcon.startsWith("/") ? "file://" + n.appIcon : Quickshell.iconPath(n.appIcon, true);
        return "";
    }

    function next(): void {
        if (root.current || root.queue.length === 0 || !root.allowed)
            return;
        root.current = root.queue[0];
        root.queue = root.queue.slice(1);
        card.shown = 1;
        stay.restart();
    }

    onAllowedChanged: {
        // Started a game or a video: whatever was waiting is in the list already.
        if (!root.allowed) {
            root.queue = [];
            card.shown = 0;
        } else {
            root.next();
        }
    }

    Connections {
        target: DesktopNotifs

        function onArrived(n: var): void {
            if (!root.allowed)
                return;
            root.queue = root.queue.concat([n]).slice(-3);
            root.next();
        }

        // Dismissed from the list while it's showing.
        function onItemsChanged(): void {
            if (root.current && !DesktopNotifs.items.some(n => n.id === root.current.id))
                card.shown = 0;
        }
    }

    Timer {
        id: stay

        interval: 5500
        onTriggered: card.shown = 0
    }

    Rectangle {
        id: card

        property real shown: 0

        width: parent.width
        height: Math.max(88, text.y + text.height + 18)
        radius: 26
        color: Colours.palette.m3surfaceContainerHigh
        opacity: shown
        visible: shown > 0
        y: -16 * (1 - shown)

        onShownChanged: {
            if (shown === 0 && root.current) {
                root.current = null;
                Qt.callLater(root.next);
            }
        }

        Behavior on shown {
            NumberAnimation {
                duration: 320
                easing.type: Easing.OutCubic
            }
        }

        IconImage {
            id: icon

            x: 18
            y: 20
            implicitSize: 44
            source: root.iconFor(root.current)
            visible: source !== "" && status === Image.Ready
        }

        Symbol {
            x: 18
            y: 20
            width: 44
            height: 44
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            visible: !icon.visible
            text: "notifications"
            size: 30
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }

        Column {
            id: text

            x: 78
            y: 18
            width: parent.width - x - 22
            spacing: 2

            TText {
                width: parent.width
                elide: Text.ElideRight
                text: root.current?.appName ?? ""
                font.pixelSize: 15
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }

            TText {
                width: parent.width
                elide: Text.ElideRight
                text: root.current?.summary ?? ""
                font.pixelSize: 20
                font.weight: 600
            }

            TText {
                width: parent.width
                visible: text !== ""
                text: root.current?.body ?? ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: 17
                color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                card.shown = 0;
                root.open();
            }
        }
    }
}
