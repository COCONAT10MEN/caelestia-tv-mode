import QtQuick
import qs.services
import qs.components

// The hero section over the backdrop: chips (type, source), a large title, a line of
// details, a short description, and the buttons (primary, secondary, more).
Column {
    id: root

    property string kind
    property string source
    property string title
    property string meta
    property string description
    property string primaryText: qsTr("Play")
    property string primaryIcon: ""
    property string secondaryText: ""
    property string secondaryButton: "details"
    property bool showMore: false
    property real titleSize: 92
    property real metaSize: 22
    property real chipSize: 16
    property real buttonSize: 22
    property int descriptionLines: 3

    signal primary
    signal secondary
    signal more

    width: 860
    spacing: titleSize > 85 ? 20 : 16

    // When the details or description change length, everything below glides.
    move: Transition {
        Anim {
            properties: "y"
            type: Anim.DefaultSpatial
        }
    }

    Row {
        spacing: 10
        visible: root.kind !== "" || root.source !== ""

        Chip {
            visible: root.kind !== ""
            text: root.kind
            accent: true
            fontSize: root.chipSize
        }

        Chip {
            visible: root.source !== ""
            text: root.source
            fontSize: root.chipSize
        }
    }

    TText {
        width: parent.width
        animate: true
        text: root.title
        font.pixelSize: root.titleSize
        font.weight: 700
        font.letterSpacing: -root.titleSize * 0.02
        lineHeight: 1
        wrapMode: Text.NoWrap
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: root.titleSize * 0.6
    }

    TText {
        width: parent.width
        visible: text !== ""
        animate: true
        text: root.meta
        font.pixelSize: root.metaSize
        color: Qt.alpha(Colours.palette.m3onSurface, 0.78)
    }

    TText {
        width: Math.min(parent.width, 720)
        visible: text !== ""
        animate: true
        text: root.description
        font.pixelSize: 22
        lineHeight: 1.45
        wrapMode: Text.Wrap
        maximumLineCount: root.descriptionLines
        color: Qt.alpha(Colours.palette.m3onSurface, 0.86)
    }

    Item {
        width: 1
        height: root.titleSize > 85 ? 10 : 8
    }

    Row {
        spacing: root.titleSize > 85 ? 16 : 14

        PillButton {
            id: primaryButton

            // The Play button of the tab on screen: the Steam account card grows out of it.
            onVisibleChanged: if (visible) Morph.mark("play", primaryButton)
            Component.onCompleted: if (visible) Morph.mark("play", primaryButton)
            visible: root.primaryText !== ""
            text: root.primaryText
            icon: root.primaryIcon
            primary: true
            fontSize: root.buttonSize
            onClicked: root.primary()
        }

        PillButton {
            visible: root.secondaryText !== ""
            text: root.secondaryText
            button: root.secondaryButton
            fontSize: root.buttonSize
            onClicked: root.secondary()
        }

        Item {
            visible: root.showMore
            width: 58
            height: 58

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Qt.alpha(Colours.palette.m3onSurface, moreArea.containsMouse ? 0.2 : 0.14)
            }

            Symbol {
                anchors.centerIn: parent
                text: "more_horiz"
                size: 28
            }

            MouseArea {
                id: moreArea

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.more()
            }
        }
    }
}
