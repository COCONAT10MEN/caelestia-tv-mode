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

    Canvas {
        id: wave

        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(1, root.width * root.frac)
        height: root.thick + root.amplitude * 2 + 4
        renderStrategy: Canvas.Cooperative

        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const t = root.thick;
            const w = width;
            if (w < t)
                return;
            const mid = height / 2;
            const a = root.amplitude * root.amp;
            ctx.strokeStyle = root.colour;
            ctx.lineWidth = t;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.beginPath();
            const x0 = t / 2;
            const x1 = Math.max(x0, w - t / 2);
            let first = true;
            for (let x = x0; x <= x1 + 2.9; x += 3) {
                const xx = Math.min(x, x1);
                const edge = Math.max(0, Math.min(1, (xx - x0) / 16, (x1 - xx) / 16));
                const y = mid + Math.sin(xx / root.wavelength * 2 * Math.PI - root.phase) * a * edge;
                if (first)
                    ctx.moveTo(xx, y);
                else
                    ctx.lineTo(xx, y);
                first = false;
            }
            ctx.stroke();
        }
    }

    onAmpChanged: wave.requestPaint()
    onThickChanged: wave.requestPaint()
    onColourChanged: wave.requestPaint()
    onFracChanged: if (amp === 0) wave.requestPaint()

    FrameAnimation {
        running: root.amp > 0 && root.visible
        onTriggered: {
            root.phase = (root.phase + frameTime * 5) % (2 * Math.PI);
            wave.requestPaint();
        }
    }
}
