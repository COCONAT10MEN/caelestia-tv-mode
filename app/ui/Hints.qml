import QtQuick
import qs.services
import qs.components

// Button hints, bottom right: the screen's own, then Hold Home: Desktop.
Row {
    id: root

    // [{ button: "accept", label: "Select" }, ...]
    property var hints: []

    spacing: 30

    Repeater {
        model: root.hints

        Row {
            id: hint

            required property var modelData

            spacing: 10

            ButtonGlyph {
                anchors.verticalCenter: parent.verticalCenter
                button: hint.modelData.button
                tint: Qt.alpha(Colours.palette.m3onSurface, 0.92)
            }

            TText {
                anchors.verticalCenter: parent.verticalCenter
                text: hint.modelData.label
                font.pixelSize: 18
                color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
            }
        }
    }

    Row {
        spacing: 10

        Rectangle {
            id: homeBox

            anchors.verticalCenter: parent.verticalCenter
            width: homeText.implicitWidth + 22
            height: 28
            radius: 8
            color: "transparent"
            border.width: 2
            border.color: Qt.alpha(Colours.palette.m3onSurface, 0.92)
            clip: true

            // Fills while Home is held, so the hold is visible.
            Rectangle {
                height: parent.height
                width: Input.homeDown ? parent.width : 0
                color: Colours.palette.m3primary
                opacity: 0.85

                Behavior on width {
                    NumberAnimation {
                        duration: Input.homeDown ? 800 : 150
                        easing.type: Input.homeDown ? Easing.Linear : Easing.OutQuad
                    }
                }
            }

            TText {
                id: homeText

                anchors.centerIn: parent
                text: Input.padType === "ps" ? qsTr("Hold PS") : qsTr("Hold Home")
                font.pixelSize: 13
                font.weight: 700
                color: Qt.alpha(Colours.palette.m3onSurface, 0.92)
            }
        }

        TText {
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Desktop")
            font.pixelSize: 18
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
        }
    }
}
