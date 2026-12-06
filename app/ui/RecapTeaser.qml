import QtQuick
import qs.services
import qs.components

// December, on Home: your year's recap is ready. A watches it, B says later (asked
// again another day, until you've seen it; Settings turns this off).
TvPage {
    id: root

    readonly property bool overlay: true
    readonly property bool isChoice: true
    property real shown: 0
    property int choice: 0

    signal watch

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 240
    hints: []

    Component.onCompleted: shown = 1
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 240 : 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    function later(): void {
        Stats.data.recapTeased = Qt.formatDate(new Date(), "yyyy-MM-dd");
        Stats.write();
        root.closed();
    }

    function nav(a: string): bool {
        switch (a) {
        case "left":
        case "right":
            root.choice = a === "right" ? 1 : 0;
            return true;
        case "accept":
            if (root.choice === 0)
                root.watch();
            else
                root.later();
            return true;
        case "back":
            root.later();
            return true;
        }
        return true;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.55 * root.shown)

        MouseArea {
            anchors.fill: parent
            onClicked: root.later()
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: 860
        height: body.implicitHeight + 112
        radius: 40
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.14))
        opacity: root.shown
        scale: 0.94 + 0.06 * root.shown

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: body

            x: 56
            y: 56
            width: parent.width - 112
            spacing: 18

            Symbol {
                text: "auto_awesome"
                size: 52
                fill: 1
                color: Colours.palette.m3primary
            }

            TText {
                width: parent.width
                text: qsTr("Your %1 is wrapped up").arg(Stats.thisYear)
                font.pixelSize: 44
                font.weight: 800
                wrapMode: Text.WordWrap
            }

            TText {
                width: parent.width
                text: qsTr("Your top show, song and game, how much time it all took, and a few things you might not have noticed.")
                font.pixelSize: 21
                lineHeight: 1.25
                color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
                wrapMode: Text.WordWrap
            }

            Item {
                width: 1
                height: 10
            }

            Row {
                spacing: 16

                PillButton {
                    text: qsTr("See my recap")
                    primary: true
                    button: "accept"
                    focused: root.choice === 0
                    onClicked: root.watch()
                }

                PillButton {
                    text: qsTr("Later")
                    button: "back"
                    focused: root.choice === 1
                    onClicked: root.later()
                }
            }
        }
    }
}
