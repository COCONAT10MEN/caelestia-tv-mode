import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.services
import qs.components

// The full-screen backdrop of whatever has focus, cross-fading (about 700 ms) when focus
// moves, under a dark fade tinted with the palette's surface colour so text stays readable.
// With no artwork it shows soft glows in the palette's colours instead.
Item {
    id: root

    property string source: ""
    // How far the fades reach: "hero" (Home, Games), "page" (Show, Details), "none".
    property string scrim: "hero"
    // How far across the words on it reach (0..1), for a long title: the shade goes along.
    property real reach: 0

    Behavior on reach {
        NumberAnimation {
            duration: 300
            easing.type: Easing.OutCubic
        }
    }
    property real pixelScale: 1
    // Blurred right across (music covers: small and square, so they'd look rough).
    property bool soft: false

    readonly property color tint: Colours.palette.m3surfaceContainerLowest

    property int front: 0

    onSourceChanged: swap()
    Component.onCompleted: swap()

    function swap(): void {
        const next = root.front === 0 ? imgB : imgA;
        const cur = root.front === 0 ? imgA : imgB;
        if ((cur.source.toString() === toUrl(root.source)) && cur.opacity > 0)
            return;
        next.source = toUrl(root.source);
        if (root.source === "" || next.status === Image.Ready)
            show(next);
    }

    function toUrl(p: string): string {
        if (!p)
            return "";
        return p.startsWith("/") ? "file://" + p : p;
    }

    function show(img: Image): void {
        root.front = img === imgA ? 0 : 1;
        imgA.opacity = root.front === 0 && imgA.source.toString() !== "" ? 1 : 0;
        imgB.opacity = root.front === 1 && imgB.source.toString() !== "" ? 1 : 0;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.darker(root.tint, 1.35)
    }

    // Placeholder glows (no artwork).
    Shape {
        id: glows

        anchors.fill: parent
        opacity: imgA.opacity + imgB.opacity < 0.5 ? 1 : 0
        preferredRendererType: Shape.CurveRenderer

        Behavior on opacity {
            NumberAnimation {
                duration: 700
            }
        }

        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: glows.width * 0.72
                centerY: glows.height * 0.38
                focalX: centerX
                focalY: centerY
                centerRadius: glows.width * 0.42
                focalRadius: 0

                GradientStop {
                    position: 0
                    color: Qt.alpha(Colours.palette.m3primary, 0.55)
                }
                GradientStop {
                    position: 1
                    color: "transparent"
                }
            }

            PathRectangle {
                width: glows.width
                height: glows.height
            }
        }

        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: glows.width * 0.88
                centerY: glows.height * 0.82
                focalX: centerX
                focalY: centerY
                centerRadius: glows.width * 0.38
                focalRadius: 0

                GradientStop {
                    position: 0
                    color: Qt.alpha(Colours.palette.m3tertiary, 0.45)
                }
                GradientStop {
                    position: 1
                    color: "transparent"
                }
            }

            PathRectangle {
                width: glows.width
                height: glows.height
            }
        }
    }

    Item {
        anchors.fill: parent
        layer.enabled: root.soft
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 1
            blurMax: 64
            saturation: 0.15
        }

        BackdropImage {
            id: imgA

            onReady: if (root.front === 1 || opacity === 0) root.show(imgA)
        }

        BackdropImage {
            id: imgB

            onReady: if (root.front === 0 || opacity === 0) root.show(imgB)
        }
    }

    // A blurred (soft) backdrop is all colour and no shadow: dim it evenly, so light
    // covers don't wash out the clock and the text on the right.
    Rectangle {
        anchors.fill: parent
        visible: root.soft
        color: Qt.alpha(root.tint, 0.5)
    }

    // Fills the screen, zoomed only as much as that needs, from the picture's middle (Steam's
    // wide game art too, so it shows the same scene as its landscape card).
    component BackdropImage: Image {
        signal ready

        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        horizontalAlignment: Image.AlignHCenter
        verticalAlignment: Image.AlignVCenter
        asynchronous: true
        cache: true
        smooth: true
        opacity: 0
        // Decoded to cover the screen (both sides: a wide picture decoded only 1920 across
        // came out too short and was blown up, blurry).
        sourceSize.width: Math.round(1920 * root.pixelScale)
        sourceSize.height: Math.round(1080 * root.pixelScale)
        onStatusChanged: {
            if (status === Image.Ready && source.toString() === root.toUrl(root.source))
                ready();
        }

        Behavior on opacity {
            NumberAnimation {
                duration: 700
                easing.type: Easing.InOutQuad
            }
        }
    }

    // From the top too, held as far as the line with the tips and the clock (they sit there on
    // every screen, over any art), then fading out.
    // A header that took a second line (Fit) gets the shade reaching down past it too.
    property real shadeTo: 194

    Behavior on shadeTo {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: root.scrim !== "none"
        gradient: Gradient {
            GradientStop {
                position: 0
                color: Qt.alpha(root.tint, 0.78)
            }
            GradientStop {
                position: (root.shadeTo - 104) / 1080
                color: Qt.alpha(root.tint, 0.62)
            }
            GradientStop {
                position: (root.shadeTo + 46) / 1080
                color: Qt.alpha(root.tint, 0)
            }
        }
    }

    // The dark fade: from the left (behind the text) and from the bottom (behind the rows).
    Rectangle {
        anchors.fill: parent
        visible: root.scrim !== "none"
        gradient: Gradient {
            orientation: Gradient.Horizontal

            GradientStop {
                position: 0
                color: Qt.alpha(root.tint, 0.95)
            }
            GradientStop {
                position: Math.min(0.84, Math.max(root.scrim === "page" ? 0.38 : 0.36, root.reach - 0.06))
                color: Qt.alpha(root.tint, root.scrim === "page" ? 0.7 : 0.72)
            }
            GradientStop {
                position: Math.min(1, Math.max(root.scrim === "page" ? 0.7 : 0.68, root.reach + 0.2))
                color: Qt.alpha(root.tint, 0)
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: root.scrim !== "none"
        gradient: Gradient {
            GradientStop {
                position: root.scrim === "page" ? 0.3 : 0.38
                color: Qt.alpha(root.tint, 0)
            }
            GradientStop {
                position: root.scrim === "page" ? 0.55 : 0.64
                color: Qt.alpha(root.tint, root.scrim === "page" ? 0.75 : 0.55)
            }
            GradientStop {
                position: 1
                color: Qt.alpha(root.tint, 0.98)
            }
        }
    }
}
