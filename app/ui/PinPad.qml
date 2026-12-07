import QtQuick
import qs.services
import qs.components

// A 4-digit PIN, typed with the D-pad (or number keys) on TV mode's own number pad.
// It sends the PIN as soon as the fourth digit is in; B deletes, or cancels when empty.
Rectangle {
    id: root

    property string title: ""
    property string subtitle: ""
    property string error: ""
    property bool busy: false
    property string pin: ""
    property int key: 4

    signal entered(string pin)
    signal cancelled

    // 1-9, then delete, 0, cancel.
    readonly property var keys: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "del", "0", "cancel"]

    function reset(err: string): void {
        root.pin = "";
        root.error = err ?? "";
        root.busy = false;
    }

    function press(k: string): void {
        if (root.busy)
            return;
        if (k === "cancel") {
            root.cancelled();
        } else if (k === "del") {
            if (root.pin === "")
                root.cancelled();
            else
                root.pin = root.pin.slice(0, -1);
        } else if (root.pin.length < 4) {
            root.error = "";
            root.pin += k;
            if (root.pin.length === 4) {
                root.busy = true;
                Qt.callLater(() => root.entered(root.pin));
            }
        }
    }

    function nav(a: string): bool {
        if (a.startsWith("digit")) {
            root.press(a.slice(5));
            return true;
        }
        switch (a) {
        case "left":
            if (root.key % 3 > 0)
                root.key--;
            return true;
        case "right":
            if (root.key % 3 < 2)
                root.key++;
            return true;
        case "up":
            if (root.key >= 3)
                root.key -= 3;
            return true;
        case "down":
            if (root.key < 9)
                root.key += 3;
            return true;
        case "accept":
            root.press(root.keys[root.key]);
            return true;
        case "back":
            root.press("del");
            return true;
        }
        return true;
    }

    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, 0.82)

    MouseArea {
        anchors.fill: parent
    }

    Rectangle {
        anchors.centerIn: parent
        width: 520
        height: col.implicitHeight + 88
        radius: 40
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1))

        Column {
            id: col

            anchors.centerIn: parent
            spacing: 22

            TText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.title
                font.pixelSize: 34
                font.weight: 700
            }

            TText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.error || root.subtitle
                font.pixelSize: 19
                color: root.error ? Colours.palette.m3error : Qt.alpha(Colours.palette.m3onSurface, 0.7)
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 22

                Repeater {
                    model: 4

                    Rectangle {
                        required property int index

                        width: 22
                        height: 22
                        radius: 11
                        color: index < root.pin.length ? Colours.palette.m3primary : "transparent"
                        border.width: 2
                        border.color: Qt.alpha(Colours.palette.m3onSurface, 0.5)
                    }
                }
            }

            Grid {
                anchors.horizontalCenter: parent.horizontalCenter
                columns: 3
                spacing: 16

                Repeater {
                    model: root.keys

                    Rectangle {
                        required property string modelData
                        required property int index

                        readonly property bool on: root.key === index

                        width: 96
                        height: 76
                        radius: 38
                        color: on ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.08)
                        scale: on ? 1.06 : 1

                        Behavior on scale {
                            Anim {
                                type: Anim.FastSpatial
                            }
                        }

                        TText {
                            visible: parent.modelData.length === 1
                            anchors.centerIn: parent
                            text: parent.modelData
                            font.pixelSize: 30
                            font.weight: 600
                            color: parent.on ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        }

                        Symbol {
                            visible: parent.modelData.length > 1
                            anchors.centerIn: parent
                            text: parent.modelData === "del" ? "backspace" : "close"
                            size: 30
                            color: parent.on ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                root.key = parent.index;
                                root.press(parent.modelData);
                            }
                        }
                    }
                }
            }
        }
    }
}
