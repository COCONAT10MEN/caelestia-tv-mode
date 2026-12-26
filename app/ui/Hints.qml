import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components

// Button hints: the screen's own, then Hold Home: Desktop (Power, on Caelestia TV OS). TopCorners puts them top right
// on every screen; popups have their own, on their card. With the
// keyboard they show keys (Hold Esc), and each one can be clicked. Settings can turn
// them off: then only the hold-to-leave key shows up, while it is being held.
Row {
    id: root

    // [{ button: "accept", label: "Select" }, ...]
    property var hints: []
    // The "Hold Home: Desktop" reminder at the end.
    property bool showHome: true
    readonly property bool tips: TvConfig.data.showHints

    spacing: 30

    Repeater {
        model: root.tips ? root.hints : []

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
                    color: Qt.alpha(Colours.palette.m3onSurface, hintArea.containsMouse ? 1 : 0.88)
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
        // (Always shows while Esc / Home is held: its progress.)
        visible: (root.showHome && root.tips && !Os.busy) || Input.homeDown || fill.progress > 0
        implicitWidth: homeRow.implicitWidth
        implicitHeight: homeRow.implicitHeight

        Row {
            id: homeRow

            spacing: 10

            // The key cap. Holding Home (or Esc) fills it from the left, inside its
            // rounded outline, and the label turns over to the fill's colour as it passes.
            Item {
                id: homeBox

                anchors.verticalCenter: parent.verticalCenter
                width: homeText.implicitWidth + 22
                height: 28

                ClippingRectangle {
                    id: fill

                    property real progress: Input.homeDown ? 1 : 0

                    anchors.fill: parent
                    radius: 8
                    color: "transparent"

                    Behavior on progress {
                        NumberAnimation {
                            duration: Input.homeDown ? 900 : 220
                            easing.type: Input.homeDown ? Easing.InOutSine : Easing.OutCubic
                        }
                    }

                    Rectangle {
                        width: parent.width * fill.progress
                        height: parent.height
                        color: Colours.palette.m3primary
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    color: "transparent"
                    border.width: 2
                    border.color: fill.progress > 0 ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.92)
                }

                TText {
                    id: homeText

                    anchors.centerIn: parent
                    text: !Input.usingPad ? qsTr("Hold Esc") : Input.padType === "ps" ? qsTr("Hold PS") : qsTr("Hold Home")
                    font.pixelSize: 13
                    font.weight: 700
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.92)
                }

                // The same label in the fill's colour, shown only over the filled part.
                Item {
                    width: parent.width * fill.progress
                    height: parent.height
                    clip: true

                    TText {
                        x: homeText.x
                        y: homeText.y
                        text: homeText.text
                        font: homeText.font
                        color: Colours.palette.m3onPrimary
                    }
                }
            }

            TText {
                anchors.verticalCenter: parent.verticalCenter
                text: Os.enabled ? qsTr("Power") : qsTr("Desktop")
                font.pixelSize: 18
                font.underline: homeArea.containsMouse
                color: Qt.alpha(Colours.palette.m3onSurface, homeArea.containsMouse ? 1 : 0.88)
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
