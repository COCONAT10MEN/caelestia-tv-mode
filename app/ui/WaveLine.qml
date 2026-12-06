import QtQuick

// The played part of a progress line: a round-capped stroke along a sine wave that
// flattens near both ends (a flat line when amp is 0). Drawn by a small GPU shader,
// so the moving wave only changes "phase": nothing is repainted on the CPU per frame.
// Source: shaders/wave.frag (the build command is at its top).
ShaderEffect {
    property color colour: "white"
    property real thick: 6
    // How far the wave swings either side, in pixels (0 = flat).
    property real amp: 0
    property real phase: 0
    property real wavelength: 40
    // Over how many pixels the wave flattens into each end.
    property real taper: 16

    readonly property real w: width
    readonly property real h: height

    fragmentShader: Qt.resolvedUrl("shaders/wave.frag.qsb")
}
