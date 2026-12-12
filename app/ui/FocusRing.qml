import QtQuick
import qs.services
import qs.components

// The focus ring: 4 px in the current primary colour, just outside the item.
Rectangle {
    id: root

    property bool shown: false
    // Kept on the last thing picked while the focus is somewhere else: drawn the same,
    // but pages and pop-ups open from where the focus really is.
    property bool held: false
    readonly property bool live: shown && !held
    property real gap: 0

    anchors.margins: -(4 + gap)
    radius: 0
    color: "transparent"
    border.width: 4
    border.color: Colours.palette.m3primary
    opacity: shown ? 1 : 0
    visible: opacity > 0

    // Pop-ups and pages that open from here grow out of this shape.
    onLiveChanged: live ? Morph.track(root) : Morph.release(root)
    Component.onCompleted: if (live) Morph.track(root)
    Component.onDestruction: Morph.release(root)

    Behavior on opacity {
        Anim {
            type: Anim.FastEffects
        }
    }
}
