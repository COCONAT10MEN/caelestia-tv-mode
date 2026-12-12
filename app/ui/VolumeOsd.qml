import QtQuick
import qs.services
import qs.components

// The volume for a moment whenever TV mode changes it (the volume keys anywhere, a
// player, the menu): top centre, over everything. Past 125 % it says why it stopped.
// Laid out at 1920x1080.
Item {
    id: root

    property bool open: false

    Connections {
        target: Volume

        function onPoked(): void {
            root.open = true;
            hide.restart();
        }
    }

    Timer {
        id: hide

        interval: 1800
        // (Stays while the warning does.)
        onTriggered: Volume.warning ? hide.restart() : root.open = false
    }

    Rectangle {
        id: pill

        anchors.horizontalCenter: parent.horizontalCenter
        y: root.open ? 44 : 16
        width: col.implicitWidth + 56
        height: col.implicitHeight + 32
        radius: Math.min(height / 2, 32)
        color: Qt.alpha(Colours.palette.m3surfaceContainerHigh, 0.96)
        opacity: root.open ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 180
            }
        }

        Behavior on y {
            Anim {
                type: Anim.FastSpatial
            }
        }

        Column {
            id: col

            anchors.centerIn: parent
            spacing: 12

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 18

                Symbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Volume.muted || Volume.level === 0 ? "volume_off" : Volume.level < 50 ? "volume_down" : "volume_up"
                    fill: 1
                    size: 30
                    color: Volume.level > Volume.warnAt && !Volume.muted ? Colours.palette.m3error : Colours.palette.m3primary
                }

                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 420
                    height: 12

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.16)
                    }

                    Rectangle {
                        width: Math.max(parent.height, parent.width * Math.min(1, Volume.level / Volume.max))
                        height: parent.height
                        radius: height / 2
                        color: Volume.muted ? Qt.alpha(Colours.palette.m3onSurface, 0.4) : Volume.level > Volume.warnAt ? Colours.palette.m3error : Colours.palette.m3primary

                        Behavior on width {
                            Anim {}
                        }
                    }

                    // 100 % (past it is boost) and 125 % (past it, a warning first).
                    Repeater {
                        model: [100, Volume.warnAt]

                        Rectangle {
                            required property int modelData

                            x: parent.width * modelData / Volume.max - 1
                            anchors.verticalCenter: parent.verticalCenter
                            width: 2
                            height: parent.height + 12
                            radius: 1
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.45)
                        }
                    }
                }

                TText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 84
                    text: Volume.muted ? qsTr("Muted") : Volume.level + "%"
                    font.pixelSize: 24
                    font.weight: 600
                }
            }

            TText {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: Volume.warning
                text: qsTr("Past 125% can crackle or strain your speakers · press again to go louder")
                font.pixelSize: 18
                color: Colours.palette.m3error
            }
        }
    }
}
