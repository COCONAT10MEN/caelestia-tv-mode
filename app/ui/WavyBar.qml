import QtQuick
import qs.services

// A progress line in the Material 3 Expressive style: the played part is a wave while
// something plays and settles into a flat line when paused; the rest is a flat, faint
// track. Round ends throughout.
Item {
    id: root

    property real frac: 0
    property real thick: 6
    property bool playing: false
    property color colour: Colours.palette.m3primary
    property color trackColour: Qt.alpha(Colours.palette.m3onSurface, 0.16)
    property real amplitude: 3
    property real wavelength: 40

    property real amp: playing ? 1 : 0
    property real phase: 0

    implicitHeight: Math.max(thick, 20)

    Behavior on amp {
        NumberAnimation {
            duration: 420
            easing.type: Easing.OutCubic
        }
    }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: root.width * root.frac
        width: Math.max(0, root.width - x)
        height: root.thick
        radius: height / 2
        color: root.trackColour
    }

    WaveLine {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(1, root.width * root.frac)
        height: root.thick + root.amplitude * 2 + 4
        colour: root.colour
        thick: root.thick
        amp: root.amplitude * root.amp
        phase: root.phase
        wavelength: root.wavelength
        taper: 16
    }

    FrameAnimation {
        running: root.amp > 0 && root.visible && TvState.onScreen
        onTriggered: {
            root.phase = (root.phase + frameTime * 5) % (2 * Math.PI);
        }
    }
}
