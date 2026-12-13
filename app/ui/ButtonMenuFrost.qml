import QtQuick
import QtQuick.Effects

// What's behind a button's menu (ButtonMenuShape), blurred more as the menu opens, so
// the menu's own text reads clearly. Same shape settings as the menu; fill the screen.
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

    Item {
        id: under

        anchors.fill: parent
        layer.enabled: true
        visible: false

        ShaderEffectSource {
            anchors.fill: parent
            sourceItem: root.behind
            live: root.visible
            visible: root.behind !== null
        }

        ShaderEffectSource {
            anchors.fill: parent
            sourceItem: root.over
            live: root.visible
            visible: root.over !== null
        }
    }

    Item {
        id: maskBox

        anchors.fill: parent
        layer.enabled: true
        visible: false

        ButtonMenuShape {
            id: mask

            anchors.fill: parent
            fill: "white"
        }
    }

    MultiEffect {
        anchors.fill: parent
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
