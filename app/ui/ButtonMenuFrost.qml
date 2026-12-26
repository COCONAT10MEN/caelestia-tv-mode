import QtQuick
import QtQuick.Effects
import qs.services

// What's behind a button's menu (ButtonMenuShape), blurred more as the menu opens, so
// the menu's own text reads clearly. Same shape settings as the menu; fill the screen.
// On Caelestia TV OS a plain dark fill does that instead: the blur is a lot of work for
// an old laptop's graphics.
Item {
    id: root

    // Captured and blurred, stretched over this item: first `behind`, then `over` on top.
    property Item behind: null
    property Item over: null
    property alias btn: mask.btn
    property alias t: mask.t
    property alias up: mask.up
    property alias endX: mask.endX
    property alias endW: mask.endW
    property alias endH: mask.endH
    property alias curve: mask.curve

    visible: t > 0.001
    readonly property bool plain: Os.enabled

    Loader {
        anchors.fill: parent
        active: root.plain && root.t > 0.001
        sourceComponent: ButtonMenuShape {
            btn: root.btn
            t: root.t
            up: root.up
            endX: root.endX
            endW: root.endW
            endH: root.endH
            curve: root.curve
            fill: Qt.alpha(Colours.palette.m3surfaceContainerLow, 0.94 * root.t)
        }
    }

    Item {
        id: under

        anchors.fill: parent
        layer.enabled: !root.plain
        visible: false

        ShaderEffectSource {
            anchors.fill: parent
            sourceItem: root.behind
            live: root.visible && !root.plain
            visible: root.behind !== null && !root.plain
        }

        ShaderEffectSource {
            anchors.fill: parent
            sourceItem: root.over
            live: root.visible && !root.plain
            visible: root.over !== null && !root.plain
        }
    }

    Item {
        id: maskBox

        anchors.fill: parent
        layer.enabled: !root.plain
        visible: false

        ButtonMenuShape {
            id: mask

            anchors.fill: parent
            fill: "white"
        }
    }

    MultiEffect {
        anchors.fill: parent
        visible: !root.plain
        source: under
        blurEnabled: true
        blur: Math.min(1, root.t * 1.4)
        blurMax: 64
        // (Padding would stretch the mask off the shape.)
        autoPaddingEnabled: false
        maskEnabled: true
        maskSource: maskBox
    }
}
