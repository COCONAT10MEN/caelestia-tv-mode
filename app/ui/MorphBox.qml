import QtQuick
import Quickshell.Widgets
import qs.services

// The moving shape between a card and its page, drawn between the tabs and the pages:
// a page opening from a card: the card (a snapshot of it) grows into the whole screen
// while the page zooms in out of it; when the page closes, a snapshot of the page
// shrinks back into the card, turning into the card on the way (a container transform).
Item {
    id: root

    property var from: ({ x: 0, y: 0, width: 1, height: 1, radius: 0 })
    // 0: the card, 1: the whole screen.
    property real k: 0
    property real fade: 0
    property var grab: null
    // The page as it was when it closed (what shrinks back into the card).
    property var pageGrab: null
    property bool closing: false
    // The backdrop: it isn't in the page's picture, so it's drawn behind that, live.
    property Item behind: null
    property real pixelScale: 1
    readonly property real pageOpacity: Math.min(1, Math.max(0, (root.k - 0.15) / 0.55))

    function lerp(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }

    // The page keeps the card's picture: another page can open over it before it closes.
    function open(src: var, item: Item, page: Item): void {
        if (!src)
            return;
        closeAnim.stop();
        startClose.stop();
        root.closing = false;
        root.pageGrab = null;
        root.from = src;
        root.grab = null;
        // A snapshot of a picture card goes along; small things (icons) just grow.
        if (item && item.width > 140 && item.height > 90)
            item.grabToImage(r => {
                if (page)
                    page.morphCard = r;
                if (!root.closing)
                    root.grab = r;
            });
        root.k = 0;
        root.fade = 1;
        openAnim.restart();
    }

    function close(src: var, page: Item): void {
        if (!src)
            return;
        openAnim.stop();
        root.from = src;
        root.closing = true;
        root.pageGrab = null;
        root.grab = page?.morphCard ?? null;
        root.k = 1;
        root.fade = 1;
        // The page is photographed, then hidden: its picture is what shrinks away.
        root.page = page;
        if (page && page.grabToImage(r => {
            root.pageGrab = r;
            root.go();
        })) {
            startClose.restart();
        } else {
            if (page)
                page.opacity = 0;
            root.go();
        }
    }

    property Item page: null

    function go(): void {
        if (!root.closing || closeAnim.running)
            return;
        startClose.stop();
        if (root.page) {
            root.page.hidden = true;
            root.page = null;
        }
        closeAnim.restart();
    }

    // (If the picture never comes, shrink anyway.)
    Timer {
        id: startClose

        interval: 90
        onTriggered: {
            if (root.page)
                root.page.opacity = 0;
            root.page = null;
            root.go();
        }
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
            duration: 480
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.2, 0, 0, 1, 1, 1]
        }
        SequentialAnimation {
            PauseAnimation {
                duration: 360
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
        color: Qt.alpha(Colours.palette.m3surfaceContainer, root.grab || root.closing ? 1 : 0.94)

        Image {
            anchors.fill: parent
            visible: root.grab !== null
            source: root.grab?.url ?? ""
            fillMode: Image.PreserveAspectCrop
            // Dims as it grows, so the page coming in reads over it; back to the card
            // itself as the page shrinks into it.
            opacity: root.closing ? 1 : 1 - root.k * 0.55
        }

        ShaderEffectSource {
            anchors.fill: parent
            visible: sourceItem !== null
            sourceItem: root.closing && root.fade > 0 ? root.behind : null
            textureSize: Qt.size(Math.round(root.width * root.pixelScale), Math.round(root.height * root.pixelScale))
            smooth: true
            opacity: root.pageOpacity
        }

        // The closing page, fading into the card as it gets small.
        Image {
            anchors.fill: parent
            visible: root.closing && root.pageGrab !== null
            source: root.pageGrab?.url ?? ""
            fillMode: Image.Stretch
            smooth: true
            mipmap: true
            opacity: root.pageOpacity
        }
    }
}
