import QtQuick
import qs.services

// A round (icon) or pill (icon + label) button in the top bar.
Item {
    id: root

    property string icon
    property string label
    property bool focused

    signal clicked

    width: label ? row.width + 40 : 52
    height: 52

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Qt.alpha(Colours.palette.m3surfaceContainer, area.containsMouse ? 0.8 : 0.55)
    }

    FocusRing {
        anchors.fill: parent
        radius: height / 2
        shown: root.focused
    }

    Row {
        id: row

        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.label ? -2 : 0
        spacing: 10

        Symbol {
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            size: 24
        }

        TText {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.label !== ""
            text: root.label
            font.pixelSize: 18
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
