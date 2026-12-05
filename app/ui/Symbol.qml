import QtQuick
import qs.services

// A Material Symbols Rounded icon. `fill` animates the font's FILL axis (0 outlined, 1 filled),
// in steps of 0.1 like the desktop shell, so an animation reuses a few rendered glyphs
// instead of rasterising a new one every frame. Drawn the same way as TText.
Text {
    id: root

    property real fill: 0
    property real size: 24
    property int weight: 500

    color: Colours.palette.m3onSurface
    font.family: "Material Symbols Rounded"
    font.pixelSize: size
    font.variableAxes: ({ "FILL": Math.round(root.fill * 10) / 10, "wght": root.weight, "GRAD": 0, "opsz": Math.max(20, Math.min(48, root.size)) })
    renderType: TvState.crispText ? Text.NativeRendering : Text.CurveRendering
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
}
