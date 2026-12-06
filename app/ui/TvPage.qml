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
        if (root.selfAnimated) {
            root.leave();
            destroyTimer.interval = root.outDuration;
        } else {
            root.opacity = 0;
            shift.x = 60;
        }
        destroyTimer.start();
    }

    width: 1920
    height: 1080
    opacity: selfAnimated ? 1 : 0

    Component.onCompleted: {
        opacity = 1;
        shift.x = 0;
    }

    transform: Translate {
        id: shift

        x: root.selfAnimated ? 0 : 60

        Behavior on x {
            Anim {
                type: Anim.DefaultSpatial
            }
        }
    }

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
        x: 96
        y: 48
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

        MouseArea {
            width: 200
            height: 30
            cursorShape: Qt.PointingHandCursor
            onClicked: root.closed()
        }
    }
}
