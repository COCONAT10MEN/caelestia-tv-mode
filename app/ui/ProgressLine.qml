import QtQuick
import qs.services

// How far something long is: the percent, a bar and what it's doing now.
Column {
    id: root

    property real value: 0
    property string label: ""

    spacing: 24

    TText {
        text: Math.floor(root.value * 100) + "%"
        font.pixelSize: 72
        font.weight: 700
    }

    Rectangle {
        width: parent.width
        height: 16
        radius: 8
        color: Qt.alpha(Colours.palette.m3onSurface, 0.16)

        Rectangle {
            width: Math.max(16, parent.width * Math.min(1, root.value))
            height: 16
            radius: 8
            color: Colours.palette.m3primary

            Behavior on width {
                NumberAnimation {
                    duration: 300
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    TText {
        width: parent.width
        text: root.label
        font.pixelSize: 24
        color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
    }
}
