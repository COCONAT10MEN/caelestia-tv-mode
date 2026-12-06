import QtQuick
import Quickshell
import qs.services
import qs.components

// What is left of the old top bar, now that everything you can pick lives on the
// navigation bar: the Caelestia TV mark in the top left, and the controller battery and
// the clock in the top right. Nothing here takes focus.
Item {
    id: root

    // The button tips, beside the clock (when the bar is at the bottom).
    property var hints: []
    property bool tipsShown: false

    height: 140

    Row {
        id: brand

        x: 96
        anchors.verticalCenter: parent.verticalCenter
        spacing: 14

        // Drawn at 4x and scaled down, so the small logo's curves come out smooth
        // instead of stair-stepped.
        Item {
            width: 40
            height: 40
            anchors.verticalCenter: parent.verticalCenter
            layer.enabled: true
            layer.smooth: true
            layer.mipmap: true
            layer.textureSize: Qt.size(Math.ceil(160 * TvState.pixelScale), Math.ceil(160 * TvState.pixelScale))

            Logo {
                id: logo

                anchors.fill: parent

                // A TV in the badge instead of the KDE mark.
                TvBadge {
                    logo: logo
                }
            }
        }

        TText {
            anchors.verticalCenter: parent.verticalCenter
            text: "Caelestia"
            font.pixelSize: 26
            font.weight: 600
            font.letterSpacing: -0.26
        }

        TvPill {
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: 96
        anchors.verticalCenter: parent.verticalCenter
        spacing: 22

        Hints {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.tipsShown
            hints: root.hints
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.tipsShown && TvConfig.data.showHints
            width: 2
            height: 26
            radius: 1
            color: Qt.alpha(Colours.palette.m3onSurface, 0.18)
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            visible: Input.pads > 0
            spacing: 8

            Symbol {
                anchors.verticalCenter: parent.verticalCenter
                text: Input.charging ? "battery_charging_full" : "stadia_controller"
                size: 28
                weight: 400
                color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
            }

            TText {
                anchors.verticalCenter: parent.verticalCenter
                visible: Input.battery >= 0
                text: Input.battery + "%"
                color: Input.battery >= 0 && Input.battery <= 15 ? Colours.palette.m3error : Qt.alpha(Colours.palette.m3onSurface, 0.8)
            }
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            SystemClock {
                id: clock

                precision: SystemClock.Minutes
            }

            TText {
                id: clockTime

                text: TvState.twelveHour ? ((clock.date.getHours() + 11) % 12 + 1) + Qt.formatTime(clock.date, ":mm") : Qt.formatTime(clock.date, "hh:mm")
                font.pixelSize: 28
                font.weight: 500
            }

            TText {
                visible: TvState.twelveHour
                anchors.baseline: clockTime.baseline
                text: clock.date.getHours() < 12 ? Qt.locale("en_US").amText : Qt.locale("en_US").pmText
                font.pixelSize: 18
                font.weight: 600
                color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
            }
        }
    }
}
