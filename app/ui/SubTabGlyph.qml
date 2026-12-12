import QtQuick
import qs.services
import qs.components

// LT / RT at the ends of a tab's own row of kinds (All, Shows, Movies ...): the triggers
// step through them, like LB / RB beside the navigation bar. Clicking one does the same.
ButtonGlyph {
    id: root

    anchors.verticalCenter: parent?.verticalCenter
    size: 26
    filled: false
    visible: TvConfig.data.showHints && Input.usingPad
    tint: Qt.alpha(Colours.palette.m3onSurface, 0.85)

    MouseArea {
        anchors.fill: parent
        anchors.margins: -8
        cursorShape: Qt.PointingHandCursor
        onClicked: Input.send(root.button, false)
    }
}
