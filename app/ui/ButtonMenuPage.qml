import QtQuick
import qs.services
import qs.components

// A menu that opens out of a button, as Caelestia's bar opens into its pop-outs
// (ButtonMenuShape): the button keeps its exact look and label, the menu takes its fill,
// what's behind blurs as it opens, and what's under it on the page steps back.
// Open with morphFrom: the button's rect, mark: its Morph mark (the live button). Set
// endW / endH; the contents go in at the panel's full size (0,0 its top left).
TvPage {
    id: root

    readonly property bool overlay: true
    property string mark: ""
    property real shown: 0
    property real endW: 480
    property real endH: 300
    // The height it would take with everything in view: Fit picks the way it opens from
    // that (below, its usual place; above when only there all of it fits, or more of it).
    property real wantH: endH
    default property alias content: body.data

    readonly property var src: root.morphFrom ?? { x: 960 - 110, y: 300, width: 220, height: 64, radius: 32 }
    readonly property Item btn: root.morphFrom && root.mark ? (Morph.marks[root.mark] ?? null) : null
    readonly property color face: root.btn?.fill ?? Qt.alpha(Colours.palette.m3onSurface, 0.14)
    readonly property color ink: root.btn?.primary ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
    readonly property real curve: shape.curve
    // (Decided as it opens: it never flips while open.)
    property bool up: false
    // The most height its panel has, and where the panel is once open.
    readonly property real room: Fit.room(root.up, root.src, shape.curve)
    readonly property point end: Fit.at(root.up, root.src, root.endW, root.endH, shape.curve)

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 240
    hints: []

    Component.onCompleted: {
        root.up = Fit.up(root.src, root.wantH, shape.curve);
        if (root.btn)
            root.btn.bare = true;
        root.shown = 1;
    }
    onLeave: shown = 0

    Component.onDestruction: {
        if (root.btn)
            root.btn.bare = false;
        TvState.buttonMenu = 0;
    }

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 240 : 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    Behavior on endH {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    // A click outside cancels (nothing is dimmed: the button keeps its exact look).
    MouseArea {
        anchors.fill: parent
        onClicked: root.closed()
    }

    Binding {
        target: TvState
        property: "buttonMenu"
        value: root.shown
    }

    // What's behind it blurs as it opens, so what's in it reads (not under an opaque fill).
    ButtonMenuFrost {
        anchors.fill: parent
        visible: root.face.a < 1 && t > 0.001
        // The backdrop picture (the page's own things under the menu step back instead:
        // a captured page shows its see-through parts too bright when blurred).
        behind: TvState.backdropItem
        btn: shape.btn
        up: root.up
        t: root.shown
        endX: root.end.x
        endW: root.endW
        endH: root.endH
        curve: shape.curve
    }

    ButtonMenuShape {
        id: shape

        anchors.fill: parent
        btn: Qt.rect(root.src.x, root.src.y, root.src.width, root.src.height)
        fill: root.face
        up: root.up
        t: root.shown
        endX: root.end.x
        endW: root.endW
        endH: root.endH

        // Clicks on the menu stay in it.
        MouseArea {
            x: shape.panelX
            y: shape.panelY
            width: shape.panelW
            height: shape.panelH
        }
    }

    // The button's own label, sharp over the blur.
    ShaderEffectSource {
        x: root.src.x
        y: root.src.y
        width: root.src.width
        height: root.src.height
        sourceItem: root.btn
        live: true
        visible: root.btn !== null
    }

    // The contents, kept inside the panel as it is right now.
    Item {
        id: clipper

        x: shape.panelX
        y: shape.panelY
        width: shape.panelW
        height: shape.panelH
        clip: true

        // At the panel's full size, fading in as the panel gets there.
        Item {
            id: body

            x: root.end.x - clipper.x
            y: root.end.y - clipper.y
            width: root.endW
            height: root.endH
            opacity: Math.max(0, Math.min(1, (root.shown - 0.55) / 0.45))
        }
    }
}
