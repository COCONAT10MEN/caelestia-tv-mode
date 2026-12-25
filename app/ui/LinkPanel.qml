import QtQuick
import qs.services
import qs.components

// The panel Home Link's pages sit in: as big as Settings, which it covers, grown out of
// the row it was opened from and going back into it, with its tips in its own corner.
TvPage {
    id: root

    readonly property bool overlay: true
    readonly property bool coversScreen: true
    property string title
    property real shown: 0
    readonly property real panelWidth: 1360
    readonly property real panelHeight: 900
    readonly property color base: panel.color
    default property alias content: inner.data

    readonly property var src: root.morphFrom ?? { x: 960 - 200, y: 540 - 40, width: 400, height: 80, radius: 40 }

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 320
    onLeave: shown = 0
    Component.onCompleted: shown = 1

    function lerp(a: real, b: real): real {
        return a + (b - a) * root.shown;
    }

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 320 : 560
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45 * root.shown)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    Rectangle {
        id: panel

        x: root.lerp(root.src.x, (1920 - root.panelWidth) / 2)
        y: root.lerp(root.src.y, (1080 - root.panelHeight) / 2)
        width: root.lerp(root.src.width, root.panelWidth)
        height: root.lerp(root.src.height, root.panelHeight)
        radius: root.lerp(root.src.radius ?? 36, 44)
        // (The row's colour first: Settings under it has the panel's own.)
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1 + 0.18 * (1 - root.shown)))
        clip: true

        MouseArea {
            anchors.fill: parent
        }

        Item {
            id: inner

            width: root.panelWidth
            height: root.panelHeight
            opacity: Math.max(0, root.shown * 1.8 - 0.8)

            TText {
                x: 68
                y: 44
                text: root.title
                font.pixelSize: 44
                font.weight: 700
            }

            Hints {
                anchors.right: parent.right
                anchors.rightMargin: 52
                y: 60
                showHome: false
                hints: root.hints
            }
        }
    }
}
