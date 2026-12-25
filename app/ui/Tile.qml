import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.services
import qs.components

// A library tile: 2:3 cover (or 16:9 with `wide`), optional badge and progress bar.
// Focused, it grows to 1.1 with a springy ease and gets the focus ring.
Item {
    id: root

    property string title
    property string cover
    // A poster in a wide tile (nothing wide to show): whole, over a blurred copy of itself.
    property bool fit: false
    // An app's icon, drawn in the middle (pinned apps on Home).
    property string icon
    readonly property bool iconIsFile: icon.includes("/") || icon.includes(".")
    property string badge
    property string tag
    // On another device only (Media.card): which, and dimmed while that's away.
    property var from: null
    property real progress: 0
    property bool focused
    // Framed as the last one picked, while the focus is elsewhere (see FocusRing).
    property bool held: false
    // No picture, a broken one, or one still downloading after a moment: the name shows.
    readonly property bool noPicture: cover === "" || coverImg.status === Image.Error || (slowCover.waited && coverImg.status !== Image.Ready && !prevImg.visible)
    property bool showTitle: noPicture
    property bool dashed            // the "Add ..." tile
    property string addIcon: "add"
    property real radius: width >= 200 ? 24 : 20
    property real pixelScale: 1
    // How wide the cover is decoded (a tile that changes width keeps one size).
    property real sourceWidth: width

    signal clicked
    signal hovered

    // A stable colour pair from the title, for tiles without artwork.
    readonly property var art: {
        let h = 0;
        for (let i = 0; i < title.length; i++)
            h = (h * 31 + title.charCodeAt(i)) >>> 0;
        const hue = (h % 360) / 360;
        return [Qt.hsla(hue, 0.62, 0.55, 1), Qt.hsla((hue + 0.12) % 1, 0.55, 0.22, 1)];
    }

    z: focused ? 2 : 0
    // How much a focused tile grows (Watch's mixed covers open out instead).
    property real focusScale: 1.1
    // The pointer over it (with the mouse): a lighter version of the focus.
    readonly property bool pointed: tileArea.containsMouse && Input.mode === "mouse" && !root.focused
    scale: focused ? focusScale : pointed ? 1 + (focusScale - 1) / 2 : 1

    Behavior on scale {
        Anim {
            type: Anim.FastSpatial
        }
    }

    // Shadow.
    RectangularShadow {
        anchors.fill: parent
        visible: !root.dashed
        radius: root.radius
        offset.y: root.focused ? 30 : 10
        blur: root.focused ? 60 : 30
        spread: 0
        color: Qt.rgba(0, 0, 0, root.focused ? 0.65 : 0.4)

        Behavior on offset.y {
            NumberAnimation {
                duration: 280
            }
        }
        Behavior on blur {
            NumberAnimation {
                duration: 280
            }
        }
    }

    ClippingRectangle {
        anchors.fill: parent
        radius: root.radius
        visible: !root.dashed
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            rotation: 0
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: root.art[0]
                }
                GradientStop {
                    position: 0.6
                    color: root.art[1]
                }
                GradientStop {
                    position: 1
                    color: "#0b0c14"
                }
            }
        }

        Image {
            anchors.fill: parent
            visible: root.fit && coverImg.status === Image.Ready
            source: root.fit ? coverImg.source : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 160
            layer.enabled: visible
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: 1
                blurMax: 48
                brightness: -0.25
            }
        }

        Timer {
            id: slowCover

            property bool waited: false

            interval: 700
            running: coverImg.status === Image.Loading
            onTriggered: waited = true
            onRunningChanged: if (running) waited = false
        }

        // The last picture that finished loading stays under a new one until that is
        // ready, so a card changing pictures (another cover style) never flashes empty.
        Image {
            id: prevImg

            anchors.fill: parent
            visible: coverImg.status === Image.Loading && status === Image.Ready
            fillMode: coverImg.fillMode
            asynchronous: true
            smooth: true
            mipmap: true
        }

        Image {
            id: coverImg

            // Same source and size as it was loaded with: the copy is already in memory.
            onStatusChanged: if (status === Image.Ready) {
                prevImg.sourceSize = sourceSize;
                prevImg.source = source;
            }
            anchors.fill: parent
            source: root.cover ? (root.cover.startsWith("/") ? "file://" + root.cover : root.cover) : ""
            fillMode: root.fit ? Image.PreserveAspectFit : Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            mipmap: true
            sourceSize.width: Math.round(root.sourceWidth * 1.1 * root.pixelScale)
            opacity: status === Image.Ready ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: 250
                }
            }
        }

        Image {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.36 - height / 2
            width: Math.round(root.width * 0.46)
            height: width
            visible: root.icon !== "" && root.cover === "" && root.iconIsFile
            source: root.iconIsFile ? root.icon : ""
            sourceSize.width: Math.ceil(width * 1.1 * root.pixelScale)
            sourceSize.height: Math.ceil(width * 1.1 * root.pixelScale)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
            mipmap: true
        }

        // A Material symbol name instead of a picture (a show or movie with no cover).
        Symbol {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.36 - height / 2
            visible: root.icon !== "" && root.cover === "" && !root.iconIsFile
            text: root.icon
            size: Math.round(root.width * 0.3)
            color: Qt.alpha(Colours.palette.m3onSurface, 0.55)
        }

        // Keeps the title readable over artwork.
        Rectangle {
            anchors.fill: parent
            visible: root.showTitle || root.progress > 0
            gradient: Gradient {
                GradientStop {
                    position: 0.5
                    color: "transparent"
                }
                GradientStop {
                    position: 1
                    color: Qt.rgba(0, 0, 0, root.showTitle ? 0.55 : 0.35)
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            visible: opacity > 0
            color: Qt.rgba(0, 0, 0, 0.6)
            opacity: root.from?.away ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: 250
                }
            }
        }

        Rectangle {
            id: badgePill

            visible: root.badge !== "" || root.tag !== ""
            x: root.tag ? 16 : 12
            y: root.tag ? 14 : 12
            width: badgeText.implicitWidth + 18
            height: badgeText.implicitHeight + 10
            radius: height / 2
            color: Qt.rgba(0, 0, 0, 0.45)

            TText {
                id: badgeText

                anchors.centerIn: parent
                text: (root.tag || root.badge).toUpperCase()
                font.pixelSize: 11
                font.weight: 700
                font.letterSpacing: 1.3
                color: "white"
            }
        }

        // The device, under the badge (beside it, the two didn't fit a poster).
        Rectangle {
            visible: root.from !== null
            x: 12
            y: badgePill.visible ? badgePill.y + badgePill.height + 6 : 12
            width: fromRow.implicitWidth + 18
            height: badgeText.implicitHeight + 10
            radius: height / 2
            color: Qt.rgba(0, 0, 0, 0.45)

            Row {
                id: fromRow

                anchors.centerIn: parent
                spacing: 5

                Symbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.from?.away ? "cloud_off" : root.from?.icon ?? ""
                    size: 14
                    fill: 1
                    color: "white"
                }

                TText {
                    anchors.verticalCenter: parent.verticalCenter
                    // (By the closed poster's width, so it stays as it is while the tile opens.)
                    width: Math.min(implicitWidth, Math.round(root.height * 2 / 3) - 24 - 18 - 19)
                    text: root.from?.name ?? ""
                    font.pixelSize: 12
                    font.weight: 600
                    color: "white"
                }
            }
        }

        TText {
            visible: root.showTitle
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 16
            anchors.bottomMargin: root.progress > 0 ? 24 : (root.width > root.height ? 14 : 16)
            text: root.title
            wrapMode: Text.Wrap
            maximumLineCount: 3
            font.pixelSize: root.width >= 200 ? 22 : (root.width > root.height ? 20 : 19)
            font.weight: 700
            font.letterSpacing: -0.2
            lineHeight: 1.1
            color: "white"
        }

        Rectangle {
            visible: root.progress > 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 16
            anchors.bottomMargin: 12
            height: 5
            radius: 3
            color: Qt.rgba(1, 1, 1, 0.3)

            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, root.progress))
                height: parent.height
                radius: 3
                color: "white"
            }
        }
    }

    // The dashed "Add" tile.
    Item {
        anchors.fill: parent
        visible: root.dashed

        DashedBorder {
            anchors.fill: parent
            radius: root.radius
            color: Qt.alpha(Colours.palette.m3onSurface, root.focused ? 0.7 : 0.35)
        }

        Column {
            anchors.centerIn: parent
            spacing: 12

            Symbol {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.addIcon
                size: 40
                weight: 400
            }

            TText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.title
                font.pixelSize: root.width > root.height ? 19 : 20
                font.weight: 500
            }
        }
    }

    FocusRing {
        anchors.fill: parent
        radius: root.radius + 4
        shown: root.focused
        held: root.held
    }

    // Pointed at: the same ring, fainter.
    Rectangle {
        anchors.fill: parent
        anchors.margins: -4
        radius: root.radius + 4
        color: "transparent"
        border.width: 4
        border.color: Colours.palette.m3primary
        opacity: root.pointed ? 0.5 : 0
        visible: opacity > 0

        Behavior on opacity {
            Anim {
                type: Anim.FastEffects
            }
        }
    }

    MouseArea {
        id: tileArea

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onEntered: if (TvConfig.data.hoverFocus) root.hovered()
        onClicked: root.clicked()
    }
}
