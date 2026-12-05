import QtQuick
import qs.services

// Text in TV mode: Rubik, drawn as curves so it stays sharp at any TV resolution.
Text {
    color: Colours.palette.m3onSurface
    font.family: "Rubik"
    font.pixelSize: 20
    renderType: Text.CurveRendering
    elide: Text.ElideRight
    textFormat: Text.PlainText
}
