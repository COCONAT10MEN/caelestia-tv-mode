import QtQuick
import QtQuick.Shapes

// A menu opening out of a button, as Caelestia's bar opens into its pop-outs: the
// button's near half keeps its shape, its sides carry on and sweep out in one curve into
// the panel (whose top edge so sits a curve's height below the buttons beside it, never
// touching them). One shape in the button's own fill, so it reads as the button opening
// up; the button itself draws no fill meanwhile (its label and icon stay the real ones).
// Fill the parent (screen coordinates); put the menu's contents in panelX/Y/W/H.
Item {
    id: root

    // The button, in this item's coordinates.
    property rect btn
    property color fill
    // 0 the button alone, 1 open.
    property real t: 0
    // Open above the button instead of below.
    property bool up: false
    // The panel when open.
    property real endX
    property real endW
    property real endH
    property real panelRadius: 28
    property real curve: 18

    readonly property real bx: btn.x
    readonly property real bw: btn.width
    readonly property real bh: btn.height
    readonly property real br: Math.min(bw, bh) / 2
    readonly property real by: btn.y
    readonly property real cy: by + bh / 2
    // The panel starts as the button's far half (so closed it's just the button) and
    // opens out: the sides run on to the button's edge, then curve out.
    // First the sides run on past the row (td), only then does it widen (tw): it never
    // reaches under the buttons beside it before it's below them. Its height grows all along.
    readonly property real td: Math.min(1, t / 0.3)
    readonly property real tw: Math.max(0, (t - 0.3) / 0.7)
    readonly property real ys: cy + (bh / 2) * td
    readonly property real px: lerp(bx, endX, tw)
    readonly property real pw: lerp(bw, endW, tw)
    readonly property real gl: bx - px
    readonly property real gr: px + pw - bx - bw
    readonly property real fl: Math.min(curve * tw, gl / 2)
    readonly property real fr: Math.min(curve * tw, gr / 2)
    readonly property real f: curve * tw
    readonly property real py: ys + f
    readonly property real ph: lerp(bh / 2, endH, t)
    // (Closed, the far corners are the button's own round ends: the panel is just as tall.)
    readonly property real pr: Math.max(0, Math.min(lerp(br, panelRadius, tw), ph - Math.max(tl, tr), pw / 2))
    readonly property real tl: Math.max(0, Math.min(24, gl - fl))
    readonly property real tr: Math.max(0, Math.min(24, gr - fr))

    // The panel on screen, for its contents.
    readonly property real panelX: px
    readonly property real panelY: up ? my(py + ph) : py
    readonly property real panelW: pw
    readonly property real panelH: ph

    function lerp(a: real, b: real, k: real): real {
        return a + (b - a) * k;
    }
    // Worked out going down; above the button it's the same mirrored.
    function my(y: real): real {
        return up ? 2 * cy - y : y;
    }

    readonly property int cw: up ? PathArc.Counterclockwise : PathArc.Clockwise
    readonly property int ccw: up ? PathArc.Clockwise : PathArc.Counterclockwise

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillRule: ShapePath.WindingFill
            fillColor: root.fill

            // The button's near half...
            startX: root.bx
            startY: root.my(root.cy)
            PathArc { x: root.bx + root.br; y: root.my(root.by); radiusX: root.br; radiusY: root.br; direction: root.cw }
            PathLine { x: root.bx + root.bw - root.br; y: root.my(root.by) }
            PathArc { x: root.bx + root.bw; y: root.my(root.cy); radiusX: root.br; radiusY: root.br; direction: root.cw }
            // ...its side on, curving out into the panel...
            PathLine { x: root.bx + root.bw; y: root.my(root.py - root.fr) }
            PathArc { x: root.bx + root.bw + root.fr; y: root.my(root.py); radiusX: root.fr; radiusY: root.fr; direction: root.ccw }
            PathLine { x: root.px + root.pw - root.tr; y: root.my(root.py) }
            PathArc { x: root.px + root.pw; y: root.my(root.py + root.tr); radiusX: root.tr; radiusY: root.tr; direction: root.cw }
            PathLine { x: root.px + root.pw; y: root.my(root.py + root.ph - root.pr) }
            PathArc { x: root.px + root.pw - root.pr; y: root.my(root.py + root.ph); radiusX: root.pr; radiusY: root.pr; direction: root.cw }
            PathLine { x: root.px + root.pr; y: root.my(root.py + root.ph) }
            PathArc { x: root.px; y: root.my(root.py + root.ph - root.pr); radiusX: root.pr; radiusY: root.pr; direction: root.cw }
            PathLine { x: root.px; y: root.my(root.py + root.tl) }
            PathArc { x: root.px + root.tl; y: root.my(root.py); radiusX: root.tl; radiusY: root.tl; direction: root.cw }
            PathLine { x: root.bx - root.fl; y: root.my(root.py) }
            PathArc { x: root.bx; y: root.my(root.py - root.fl); radiusX: root.fl; radiusY: root.fl; direction: root.ccw }
            PathLine { x: root.bx; y: root.my(root.cy) }
        }
    }
}
