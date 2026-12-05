import QtQuick
import qs.services

// Text in TV mode: Rubik. Drawn natively (hinted to the pixel grid, like the desktop
// shell) when the layout is 1:1 with the screen, as curves when it is scaled up.
// `animate`: a new text fades in instead of popping (for text that follows focus).
Text {
    id: root

    property bool animate: false

    color: Colours.palette.m3onSurface
    font.family: "Rubik"
    font.pixelSize: 20
    renderType: TvState.crispText ? Text.NativeRendering : Text.CurveRendering
    elide: Text.ElideRight
    textFormat: Text.PlainText

    Behavior on text {
        enabled: root.animate

        SequentialAnimation {
            NumberAnimation {
                target: root
                property: "opacity"
                to: 0
                duration: 90
                easing.type: Easing.InQuad
            }
            PropertyAction {}
            NumberAnimation {
                target: root
                property: "opacity"
                to: 1
                duration: 200
                easing.type: Easing.OutCubic
            }
        }
    }
}
