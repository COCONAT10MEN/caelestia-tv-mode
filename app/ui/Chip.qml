import QtQuick
import qs.services
import qs.components

// An uppercase chip ("GAME", "STEAM"). `accent` uses the primary container colours.
Rectangle {
    id: root

    property string text
    property bool accent
    property real fontSize: 16
    property bool selected
    property bool focused

    implicitWidth: label.implicitWidth + 28
    implicitHeight: label.implicitHeight + 14
    radius: height / 2
    width: implicitWidth

    Behavior on width {
        Anim {
            type: Anim.FastSpatial
        }
    }
    color: accent ? Colours.palette.m3primaryContainer : selected ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, 0.1)

    Behavior on color {
        CAnim {}
    }

    TText {
        id: label

        anchors.centerIn: parent
        animate: true
        text: root.text.toUpperCase()
        font.pixelSize: root.fontSize
        font.weight: 600
        font.letterSpacing: root.fontSize * 0.1
        color: root.accent ? Colours.palette.m3onPrimaryContainer : root.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
    }

    FocusRing {
        anchors.fill: parent
        radius: height / 2
        shown: root.focused
    }
}
