import QtQuick
import Quickshell
import qs.services
import qs.components

// What is left of the old top bar, now that everything you can pick lives on the
// navigation bar: the Caelestia TV mark in the top left, and the controller battery and
// the clock in the top right. Nothing here takes focus.
Item {
    id: root

    // The button tips, beside the clock: always here, on tabs and full pages alike.
    property var hints: []
    property bool tipsShown: false
    // The navigation bar is up here too: the tips go under the clock instead of beside it.
    property bool secondLine: false
    // The Caelestia TV mark (tabs only), and the battery, downloads, bell and clock.
    property bool brandShown: true
    property bool statusShown: true

    // The desktop's notifications (the bell beside the clock).
    signal openNotifications
    signal openDownloads

    height: 140

    Row {
        id: brand

        visible: root.brandShown
        x: 96
        anchors.verticalCenter: parent.verticalCenter
        spacing: 14

        // Drawn at 4x and scaled down, so the small logo's curves come out smooth
        // instead of stair-stepped.
        Item {
            width: 40
            height: 40
            anchors.verticalCenter: parent.verticalCenter

            // The layer has 12 px of room all round: the wing's tip and the badge reach
            // past the logo's 40 px box, and a layer cuts at its edges.
            Item {
                x: -12
                y: -12
                width: 64
                height: 64
                layer.enabled: true
                layer.smooth: true
                layer.mipmap: true
                layer.textureSize: Qt.size(Math.ceil(256 * TvState.pixelScale), Math.ceil(256 * TvState.pixelScale))

                Logo {
                    id: logo

                    x: 12
                    y: 12
                    width: 40
                    height: 40

                    // A TV in the badge instead of the KDE mark.
                    TvBadge {
                        logo: logo
                    }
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

    Hints {
        anchors.right: parent.right
        anchors.rightMargin: 96
        y: root.height / 2 + 34
        visible: root.tipsShown && root.secondLine
        hints: root.hints
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: 96
        anchors.verticalCenter: parent.verticalCenter
        spacing: 22

        Hints {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.tipsShown && !root.secondLine
            hints: root.hints
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.tipsShown && !root.secondLine && root.statusShown && TvConfig.data.showHints
            width: 2
            height: 26
            radius: 1
            color: Qt.alpha(Colours.palette.m3onSurface, 0.18)
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            // The controller: its battery when one is connected, crossed out when none is.
            spacing: 8
            visible: root.statusShown

            Symbol {
                anchors.verticalCenter: parent.verticalCenter
                text: Input.pads === 0 ? "videogame_asset_off" : Input.charging ? "battery_charging_full" : "stadia_controller"
                size: 28
                weight: 400
                color: Qt.alpha(Colours.palette.m3onSurface, Input.pads > 0 ? 0.8 : 0.4)
            }

            TText {
                anchors.verticalCenter: parent.verticalCenter
                visible: Input.pads > 0 && Input.battery >= 0
                text: Input.battery + "%"
                color: Input.battery >= 0 && Input.battery <= 15 ? Colours.palette.m3error : Qt.alpha(Colours.palette.m3onSurface, 0.8)
            }
        }

        // Something downloading: how many, and how far the first one is.
        Item {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.statusShown && Downloads.count > 0
            width: 34
            height: 34

            Symbol {
                anchors.centerIn: parent
                text: "download"
                size: 28
                color: Qt.alpha(Colours.palette.m3onSurface, dlArea.containsMouse ? 1 : 0.8)
            }

            Rectangle {
                x: parent.width - width / 2 - 4
                y: -4
                width: Math.max(20, dlBadge.implicitWidth + 10)
                height: 20
                radius: 10
                color: Colours.palette.m3primary

                TText {
                    id: dlBadge

                    anchors.centerIn: parent
                    text: Downloads.count
                    font.pixelSize: 12
                    font.weight: 700
                    color: Colours.palette.m3onPrimary
                }
            }

            MouseArea {
                id: dlArea

                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openDownloads()
            }
        }

        // The desktop's notifications: a bell with how many are waiting.
        Item {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.statusShown && DesktopNotifs.count > 0
            width: 34
            height: 34

            Symbol {
                anchors.centerIn: parent
                text: "notifications"
                fill: 1
                size: 28
                color: Qt.alpha(Colours.palette.m3onSurface, bellArea.containsMouse ? 1 : 0.8)
            }

            Rectangle {
                x: parent.width - width / 2 - 4
                y: -4
                width: Math.max(20, badge.implicitWidth + 10)
                height: 20
                radius: 10
                color: Colours.palette.m3primary

                TText {
                    id: badge

                    anchors.centerIn: parent
                    text: DesktopNotifs.count > 99 ? "99+" : DesktopNotifs.count
                    font.pixelSize: 12
                    font.weight: 700
                    color: Colours.palette.m3onPrimary
                }
            }

            MouseArea {
                id: bellArea

                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openNotifications()
            }
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            visible: root.statusShown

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
