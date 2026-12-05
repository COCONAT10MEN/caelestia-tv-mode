import QtQuick
import qs.services

// A controller button in the current controller's style: A/B/X/Y (or ✕ ○ □ △).
// `filled` draws it solid, as the primary action.
Rectangle {
    id: root

    property string button: "accept"
    property bool filled: button === "accept"
    property color tint: Colours.palette.m3onSurface
    property color onTint: Colours.palette.m3surface
    property real size: 28

    width: size
    height: size
    radius: size / 2
    color: filled ? tint : "transparent"
    border.width: filled ? 0 : 2
    border.color: tint

    TText {
        anchors.centerIn: parent
        text: Input.glyph(root.button)
        font.pixelSize: root.size * (text.length > 1 || "✕○□△".indexOf(text) >= 0 ? 0.46 : 0.5)
        font.weight: 700
        color: root.filled ? root.onTint : root.tint
    }
}
