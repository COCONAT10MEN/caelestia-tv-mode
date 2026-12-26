import QtQuick
import qs.services
import qs.components

// A question over a page: an icon, a few words and its answers side by side.
//   ask({ icon, title, text, notes, buttons: [{ id, label, danger }], index }), then
//   answered(id), with "" for Back. The page hands it nav() while it's open.
Item {
    id: root

    property bool open: false
    property var q: ({})
    property int index: 0
    // Counts down on the button that will be picked by itself ("Change back (12)").
    property int seconds: 0
    property string timedId: ""
    readonly property var buttons: q.buttons ?? []
    readonly property var hints: [{ button: "accept", label: qsTr("Select") }]

    signal answered(string id)

    // (A press meant for what was there before doesn't answer it.)
    property real since: 0

    anchors.fill: parent
    z: 20

    function ask(question: var): void {
        root.q = question;
        root.index = question.index ?? 0;
        root.since = Date.now();
        root.open = true;
    }

    function answer(id: string): void {
        if (!root.open)
            return;
        root.open = false;
        root.answered(id);
    }

    function nav(a: string): bool {
        switch (a) {
        case "left":
        case "up":
            root.index = Math.max(0, root.index - 1);
            break;
        case "right":
        case "down":
            root.index = Math.min(root.buttons.length - 1, root.index + 1);
            break;
        case "accept":
            if (Date.now() - root.since > 350 && !Input.held)
                root.answer(root.buttons[root.index]?.id ?? "");
            break;
        case "back":
            root.answer("");
            break;
        }
        return true;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.6)
        opacity: card.opacity
        visible: opacity > 0

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
        }
    }

    Rectangle {
        id: card

        anchors.centerIn: parent
        width: Math.max(860, answers.implicitWidth + 112)
        height: body.implicitHeight + 112
        radius: 40
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.14))
        opacity: root.open ? 1 : 0
        visible: opacity > 0
        scale: 0.94 + 0.06 * opacity

        Behavior on opacity {
            NumberAnimation {
                duration: 220
                easing.type: Easing.OutCubic
            }
        }

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: body

            x: 56
            y: 56
            width: parent.width - 112
            spacing: 18

            Symbol {
                visible: text !== ""
                text: root.q.icon ?? ""
                size: 52
                fill: 1
                color: root.q.danger ? Colours.palette.m3error : Colours.palette.m3primary
            }

            TText {
                width: parent.width
                text: root.q.title ?? ""
                font.pixelSize: 40
                font.weight: 700
                wrapMode: Text.WordWrap
            }

            TText {
                width: parent.width
                visible: text !== ""
                text: root.q.text ?? ""
                font.pixelSize: 21
                lineHeight: 1.25
                color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
                wrapMode: Text.WordWrap
            }

            Rectangle {
                width: parent.width
                height: notes.implicitHeight + 40
                visible: notes.text !== ""
                radius: 24
                color: Qt.alpha(Colours.palette.m3surfaceContainerHighest, 0.5)

                TText {
                    id: notes

                    x: 24
                    y: 20
                    width: parent.width - 48
                    text: root.q.notes ?? ""
                    font.pixelSize: 19
                    lineHeight: 1.25
                    maximumLineCount: 9
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.85)
                    wrapMode: Text.WordWrap
                }
            }

            Item {
                width: 1
                height: 8
            }

            Row {
                id: answers

                spacing: 16

                Repeater {
                    model: root.buttons

                    PillButton {
                        required property var modelData
                        required property int index

                        text: root.timedId === modelData.id && root.seconds > 0 ? qsTr("%1 (%2)").arg(modelData.label).arg(root.seconds) : modelData.label
                        button: ""
                        primary: index === root.index
                        focused: index === root.index
                        onClicked: root.answer(modelData.id)
                    }
                }
            }
        }
    }
}
