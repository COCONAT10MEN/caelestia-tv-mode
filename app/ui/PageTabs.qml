import QtQuick
import qs.services
import qs.components

// A page's own tabs ([{ id, label, icon }]), with LB / RB on either side (Settings, Edit).
Row {
    id: root

    property var tabs: []
    property int current: 0
    property bool focused: false

    signal step(int d)
    signal picked(int i)

    spacing: 14

    Side {
        button: "prevTab"
        onTapped: root.step(-1)
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Repeater {
            model: root.tabs

            Rectangle {
                id: pill

                required property var modelData
                required property int index
                readonly property bool on: root.current === index

                // (Snug: ten tabs fit between the Tab buttons.)
                width: row.implicitWidth + 26
                height: 56
                radius: 28
                color: on ? Colours.palette.m3primary : area.containsMouse ? Qt.alpha(Colours.palette.m3onSurface, 0.08) : "transparent"

                Behavior on color {
                    CAnim {}
                }

                FocusRing {
                    anchors.fill: parent
                    radius: 32
                    shown: pill.on && root.focused
                }

                Row {
                    id: row

                    anchors.centerIn: parent
                    spacing: 8

                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: pill.modelData.icon
                        size: 24
                        fill: pill.on ? 1 : 0
                        color: pill.on ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        opacity: pill.on ? 1 : 0.75
                    }

                    TText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: pill.modelData.label
                        font.pixelSize: 17
                        font.weight: pill.on ? 600 : 500
                        color: pill.on ? Colours.palette.m3onPrimary : Qt.alpha(Colours.palette.m3onSurface, 0.75)
                    }
                }

                // Something new in it.
                Rectangle {
                    visible: !!pill.modelData.badge
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    y: 8
                    width: 10
                    height: 10
                    radius: 5
                    color: pill.on ? Colours.palette.m3onPrimary : Colours.palette.m3primary
                }

                MouseArea {
                    id: area

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(pill.index)
                }
            }
        }
    }

    Side {
        button: "nextTab"
        onTapped: root.step(1)
    }

    component Side: ButtonGlyph {
        signal tapped

        anchors.verticalCenter: parent.verticalCenter
        size: 28
        opacity: TvConfig.data.showHints ? 1 : 0

        MouseArea {
            anchors.fill: parent
            anchors.margins: -8
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.tapped()
        }
    }
}
