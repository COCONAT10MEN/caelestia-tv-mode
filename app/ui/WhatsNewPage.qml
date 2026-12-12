import QtQuick
import qs.services
import qs.components

// The first time TV mode opens after an update: what's new in it (WhatsNew), as a card
// over Home like the tour's. A or B closes it, and it doesn't come back for this version.
TvPage {
    id: root

    readonly property bool overlay: true
    property real shown: 0

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 300
    hints: [{ button: "accept", label: qsTr("Got it") }]

    Component.onCompleted: shown = 1
    onLeave: {
        shown = 0;
        TvConfig.data.seenVersion = WhatsNew.version;
        TvConfig.save();
    }

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 260 : 480
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    function nav(a: string): bool {
        if (a === "accept" || a === "back")
            root.closed();
        return true;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.55 * root.shown)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    Rectangle {
        id: card

        anchors.horizontalCenter: parent.horizontalCenter
        y: (parent.height - height) / 2 + 40 * (1 - root.shown)
        width: 1120
        height: body.implicitHeight + 96
        radius: 40
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.12))
        opacity: root.shown
        border.width: 1
        border.color: Qt.alpha(Colours.palette.m3onSurface, 0.08)

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: body

            x: 56
            y: 48
            width: parent.width - 112
            spacing: 26

            Column {
                spacing: 6

                TText {
                    text: qsTr("WHAT'S NEW")
                    font.pixelSize: 16
                    font.weight: 700
                    font.letterSpacing: 2
                    color: Colours.palette.m3primary
                }

                TText {
                    text: WhatsNew.title
                    font.pixelSize: 44
                    font.weight: 700
                }
            }

            Repeater {
                model: WhatsNew.items

                Row {
                    id: item

                    required property var modelData

                    spacing: 22

                    Rectangle {
                        width: 60
                        height: 60
                        radius: 30
                        color: Colours.palette.m3primaryContainer

                        Symbol {
                            anchors.centerIn: parent
                            text: item.modelData.icon
                            fill: 1
                            size: 30
                            color: Colours.palette.m3onPrimaryContainer
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: body.width - 82
                        spacing: 4

                        TText {
                            text: item.modelData.title
                            font.pixelSize: 23
                            font.weight: 600
                        }

                        TText {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: item.modelData.text
                            font.pixelSize: 18
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.72)
                        }
                    }
                }
            }
        }
    }
}
