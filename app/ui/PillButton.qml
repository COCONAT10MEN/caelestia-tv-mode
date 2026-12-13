import QtQuick
import qs.services
import qs.components

// A big pill button with its controller button in front ("A  Play", "Y  Details").
// `primary` fills it with the primary colour.
Item {
    id: root

    property string text
    property string button: "accept"
    property string icon: ""
    property bool primary
    property bool focused
    // A menu opening out of it draws its fill (ButtonMenuShape): it shows only its label.
    property bool bare: false
    readonly property color fill: root.primary ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, area.containsMouse ? 0.2 : 0.14)
    property real fontSize: 22

    signal clicked

    implicitWidth: row.implicitWidth + (button || icon ? 54 : 56)
    implicitHeight: fontSize * 2.9
    // A new label (Play -> Resume) glides to its width instead of jumping.
    width: implicitWidth

    Behavior on width {
        Anim {
            type: Anim.FastSpatial
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: !root.bare
        radius: height / 2
        color: root.fill

        Behavior on color {
            CAnim {}
        }
    }

    FocusRing {
        anchors.fill: parent
        radius: height / 2
        // A filled button is already the ring's colour: leave a gap so the focus shows.
        gap: root.primary ? 3 : 0
        // (Opened into a menu, the focus is in the menu: a ring here would cut across it.)
        shown: root.focused && !root.bare
    }

    Row {
        id: row

        anchors.verticalCenter: parent.verticalCenter
        x: root.button || root.icon ? root.fontSize * 0.9 : 28
        spacing: 14

        ButtonGlyph {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.button !== "" && root.icon === ""
            button: root.button
            size: root.fontSize * 1.45
            filled: root.primary
            tint: root.primary ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
            onTint: Colours.palette.m3primary
        }

        Symbol {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon !== ""
            text: root.icon
            size: root.fontSize * 1.3
            fill: 1
            color: root.primary ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
        }

        TText {
            anchors.verticalCenter: parent.verticalCenter
            animate: true
            text: root.text
            font.pixelSize: root.fontSize
            font.weight: root.primary ? 600 : 500
            color: root.primary ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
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
