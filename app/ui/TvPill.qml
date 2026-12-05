import QtQuick
import qs.services

// The small "TV" pill next to the wordmark.
Rectangle {
    id: root

    property real fontSize: 13

    implicitWidth: label.implicitWidth + fontSize * 1.54
    implicitHeight: label.implicitHeight + fontSize * 0.77
    radius: height / 2
    color: Colours.palette.m3primary

    TText {
        id: label

        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.fontSize * 0.06
        text: "TV"
        font.pixelSize: root.fontSize
        font.weight: root.fontSize > 16 ? 700 : 600
        font.letterSpacing: root.fontSize * 0.13
        color: Colours.palette.m3onPrimary
    }
}
