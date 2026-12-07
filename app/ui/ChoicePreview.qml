import QtQuick
import qs.services

// A little drawn screen showing what a choice looks like (the first-visit questions):
// "nav:bottom", "cover:mixed", "seasons:stacked", "lyrics:on" ...
Rectangle {
    id: root

    property string kind: ""
    readonly property string what: kind.split(":")[0]
    readonly property string how: kind.split(":")[1] ?? ""

    readonly property color ink: Qt.alpha(Colours.palette.m3onSurface, 0.42)
    readonly property color faint: Qt.alpha(Colours.palette.m3onSurface, 0.16)
    readonly property color accent: Colours.palette.m3primary

    // Made-up artwork: calm colours, a different one per tile.
    function art(i: int): color {
        return Qt.hsla((0.58 + i * 0.137) % 1, 0.42, 0.5, 1);
    }

    width: 300
    height: 188
    radius: 18
    color: root.what === "colour" && root.how === "on" ? Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(root.accent, 0.22)) : Qt.tint(Colours.palette.m3surfaceContainerLow, Qt.alpha(root.accent, 0.04))
    border.width: 1
    border.color: Qt.alpha(Colours.palette.m3onSurface, 0.08)
    clip: true

    // ------------------------------------------------ the navigation bar's place
    Item {
        anchors.fill: parent
        visible: root.what === "nav"

        readonly property bool side: root.how === "left" || root.how === "right"

        // Some tiles, moved clear of the bar.
        Row {
            x: root.how === "left" ? 58 : 22
            y: root.how === "top" ? 58 : 28
            spacing: 10

            Repeater {
                model: parent.parent.side ? 4 : 5

                Rectangle {
                    required property int index

                    width: 38
                    height: 56
                    radius: 7
                    color: root.art(index)
                }
            }
        }

        Rectangle {
            x: 22
            y: root.how === "top" ? 128 : 98
            width: parent.side ? 150 : 200
            height: 8
            radius: 4
            color: root.faint
        }

        // The bar, with your picture in the middle.
        Rectangle {
            width: parent.side ? 22 : 128
            height: parent.side ? 128 : 22
            radius: 11
            x: root.how === "left" ? 12 : root.how === "right" ? root.width - width - 12 : (root.width - width) / 2
            y: root.how === "top" ? 12 : root.how === "bottom" ? root.height - height - 12 : (root.height - height) / 2
            color: Qt.alpha(Colours.palette.m3onSurface, 0.2)

            Rectangle {
                anchors.centerIn: parent
                width: 18
                height: 18
                radius: 9
                color: root.accent
            }
        }
    }

    // ------------------------------------------------ buttons on the controls
    Column {
        anchors.centerIn: parent
        visible: root.what === "hints"
        spacing: 16

        Row {
            spacing: 12

            Rectangle {
                width: 112
                height: 40
                radius: 20
                color: root.accent

                Rectangle {
                    visible: root.how === "on"
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22
                    height: 22
                    radius: 11
                    color: Colours.palette.m3onPrimary

                    TText {
                        anchors.centerIn: parent
                        text: "A"
                        font.pixelSize: 12
                        font.weight: 700
                        color: root.accent
                    }
                }

                Rectangle {
                    x: root.how === "on" ? 40 : 26
                    anchors.verticalCenter: parent.verticalCenter
                    width: 46
                    height: 8
                    radius: 4
                    color: Qt.alpha(Colours.palette.m3onPrimary, 0.7)
                }
            }

            Rectangle {
                width: 92
                height: 40
                radius: 20
                color: root.faint

                Rectangle {
                    visible: root.how === "on"
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22
                    height: 22
                    radius: 11
                    color: "transparent"
                    border.width: 2
                    border.color: root.ink

                    TText {
                        anchors.centerIn: parent
                        text: "Y"
                        font.pixelSize: 11
                        font.weight: 700
                        color: root.ink
                    }
                }

                Rectangle {
                    x: root.how === "on" ? 40 : 24
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40
                    height: 8
                    radius: 4
                    color: root.ink
                }
            }
        }

    }

    // ------------------------------------------------ colours from the artwork
    Item {
        anchors.fill: parent
        visible: root.what === "colour"

        Rectangle {
            x: 22
            y: 26
            width: 70
            height: 104
            radius: 10
            color: root.art(1)
        }

        Rectangle {
            x: 108
            y: 34
            width: 150
            height: 14
            radius: 7
            color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
        }

        Rectangle {
            x: 108
            y: 60
            width: 110
            height: 8
            radius: 4
            color: root.faint
        }

        Rectangle {
            x: 108
            y: 92
            width: 84
            height: 30
            radius: 15
            color: root.how === "on" ? root.art(1) : Qt.alpha(Colours.palette.m3onSurface, 0.5)
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.height - 30
            width: 128
            height: 20
            radius: 10
            color: root.how === "on" ? Qt.tint(Qt.alpha(Colours.palette.m3onSurface, 0.14), Qt.alpha(root.art(1), 0.5)) : Qt.alpha(Colours.palette.m3onSurface, 0.16)
        }
    }

    // ------------------------------------------------ layouts: Cozy (like Home), or Compact (a grid beside the details
    Item {
        id: lay

        readonly property bool grid: root.what === "side" || root.how === "grid"
        readonly property bool detailsLeft: root.what === "side" && root.how === "left"

        visible: root.what === "layout" || root.what === "side"
        anchors.fill: parent

        // The details: a title and two lines.
        Column {
            x: lay.grid ? (lay.detailsLeft ? 18 : 186) : 18
            y: lay.grid ? 92 : 22
            spacing: 7

            Rectangle {
                width: lay.grid ? 84 : 120
                height: 14
                radius: 7
                color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
            }

            Repeater {
                model: 2

                Rectangle {
                    required property int index

                    width: (lay.grid ? 96 : 150) - index * 24
                    height: 8
                    radius: 4
                    color: root.ink
                }
            }
        }

        // The covers: a grid on one side, or a row along the bottom.
        Grid {
            x: lay.grid ? (lay.detailsLeft ? 132 : 18) : 18
            y: lay.grid ? 20 : 108
            columns: lay.grid ? 3 : 7
            spacing: 8

            Repeater {
                model: lay.grid ? 6 : 7

                Rectangle {
                    required property int index

                    width: lay.grid ? 44 : 32
                    height: lay.grid ? 66 : 50
                    radius: 6
                    color: root.art(index)
                    border.width: index === 0 ? 3 : 0
                    border.color: "white"
                }
            }
        }
    }

    // ------------------------------------------------ cover shapes on Watch
    Row {
        visible: root.what === "cover"
        x: 18
        anchors.verticalCenter: parent.verticalCenter
        spacing: 9

        Repeater {
            model: root.how === "landscape" ? 3 : root.how === "mixed" ? 4 : 5

            Rectangle {
                required property int index
                readonly property bool open: root.how === "mixed" && index === 1

                width: root.how === "landscape" ? 82 : open ? 112 : 42
                height: root.how === "landscape" ? 46 : 63
                radius: 7
                color: root.art(index)
                border.width: open ? 3 : 0
                border.color: "white"
            }
        }
    }

    // ------------------------------------------------ seasons on a show's page
    Column {
        visible: root.what === "seasons"
        x: 18
        y: root.how === "tabs" ? 26 : 20
        spacing: root.how === "tabs" ? 12 : 8

        Row {
            visible: root.how === "tabs"
            spacing: 6

            Rectangle {
                width: 46
                height: 16
                radius: 8
                color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
            }

            Rectangle {
                width: 46
                height: 16
                radius: 8
                color: root.faint
            }
        }

        Repeater {
            model: root.how === "tabs" ? 1 : 2

            Column {
                id: season

                required property int index

                spacing: 6

                Rectangle {
                    visible: root.how === "stacked"
                    width: 44
                    height: 9
                    radius: 4
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                }

                Row {
                    spacing: 8

                    Repeater {
                        model: 4

                        Rectangle {
                            required property int index

                            width: 60
                            height: root.how === "tabs" ? 40 : 34
                            radius: 6
                            color: root.art(index + season.index * 4)
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------ episode names
    Row {
        visible: root.what === "epnames"
        anchors.centerIn: parent
        spacing: 12

        Repeater {
            model: 3

            Column {
                required property int index

                spacing: 7

                Rectangle {
                    width: 78
                    height: 46
                    radius: 7
                    color: root.art(index + 2)
                }

                Rectangle {
                    width: 40
                    height: 6
                    radius: 3
                    color: root.ink
                }

                Rectangle {
                    visible: root.how === "on"
                    width: 66
                    height: 9
                    radius: 4
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
                }
            }
        }
    }

    // ------------------------------------------------ season posters
    Row {
        visible: root.what === "posters"
        anchors.centerIn: parent
        spacing: 12

        Rectangle {
            visible: root.how === "on"
            width: 46
            height: 70
            radius: 7
            color: root.art(1)
        }

        Repeater {
            model: root.how === "on" ? 2 : 3

            Rectangle {
                required property int index

                width: 78
                height: 70
                radius: 7
                color: root.art(index + 2)
            }
        }
    }

    // ------------------------------------------------ lyrics over the mini player's cover
    Rectangle {
        visible: root.what === "lyrics"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 18
        width: 116
        height: 116
        radius: 14
        gradient: Gradient {
            GradientStop {
                position: 0
                color: root.art(3)
            }
            GradientStop {
                position: 1
                color: root.art(5)
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            visible: root.how === "on"
            color: Qt.rgba(0, 0, 0, 0.55)

            Column {
                anchors.centerIn: parent
                spacing: 9

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 56
                    height: 6
                    radius: 3
                    color: Qt.rgba(1, 1, 1, 0.35)
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 84
                    height: 10
                    radius: 5
                    color: "white"
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 64
                    height: 6
                    radius: 3
                    color: Qt.rgba(1, 1, 1, 0.35)
                }
            }
        }
    }

    // The mini player's controls under the cover.
    Row {
        visible: root.what === "lyrics"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 146
        spacing: 10

        Repeater {
            model: 5

            Rectangle {
                required property int index

                anchors.verticalCenter: parent.verticalCenter
                width: index === 2 ? 26 : 16
                height: width
                radius: width / 2
                color: index === 2 ? root.accent : root.faint
            }
        }
    }
}
