import QtQuick
import qs.services

// A controller button in the current controller's style: A/B/X/Y (or ✕ ○ □ △), or,
// when the keyboard or mouse was used last, the keyboard key (Enter, Esc ...) as a key
// cap. `filled` draws it solid, as the primary action.
// Letters are centred on their actual ink (not the font's line box, which sits them
// high); shapes and arrows are drawn with icons rather than text-font fallbacks.
Rectangle {
    id: root

    property string button: "accept"
    property bool filled: button === "accept"
    property color tint: Colours.palette.m3onSurface
    property color onTint: Colours.palette.m3surface
    property real size: 28

    // A key other than the usual one for this button, on a keyboard ("" for the usual).
    property string keyText: ""
    readonly property string glyph: root.keyText !== "" && !Input.usingPad ? root.keyText : Input.glyph(root.button)
    readonly property bool keycap: !Input.usingPad
    readonly property string icon: ({
            "✕": "close",
            "○": "circle",
            "□": "square",
            "△": "change_history",
            "≡": "menu",
            "⧉": "filter_none",
            "−": "remove",
            "◀": "arrow_left",
            "▶": "arrow_right",
            "←": "arrow_back",
            "→": "arrow_forward",
            "↑": "arrow_upward",
            "↓": "arrow_downward"
        })[glyph] ?? ""
    readonly property color ink: root.filled ? root.onTint : root.tint

    // Key caps grow to fit the key's name ("Enter", "PgDn").
    // A one-letter cap is as wide as it is tall, give or take the pixel that lets a thin
    // letter ("I") sit dead centre: the room either side of its ink comes out equal.
    width: keycap && icon === "" ? (glyph.length === 1 ? size + ((size - Math.round(ink.tightBoundingRect.width)) % 2 + 2) % 2 : Math.max(size, Math.ceil(ink.tightBoundingRect.width + size * 0.62))) : size
    height: size
    radius: keycap ? Math.round(size * 0.26) : size / 2
    color: filled ? tint : "transparent"
    border.width: filled ? 0 : Math.max(2, Math.round(size / 14))
    border.color: tint

    Symbol {
        anchors.centerIn: parent
        visible: root.icon !== ""
        text: root.icon
        size: Math.round(root.size * (root.icon === "close" || root.icon === "menu" ? 0.62 : root.icon.startsWith("arrow_") && root.keycap ? 0.64 : root.icon.startsWith("arrow") ? 0.8 : 0.5))
        weight: 600
        color: root.ink
    }

    TextMetrics {
        id: ink

        font: letter.font
        text: letter.text
    }

    TextMetrics {
        id: caps

        font: letter.font
        text: "H"
    }

    TText {
        id: letter

        visible: root.icon === ""
        // Put the middle of the letter's ink on the middle of the circle.
        x: Math.round((root.width - ink.tightBoundingRect.width) / 2 - ink.tightBoundingRect.x)
        // Up and down by the capitals' height, so "Pg" sits like "Tab" (the tails hang).
        y: Math.round(root.height / 2 - (caps.tightBoundingRect.y + caps.tightBoundingRect.height / 2) - letter.baselineOffset)
        elide: Text.ElideNone
        text: root.glyph
        font.pixelSize: Math.round(root.size * (text.length > 2 ? 0.4 : text.length > 1 ? 0.42 : 0.52))
        font.weight: 600
        color: root.ink
    }
}
