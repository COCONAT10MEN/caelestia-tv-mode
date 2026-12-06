import QtQuick
import qs.services
import qs.components

// Before a game that Steam lists without controller support, while you're on a
// controller: a small card asking whether to play anyway.
TvPage {
    id: root

    readonly property bool overlay: true
    property var game: null
    property int choice: 0
    property real shown: 0

    signal confirmed

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 220
    hints: [
        { button: "accept", label: qsTr("Select") },
        { button: "back", label: qsTr("Cancel") }
    ]

    Component.onCompleted: shown = 1
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 220 : 380
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    // Play goes ahead once this card is gone, so what opens next (the Steam account
    // card, the launch) isn't closed along with it.
    property bool go: false

    function pick(i: int): void {
        root.go = i === 0;
        root.closed();
    }

    Component.onDestruction: if (root.go) root.confirmed()

    function nav(a: string): bool {
        switch (a) {
        case "left":
            root.choice = 0;
            return true;
        case "right":
            root.choice = 1;
            return true;
        case "accept":
            root.pick(root.choice);
            return true;
        case "up":
        case "down":
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.5 * root.shown)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: 560
        height: col.height + 64
        radius: 36
        color: Colours.palette.m3surfaceContainer
        opacity: root.shown
        scale: 0.92 + 0.08 * root.shown

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: col

            anchors.horizontalCenter: parent.horizontalCenter
            y: 36
            width: parent.width - 72
            spacing: 18

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6

                Symbol {
                    text: "keyboard"
                    size: 52
                    color: Colours.palette.m3primary
                }

                Symbol {
                    text: "mouse"
                    size: 52
                    color: Colours.palette.m3primary
                }
            }

            TText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Keyboard and mouse needed")
                font.pixelSize: 28
                font.weight: 600
            }

            TText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: root.game?.title ?? ""
                font.pixelSize: 20
                color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14
                topPadding: 8

                PillButton {
                    text: qsTr("Play anyway")
                    primary: true
                    focused: root.choice === 0
                    onClicked: root.pick(0)
                }

                PillButton {
                    text: qsTr("Cancel")
                    button: "back"
                    focused: root.choice === 1
                    onClicked: root.pick(1)
                }
            }
        }
    }
}
