import QtQuick
import qs.services
import qs.components

// A name to type, at the bottom of a page: start(title, name), then saved(name). The page
// hands it its nav and typed text while it's open.
Item {
    id: root

    property bool open: false
    property string title: ""
    property string text: ""
    // A password: dots, with a key to look at it, and saved exactly as typed.
    property bool secret: false
    // (On a keyboard Enter does both, and O is a letter to type.)
    readonly property var hints: Os.enabled && !Input.usingPad ? [
        { button: "accept", label: keyboard.picking ? qsTr("Type") : qsTr("Save") },
        { button: "back", label: qsTr("Cancel") }
    ] : [
        { button: "accept", label: qsTr("Type") },
        { button: "options", label: qsTr("Save") },
        { button: "back", label: qsTr("Cancel") }
    ]

    signal saved(string name)

    anchors.fill: parent
    z: 10

    function start(title: string, name: string): void {
        root.title = title;
        root.text = name;
        keyboard.text = name;
        keyboard.revealed = false;
        keyboard.row = 1;
        keyboard.col = 0;
        root.open = true;
    }

    function save(): void {
        root.open = false;
        const t = root.secret ? root.text : root.text.trim();
        if (t)
            root.saved(t);
    }

    function type(t: string): void {
        keyboard.type(t);
    }

    function nav(a: string): void {
        if (a === "back")
            root.open = false;
        else if (a === "options")
            root.save();
        else
            keyboard.nav(a);
    }

    // While typing: the page dims a little, the entry sits bottom centre.
    Rectangle {
        anchors.fill: parent
        z: 9
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.55)
        opacity: root.open ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 96
        width: keyboard.implicitWidth + 64
        height: kcol.implicitHeight + 64
        radius: 32
        color: Colours.palette.m3surfaceContainerHigh
        opacity: root.open ? 1 : 0
        visible: opacity > 0
        z: 10

        Behavior on opacity {
            Anim {
                type: Anim.FastEffects
            }
        }

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: kcol

            x: 32
            y: 32
            spacing: 20

            TText {
                text: root.title
                font.pixelSize: 24
                font.weight: 600
            }

            Rectangle {
                width: keyboard.implicitWidth
                height: 60
                radius: 24
                color: Colours.palette.m3surfaceContainer
                border.width: 3
                border.color: Colours.palette.m3primary

                TText {
                    x: 22
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 44
                    elide: Text.ElideLeft
                    text: root.secret && !keyboard.revealed ? "•".repeat(root.text.length) : root.text
                    font.pixelSize: 21
                }
            }

            Keyboard {
                id: keyboard

                secret: root.secret
                canReveal: root.secret
                onEdited: t => root.text = t
                onDone: root.save()
            }
        }
    }
}
