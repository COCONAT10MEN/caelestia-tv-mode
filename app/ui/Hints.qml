import QtQuick
import qs.services
import qs.components

// Button hints, bottom right: the screen's own, then Hold Home: Desktop. With the
// keyboard they show keys (Hold Esc), and each one can be clicked.
Row {
    id: root

    // [{ button: "accept", label: "Select" }, ...]
    property var hints: []
    // The "Hold Home: Desktop" reminder at the end.
    property bool showHome: true

    spacing: 30

    Repeater {
        model: root.hints

        Item {
            id: hint

            required property var modelData

            implicitWidth: hintRow.implicitWidth
            implicitHeight: hintRow.implicitHeight

            Row {
                id: hintRow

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
                    font.underline: hintArea.containsMouse
                    color: Qt.alpha(Colours.palette.m3onSurface, hintArea.containsMouse ? 1 : 0.75)
                }
            }

            MouseArea {
                id: hintArea

                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Input.send(hint.modelData.button, false)
            }
        }
    }

    Item {
        visible: root.showHome
        implicitWidth: homeRow.implicitWidth
        implicitHeight: homeRow.implicitHeight

        Row {
            id: homeRow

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

                // Fills while Home (or Esc) is held, so the hold is visible.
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
                    text: !Input.usingPad ? qsTr("Hold Esc") : Input.padType === "ps" ? qsTr("Hold PS") : qsTr("Hold Home")
                    font.pixelSize: 13
                    font.weight: 700
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.92)
                }
            }

            TText {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Desktop")
                font.pixelSize: 18
                font.underline: homeArea.containsMouse
                color: Qt.alpha(Colours.palette.m3onSurface, homeArea.containsMouse ? 1 : 0.75)
            }
        }

        MouseArea {
            id: homeArea

            anchors.fill: parent
            anchors.margins: -8
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Input.send("homeHold", false)
        }
    }
}
