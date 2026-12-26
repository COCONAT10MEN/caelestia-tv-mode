import QtQuick
import qs.services
import qs.components

// A full-screen page over the tabs (details, settings, search ...). It slides and fades
// in, and out again on dismiss(). B goes back unless nav() handles it.
FocusScope {
    id: root

    property real pixelScale: 1
    property string backdrop: ""
    property string scrim: "page"
    property var hints: [{ button: "accept", label: qsTr("Select") }, { button: "back", label: qsTr("Back") }]
    property bool leaving: false
    // A full page over this one: once it has faded in, this one stops drawing, so
    // nothing of it shows through the page on top (overlay sheets keep it visible).
    readonly property bool covered: {
        const kids = root.parent?.children ?? [];
        let above = false;
        for (let i = 0; i < kids.length; i++) {
            const p = kids[i];
            if (p === root)
                above = true;
            else if (above && !(p.overlay ?? false) && !(p.leaving ?? false))
                return true;
        }
        return false;
    }
    property bool hidden: false
    // The page runs its own open/close animation (a morph): no fade and slide here.
    // dismiss() emits leave() and destroys it after outDuration.
    property bool selfAnimated: false
    property int outDuration: 300
    // The focused thing it was opened from ({x, y, width, height, radius}, or null),
    // read before the page existed: a self-animated page grows out of it.
    property var morphFrom: null
    // That thing's picture (MorphBox).
    property var morphCard: null
    // Opened from a tile or button: the page grows out of it (a container transform:
    // TvRoot's morph box carries the shape, the page zooms in from that spot) and
    // shrinks back into it on dismiss. Off for overlays and pages that animate alone.
    property bool morphs: true
    readonly property bool morphing: morphs && morphFrom !== null && !selfAnimated && !(root["overlay"] ?? false) && !(root["bare"] ?? false)
    readonly property point morphCentre: morphFrom ? Qt.point(morphFrom.x + morphFrom.width / 2, morphFrom.y + morphFrom.height / 2) : Qt.point(960, 540)

    // Coming in / leaving without the sideways slide (just the fade).
    property bool enterSlide: true
    property bool exitSlide: true

    signal dismissing

    signal leave

    signal closed

    visible: !hidden

    // The page owns the mouse: nothing under it (the tabs, the page below an overlay
    // sheet) reacts to hovering or clicks. Right click and the wheel still reach TvRoot
    // (back, up/down).
    MouseArea {
        anchors.fill: parent
        z: -1000
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        enabled: !root.leaving
    }
    onCoveredChanged: {
        if (covered) {
            hideTimer.restart();
        } else {
            hideTimer.stop();
            hidden = false;
        }
    }

    Timer {
        id: hideTimer

        interval: 320
        onTriggered: root.hidden = true
    }

    // Return true when the action was handled; B (back) closes the page otherwise.
    function nav(a: string): bool {
        return false;
    }

    function dismiss(): void {
        if (root.leaving)
            return;
        root.leaving = true;
        root.dismissing();
        if (root.selfAnimated) {
            root.leave();
            destroyTimer.interval = root.outDuration;
        } else if (root.morphing) {
            // TvRoot's morph box photographs it and carries the picture back into the
            // card (it hides the page itself).
            appear.stop();
            destroyTimer.interval = 560;
        } else {
            root.opacity = 0;
            if (root.exitSlide)
                shift.x = 60;
        }
        destroyTimer.start();
    }

    width: 1920
    height: 1080
    opacity: selfAnimated ? 1 : 0

    Component.onCompleted: {
        if (root.morphing) {
            // The box leaves the card first; the page comes in just behind it.
            zoom.k = 1;
            appear.start();
        } else {
            opacity = 1;
            shift.x = 0;
        }
    }

    Timer {
        id: appear

        interval: 110
        onTriggered: root.opacity = 1
    }

    transform: [
        Scale {
            id: zoom

            property real k: root.morphing ? 0.86 : 1

            origin.x: root.morphCentre.x
            origin.y: root.morphCentre.y
            xScale: k
            yScale: k

            Behavior on k {
                NumberAnimation {
                    duration: 520
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.leaving ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
                }
            }
        },
        Translate {
            id: shift

            x: root.selfAnimated || root.morphing || !root.enterSlide ? 0 : 60

            Behavior on x {
                Anim {
                    type: Anim.DefaultSpatial
                }
            }
        }
    ]

    Behavior on opacity {
        NumberAnimation {
            duration: 260
            easing.type: Easing.OutCubic
        }
    }

    Timer {
        id: destroyTimer

        interval: 300
        onTriggered: root.destroy()
    }

    // "B  Back to ..." in the top left.
    property string backLabel: qsTr("Back")

    Row {
        id: backTip

        x: 96
        // On one line with the tips and the clock (TopCorners).
        y: 70 - height / 2
        spacing: 12
        z: 10
        visible: root.backLabel !== "" && TvConfig.data.showHints

        ButtonGlyph {
            anchors.verticalCenter: parent.verticalCenter
            button: "back"
            filled: false
            size: 30
            tint: Qt.alpha(Colours.palette.m3onSurface, 0.8)
        }

        TText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.backLabel
            font.pixelSize: 19
            color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
        }
    }

    // The same as pressing it: a page with steps goes back one.
    MouseArea {
        anchors.fill: backTip
        anchors.margins: -10
        z: 10
        visible: backTip.visible
        cursorShape: Qt.PointingHandCursor
        onClicked: Input.send("back", false)
    }
}
