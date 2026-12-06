import QtQuick
import Quickshell.Widgets
import qs.services

// The moving shapes between places, drawn between the tabs and the pages:
//  - a page opening from a card: the card (a snapshot of it) grows into the whole
//    screen while the page zooms in out of it, and shrinks back into the card when the
//    page closes (a container transform);
//  - the profile picked in "Who's watching?" flying into the navigation bar.
Item {
    id: root

    property var from: ({ x: 0, y: 0, width: 1, height: 1, radius: 0 })
    // 0: the card, 1: the whole screen.
    property real k: 0
    property real fade: 0
    property var grab: null

    function lerp(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }

    function open(src: var, item: Item): void {
        if (!src)
            return;
        closeAnim.stop();
        root.from = src;
        root.grab = null;
        // A snapshot of a picture card goes along; small things (icons) just grow.
        if (item && item.width > 140 && item.height > 90)
            item.grabToImage(r => root.grab = r);
        root.k = 0;
        root.fade = 1;
        openAnim.restart();
    }

    function close(src: var): void {
        if (!src)
            return;
        openAnim.stop();
        root.from = src;
        closeAnim.restart();
    }

    ParallelAnimation {
        id: openAnim

        NumberAnimation {
            target: root
            property: "k"
            from: 0
            to: 1
            duration: 520
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
        }
        SequentialAnimation {
            PauseAnimation {
                duration: 230
            }
            NumberAnimation {
                target: root
                property: "fade"
                to: 0
                duration: 290
                easing.type: Easing.OutCubic
            }
        }
    }

    ParallelAnimation {
        id: closeAnim

        NumberAnimation {
            target: root
            property: "k"
            from: 1
            to: 0
            duration: 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.3, 0, 0.8, 0.15, 1, 1]
        }
        SequentialAnimation {
            NumberAnimation {
                target: root
                property: "fade"
                to: 1
                duration: 160
            }
            PauseAnimation {
                duration: 200
            }
            NumberAnimation {
                target: root
                property: "fade"
                to: 0
                duration: 120
            }
        }
    }

    ClippingRectangle {
        visible: root.fade > 0
        opacity: root.fade
        x: root.lerp(root.from.x, 0, root.k)
        y: root.lerp(root.from.y, 0, root.k)
        width: root.lerp(root.from.width, root.width, root.k)
        height: root.lerp(root.from.height, root.height, root.k)
        radius: root.lerp(root.from.radius, 0, root.k)
        color: Qt.alpha(Colours.palette.m3surfaceContainer, root.grab ? 1 : 0.94)

        Image {
            anchors.fill: parent
            visible: root.grab !== null
            source: root.grab?.url ?? ""
            fillMode: Image.PreserveAspectCrop
            // Dims as it grows, so the page coming in reads over it.
            opacity: 1 - root.k * 0.55
        }
    }

    // ------------------------------------------------------------------ profile flight

    Connections {
        target: Morph

        function onProfileFlight(src: var, profile: var): void {
            const to = Morph.rectOf("navProfile", root);
            if (!src || !to)
                return;
            flyer.profile = profile;
            flyer.a = src;
            flyer.b = to;
            flyer.t = 0;
            flight.restart();
        }
    }

    Item {
        id: flyer

        property var profile: null
        property var a: ({ x: 0, y: 0, width: 1, height: 1 })
        property var b: ({ x: 0, y: 0, width: 1, height: 1 })
        property real t: 0
        // Rises a little on the way, like it is being carried.
        readonly property real lift: Math.sin(t * Math.PI) * 60

        visible: flight.running
        x: root.lerp(a.x, b.x, t)
        y: root.lerp(a.y, b.y, t) - lift
        width: root.lerp(a.width, b.width, t)
        height: width

        ProfileAvatar {
            anchors.fill: parent
            profile: flyer.profile
            size: parent.width
        }
    }

    NumberAnimation {
        id: flight

        target: flyer
        property: "t"
        from: 0
        to: 1
        duration: 760
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.2, 0, 0, 1, 1, 1]
    }
}
