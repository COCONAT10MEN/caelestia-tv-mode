import QtQuick
import qs.services

// A controller button in the current controller's style: A/B/X/Y (or ✕ ○ □ △).
// `filled` draws it solid, as the primary action.
// Letters are centred on their actual ink (not the font's line box, which sits them
// high); shapes and arrows are drawn with icons rather than text-font fallbacks.
Rectangle {
    id: root

    property string button: "accept"
    property bool filled: button === "accept"
    property color tint: Colours.palette.m3onSurface
    property color onTint: Colours.palette.m3surface
    property real size: 28

    readonly property string glyph: Input.glyph(root.button)
    readonly property string icon: ({
            "✕": "close",
            "○": "circle",
            "□": "square",
            "△": "change_history",
            "≡": "menu",
            "◀": "arrow_left",
            "▶": "arrow_right"
        })[glyph] ?? ""
    readonly property color ink: root.filled ? root.onTint : root.tint

    width: size
    height: size
    radius: size / 2
    color: filled ? tint : "transparent"
    border.width: filled ? 0 : Math.max(2, Math.round(size / 14))
    border.color: tint

    Symbol {
        anchors.centerIn: parent
        visible: root.icon !== ""
        text: root.icon
        size: Math.round(root.size * (root.icon === "close" || root.icon === "menu" ? 0.62 : root.icon.startsWith("arrow") ? 0.8 : 0.5))
        weight: 600
        color: root.ink
    }

    TextMetrics {
        id: ink

        font: letter.font
        text: letter.text
    }

    TText {
        id: letter

        visible: root.icon === ""
        // Put the middle of the letter's ink on the middle of the circle.
        x: Math.round((root.width - ink.tightBoundingRect.width) / 2 - ink.tightBoundingRect.x)
        y: Math.round(root.height / 2 - (ink.tightBoundingRect.y + ink.tightBoundingRect.height / 2) - letter.baselineOffset)
        elide: Text.ElideNone
        text: root.glyph
        font.pixelSize: Math.round(root.size * (text.length > 1 ? 0.42 : 0.52))
        font.weight: 600
        color: root.ink
    }
}
