import QtQuick
import qs.services
import qs.components

// The look of the setup and install pages: on the left what's asked, in large type; on the
// right the answers (the page's own content); where you are at the bottom. A plain dark page,
// nothing moving but the change from one question to the next.
Item {
    id: root

    property string icon: ""
    property string title: ""
    property string text: ""
    property bool wrong: false
    // How many questions, and which one this is (no dots with fewer than two).
    property int count: 0
    property int step: 0
    readonly property color base: ground.color
    default property alias content: right.data
    // Something instead of the icon (the profile's picture).
    property alias badge: badgeBox.data
    property bool hasBadge: false

    readonly property real rightWidth: right.width

    // The next question in: old out, `change()`, new in.
    function swap(dir: int, change: var): void {
        anim.stop();
        anim.dir = dir;
        anim.change = change;
        anim.start();
    }
    readonly property bool swapping: anim.running && inner.leaving

    anchors.fill: parent

    Rectangle {
        id: ground

        anchors.fill: parent
        color: Colours.palette.m3surfaceContainerLowest
    }

    SequentialAnimation {
        id: anim

        property int dir: 1
        property var change: null

        ScriptAction {
            script: inner.leaving = true
        }
        NumberAnimation {
            target: inner
            property: "opacity"
            to: 0
            duration: 120
            easing.type: Easing.InQuad
        }
        ScriptAction {
            script: {
                inner.leaving = false;
                anim.change?.();
                inner.x = 48 * anim.dir;
            }
        }
        ParallelAnimation {
            NumberAnimation {
                target: inner
                property: "opacity"
                to: 1
                duration: 260
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: inner
                property: "x"
                to: 0
                duration: 360
                easing.type: Easing.OutCubic
            }
        }
    }

    Item {
        id: inner

        property bool leaving: false

        width: parent.width
        height: parent.height

        Column {
            x: 160
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -20
            width: 680
            spacing: 26

            Item {
                id: badgeBox

                visible: root.hasBadge
                width: childrenRect.width
                height: childrenRect.height
            }

            Rectangle {
                visible: !root.hasBadge
                width: 96
                height: 96
                radius: 30
                color: root.wrong ? Colours.palette.m3errorContainer : Colours.palette.m3primaryContainer

                Symbol {
                    anchors.centerIn: parent
                    text: root.icon
                    size: 50
                    fill: 1
                    color: root.wrong ? Colours.palette.m3onErrorContainer : Colours.palette.m3onPrimaryContainer
                }
            }

            TText {
                width: parent.width
                text: root.title
                font.pixelSize: 60
                font.weight: 700
                font.letterSpacing: -1
                lineHeight: 1.05
                wrapMode: Text.WordWrap
            }

            TText {
                width: parent.width
                visible: text !== ""
                text: root.text
                font.pixelSize: 24
                lineHeight: 1.3
                color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
                wrapMode: Text.WordWrap
            }
        }

        Item {
            id: right

            x: 960
            y: 150
            width: 800
            height: 780
        }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - 84
        spacing: 10
        visible: root.count > 1

        Repeater {
            model: root.count

            Rectangle {
                required property int index

                width: index === root.step ? 30 : 10
                height: 10
                radius: 5
                color: index <= root.step ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.25)

                Behavior on width {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }
            }
        }
    }
}
