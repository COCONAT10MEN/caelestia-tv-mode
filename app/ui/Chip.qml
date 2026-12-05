import QtQuick
import qs.services
import qs.components

// An uppercase chip ("GAME", "STEAM"). `accent` uses the primary container colours.
Rectangle {
    id: root

    property string text
    property bool accent
    property real fontSize: 16

    implicitWidth: label.implicitWidth + 28
    implicitHeight: label.implicitHeight + 14
    radius: height / 2
    color: accent ? Colours.palette.m3primaryContainer : Qt.alpha(Colours.palette.m3onSurface, 0.1)

    Behavior on color {
        CAnim {}
    }

    TText {
        id: label

        anchors.centerIn: parent
        text: root.text.toUpperCase()
        font.pixelSize: root.fontSize
        font.weight: 600
        font.letterSpacing: root.fontSize * 0.1
        color: root.accent ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
    }
}
