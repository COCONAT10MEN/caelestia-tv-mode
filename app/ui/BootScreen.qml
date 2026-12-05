import QtQuick
import QtQuick.Shapes
import qs.services
import qs.components
import qs.modules.nexus.common

// The wake-up animation: Caelestia's own AnimatedLogo (unchanged) over a soft
// primary-tinted glow, then "Caelestia" + TV rising in at 2.1 s and the greeting at
// 2.35 s. About 3 s in all, then `finished` (the caller cross-fades into Home).
Item {
    id: root

    signal finished

    property bool started: false

    function skip(): void {
        done.stop();
        root.finished();
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.darker(Colours.palette.m3surfaceContainerLowest, 1.5)
    }

    // Glow: 1100 px, primary at 20 % fading out by 60 %; grows in from 0.6 over 1.6 s.
    Shape {
        id: glow

        width: 1100
        height: 1100
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -50
        preferredRendererType: Shape.CurveRenderer
        opacity: 0
        scale: 0.6

        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: 550
                centerY: 550
                focalX: 550
                focalY: 550
                centerRadius: 550
                focalRadius: 0

                GradientStop {
                    position: 0
                    color: Qt.alpha(Colours.palette.m3primary, 0.2)
                }
                GradientStop {
                    position: 0.6
                    color: Qt.alpha(Colours.palette.m3primary, 0)
                }
            }

            PathRectangle {
                width: 1100
                height: 1100
            }
        }

        SequentialAnimation {
            running: root.started

            PauseAnimation {
                duration: 200
            }
            ParallelAnimation {
                NumberAnimation {
                    target: glow
                    property: "scale"
                    to: 1
                    duration: 1600
                    easing.type: Easing.OutCubic
                }
                SequentialAnimation {
                    NumberAnimation {
                        target: glow
                        property: "opacity"
                        to: 1
                        duration: 960
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: glow
                        property: "opacity"
                        to: 0.85
                        duration: 640
                    }
                }
            }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 18

        // The logo box from the mockup (420 x 414); the logo itself is 128 x 90.38 at 3.09x.
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 420
            height: 414

            Loader {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 0
                width: 128 * 3.09
                height: 90.38 * 3.09
                active: root.started

                sourceComponent: AnimatedLogo {}
                // A TV in the badge instead of the KDE mark.
                onLoaded: bootBadge.logo = item
            }

            TvBadge {
                id: bootBadge
            }
        }

        Row {
            id: wordmark

            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 18
            opacity: 0

            transform: Translate {
                id: wordmarkShift

                y: 24
            }

            TText {
                anchors.verticalCenter: parent.verticalCenter
                text: "Caelestia"
                font.pixelSize: 64
                font.weight: 600
                font.letterSpacing: -1.28
            }

            TvPill {
                anchors.verticalCenter: parent.verticalCenter
                fontSize: 22
            }
        }

        TText {
            id: greeting

            anchors.horizontalCenter: parent.horizontalCenter
            text: TvState.userName ? qsTr("Welcome back, %1").arg(TvState.userName) : qsTr("Welcome back")
            font.pixelSize: 28
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
            opacity: 0

            transform: Translate {
                id: greetingShift

                y: 24
            }
        }
    }

    // "TV connected · HDMI-A-2 · 3840 × 2160 @ 60 Hz"
    Row {
        x: 64
        y: 56
        spacing: 12
        visible: TvConfig.showConnection && TvState.screenName !== ""

        Symbol {
            anchors.verticalCenter: parent.verticalCenter
            text: "tv"
            size: 24
            weight: 400
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }

        TText {
            anchors.verticalCenter: parent.verticalCenter
            text: [qsTr("TV connected"), TvState.screenName, TvState.modeText].filter(s => s).join(" · ")
            font.pixelSize: 18
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }
    }

    // rise: 0.7 s, cubic-bezier(.2,.8,.2,1)
    component Rise: ParallelAnimation {
        id: rise

        property Item item
        property Translate shift
        property int delay

        SequentialAnimation {
            PauseAnimation {
                duration: rise.delay
            }
            ParallelAnimation {
                NumberAnimation {
                    target: rise.item
                    property: "opacity"
                    to: 1
                    duration: 700
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.2, 0.8, 0.2, 1, 1, 1]
                }
                NumberAnimation {
                    target: rise.shift
                    property: "y"
                    to: 0
                    duration: 700
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.2, 0.8, 0.2, 1, 1, 1]
                }
            }
        }
    }

    Rise {
        running: root.started
        item: wordmark
        shift: wordmarkShift
        delay: 2100
    }

    Rise {
        running: root.started
        item: greeting
        shift: greetingShift
        delay: 2350
    }

    Timer {
        id: done

        running: root.started
        interval: 3100
        onTriggered: root.finished()
    }
}
