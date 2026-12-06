import QtQuick
import qs.services
import qs.components

// Button tips sit on the thing they act on: a small chip by the focused item (its
// focus ring) with what X, Y, ≡ ... do there. B is the page's Back in its corner, and
// a button already drawn on the item (Play's A) isn't repeated. Nothing at the bottom
// of the screen, nothing in the navigation bar.
Item {
    id: root

    // [{ button, label }] of what's on screen (the page's, or the tab's).
    property var hints: []
    property bool allowed: true

    readonly property Item ring: Morph.ring
    readonly property Item target: ring?.parent ?? null
    property rect box: Qt.rect(0, 0, 0, 0)

    function drawn(it: Item, button: string, depth: int): bool {
        if (!it || depth > 6)
            return false;
        for (const c of it.children) {
            if (c.visible && c.opacity > 0 && c.button === button && c.glyph !== undefined)
                return true;
            if (root.drawn(c, button, depth + 1))
                return true;
        }
        return false;
    }

    readonly property var shown: {
        const t = root.target;
        return (root.hints ?? []).filter(h => h && h.button !== "back" && h.button !== "homeHold" && !(h.button === "accept" && h.label === qsTr("Select")) && !(t && root.drawn(t, h.button, 0)));
    }

    visible: opacity > 0
    opacity: allowed && TvConfig.data.showHints && root.ring !== null && root.ring.shown && Input.mode !== "mouse" && shown.length > 0 && box.width > 0 ? 1 : 0

    Behavior on opacity {
        Anim {
            type: Anim.FastEffects
        }
    }

    // Follows the ring while it slides from item to item.
    FrameAnimation {
        running: root.ring !== null
        onTriggered: {
            const r = root.ring;
            if (!r || !root.parent)
                return;
            const p = r.mapToItem(root.parent, 0, 0, r.width, r.height);
            if (p.x !== root.box.x || p.y !== root.box.y || p.width !== root.box.width || p.height !== root.box.height)
                root.box = Qt.rect(p.x, p.y, p.width, p.height);
        }
    }

    // A badge on the item's lower edge (on its top edge near the bottom of the screen),
    // so it never covers the label under it.
    readonly property bool above: box.y + box.height + chip.height / 2 > (root.parent?.height ?? 1080) - 130
    x: Math.max(24, Math.min((root.parent?.width ?? 1920) - chip.width - 24, box.x + box.width - chip.width - 14))
    y: above ? box.y - chip.height / 2 : box.y + box.height - chip.height / 2
    width: chip.width
    height: chip.height

    Rectangle {
        id: chip

        width: row.implicitWidth + 24
        height: 40
        radius: 20
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.12))
        border.width: 2
        border.color: Colours.palette.m3primary

        Row {
            id: row

            x: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14

            Repeater {
                model: root.shown

                Row {
                    id: h

                    required property var modelData

                    spacing: 7

                    ButtonGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        button: h.modelData.button
                        filled: false
                        size: 24
                    }

                    TText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: h.modelData.label ?? ""
                        font.pixelSize: 16
                        font.weight: 500
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.85)
                    }
                }
            }
        }
    }
}
