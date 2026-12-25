import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.components

// The desktop's notifications, in a panel from the right. A dismisses one (on the
// desktop too), X (or up to Clear all, then A) clears them all; each swipes away to the
// right. Nothing opens from here: that would leave TV mode.
TvPage {
    id: root

    readonly property bool overlay: true
    readonly property bool isNotifs: true
    // -1: the Clear all button.
    property int index: 0
    readonly property var items: DesktopNotifs.items
    // Ids swiping away (dismissed once their card is off the panel), and Clear all going.
    property var going: ({})
    property bool clearing: false

    function dismissOne(i: int): void {
        const n = root.items[i];
        if (n && !root.clearing)
            root.going = Object.assign({}, root.going, { [n.id]: true });
    }

    // Every card swipes away, one just after another, then they're cleared.
    function clearAll(): void {
        if (!root.items.length || root.clearing)
            return;
        root.clearing = true;
        clearTimer.interval = 300 + Math.min(root.items.length, 8) * 35;
        clearTimer.start();
    }

    Timer {
        id: clearTimer

        onTriggered: {
            DesktopNotifs.clearAll();
            root.clearing = false;
            root.going = {};
            root.index = 0;
        }
    }

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 260
    hints: root.items.length > 0 ? [
        { button: "accept", label: root.index < 0 ? qsTr("Clear all") : qsTr("Dismiss") },
        { button: "x", label: qsTr("Clear all") },
        { button: "back", label: qsTr("Close") }
    ] : [{ button: "back", label: qsTr("Close") }]

    property real shown: 0

    Component.onCompleted: shown = 1
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 260 : 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    onItemsChanged: if (root.index >= 0 || !root.items.length) root.index = Math.max(0, Math.min(root.index, root.items.length - 1))

    function ago(t: real): string {
        const s = Math.max(0, (Date.now() - t) / 1000);
        if (s < 60)
            return qsTr("now");
        if (s < 3600)
            return qsTr("%1 min").arg(Math.floor(s / 60));
        if (s < 86400)
            return qsTr("%1 h").arg(Math.floor(s / 3600));
        return qsTr("%1 d").arg(Math.floor(s / 86400));
    }

    function iconFor(n: var): string {
        if (n.image)
            return n.image.startsWith("/") ? "file://" + n.image : n.image;
        if (n.appIcon)
            return n.appIcon.startsWith("/") ? "file://" + n.appIcon : Quickshell.iconPath(n.appIcon, true);
        return "";
    }

    function nav(a: string): bool {
        switch (a) {
        case "up":
            root.index = Math.max(root.items.length ? -1 : 0, root.index - 1);
            return true;
        case "down":
            root.index = Math.min(root.items.length - 1, root.index + 1);
            return true;
        case "accept":
            if (root.index < 0)
                root.clearAll();
            else
                root.dismissOne(root.index);
            return true;
        case "x":
            root.clearAll();
            return true;
        case "left":
        case "right":
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.4 * root.shown)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    Rectangle {
        id: panel

        width: 600
        height: parent.height - 48
        y: 24
        x: parent.width - (width + 24) * root.shown
        radius: 32
        color: Colours.palette.m3surfaceContainer

        MouseArea {
            anchors.fill: parent
        }

        Row {
            id: head

            x: 32
            y: 30
            spacing: 14

            TText {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Notifications")
                font.pixelSize: 30
                font.weight: 600
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.items.length > 0
                width: Math.max(34, countText.implicitWidth + 18)
                height: 34
                radius: 17
                color: Colours.palette.m3primaryContainer

                TText {
                    id: countText

                    anchors.centerIn: parent
                    text: root.items.length
                    font.pixelSize: 17
                    font.weight: 600
                    color: Colours.palette.m3onPrimaryContainer
                }
            }
        }

        // Clear all (mouse).
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 24
            y: 28
            visible: root.items.length > 0
            width: clearText.implicitWidth + 36
            height: 44
            radius: 22
            color: clearArea.containsMouse || root.index < 0 ? Qt.alpha(Colours.palette.m3onSurface, 0.14) : Qt.alpha(Colours.palette.m3onSurface, 0.06)

            FocusRing {
                anchors.fill: parent
                radius: parent.radius
                gap: 2
                shown: root.index < 0
            }

            TText {
                id: clearText

                anchors.centerIn: parent
                text: qsTr("Clear all")
                font.pixelSize: 17
                font.weight: 500
            }

            MouseArea {
                id: clearArea

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.clearAll()
            }
        }

        Column {
            anchors.centerIn: parent
            visible: root.items.length === 0
            spacing: 14

            Symbol {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "notifications_off"
                size: 56
                color: Qt.alpha(Colours.palette.m3onSurface, 0.4)
            }

            TText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("All caught up")
                font.pixelSize: 22
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }
        }

        ScrollFade {
            view: list
            base: panel.color
            atTop: true
        }

        ScrollFade {
            view: list
            base: panel.color
        }

        Hints {
            anchors.right: parent.right
            anchors.rightMargin: 32
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24
            showHome: false
            hints: root.hints
        }

        ListView {
            id: list

            // 6 px around the cards inside the clip, for the focus ring.
            x: 10
            y: 94
            width: parent.width - 20
            height: parent.height - y - 72
            leftMargin: 6
            rightMargin: 6
            topMargin: 6
            bottomMargin: 6
            clip: true
            spacing: 10
            // A count, not the rows: a change updates them in place instead of rebuilding
            // the list, which jumped back to the top.
            model: root.items.length

            // Rows added or gone: stay where you were.
            Connections {
                target: root

                function onItemsChanged(): void {
                    const y = list.contentY;
                    Qt.callLater(() => list.contentY = Math.max(list.originY, Math.min(y, list.originY + list.contentHeight - list.height)));
                }
            }
            currentIndex: root.index
            highlight: Item {}
            highlightFollowsCurrentItem: true
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: 110
            preferredHighlightEnd: height - 130
            highlightMoveDuration: 280
            boundsBehavior: Flickable.StopAtBounds

            displaced: Transition {
                NumberAnimation {
                    property: "y"
                    duration: 300
                    easing.type: Easing.OutCubic
                }
            }

            delegate: Rectangle {
                id: card

                readonly property var modelData: root.items[index] ?? ({})
                required property int index
                readonly property bool on: root.index === index
                readonly property string nid: String(modelData.id ?? "")
                readonly property bool swiping: root.clearing || !!root.going[nid]
                property real slide: 0

                // The row shows the next notification once this one is gone: back in place.
                onNidChanged: {
                    swipe.stop();
                    slide = 0;
                }
                onSwipingChanged: if (swiping) swipe.start()

                SequentialAnimation {
                    id: swipe

                    PauseAnimation {
                        duration: root.clearing ? Math.min(card.index, 8) * 35 : 0
                    }
                    NumberAnimation {
                        target: card
                        property: "slide"
                        to: card.width + 60
                        duration: 260
                        easing.type: Easing.InCubic
                    }
                    ScriptAction {
                        script: if (!root.clearing) DesktopNotifs.dismiss(card.nid)
                    }
                }

                transform: Translate {
                    x: card.slide
                }
                opacity: 1 - Math.min(1, card.slide / card.width)
                width: list.width - 12
                height: Math.max(96, body.y + body.height + 18)
                radius: 22
                color: on ? Qt.alpha(Colours.palette.m3onSurface, 0.1) : Qt.alpha(Colours.palette.m3onSurface, 0.04)

                FocusRing {
                    anchors.fill: parent
                    radius: 22
                    shown: card.on && Input.mode !== "mouse"
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: if (TvConfig.data.hoverFocus) root.index = card.index
                }

                IconImage {
                    id: icon

                    x: 18
                    y: 20
                    implicitSize: 44
                    source: root.iconFor(card.modelData)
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
                    size: 32
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
                }

                TText {
                    id: app

                    x: 78
                    y: 16
                    width: parent.width - x - 70
                    elide: Text.ElideRight
                    text: card.modelData.appName + "  ·  " + root.ago(card.modelData.time)
                    font.pixelSize: 15
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                }

                TText {
                    id: summary

                    x: 78
                    y: app.y + app.height + 2
                    width: parent.width - x - 70
                    elide: Text.ElideRight
                    text: card.modelData.summary
                    font.pixelSize: 20
                    font.weight: 600
                }

                TText {
                    id: body

                    x: 78
                    y: summary.y + summary.height + 2
                    width: parent.width - x - 24
                    visible: text !== ""
                    height: text ? implicitHeight : 0
                    text: card.modelData.body
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    font.pixelSize: 17
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
                }

                // Dismiss (mouse).
                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    y: 14
                    width: 44
                    height: 44
                    radius: 22
                    visible: card.on
                    color: xArea.containsMouse ? Qt.alpha(Colours.palette.m3onSurface, 0.14) : "transparent"

                    Symbol {
                        anchors.centerIn: parent
                        text: "close"
                        size: 24
                    }

                    MouseArea {
                        id: xArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.dismissOne(card.index)
                    }
                }
            }
        }
    }
}
