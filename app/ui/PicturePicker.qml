import QtQuick
import qs.services
import qs.components

// A profile's picture in one look: its colour, an icon (or the first letter), then Continue,
// which has the focus to begin with.
Item {
    id: root

    property var profile: null
    // Rows of things: the colours, two rows of icons, then on.
    readonly property var lines: [Profiles.colours, Profiles.icons.slice(0, 6), Profiles.icons.slice(6), ["next"]]
    property int row: 3
    property int col: 0
    readonly property real across: 704

    signal next

    function pick(): void {
        if (root.row === 0)
            Profiles.update(root.profile.id, { colour: root.col });
        else if (root.row < 3)
            Profiles.update(root.profile.id, { icon: root.lines[root.row][root.col] });
        else
            root.next();
    }

    function nav(a: string): bool {
        switch (a) {
        case "up":
        case "down":
            {
                const to = Math.max(0, Math.min(3, root.row + (a === "down" ? 1 : -1)));
                // Straight above or below, though the rows hold different numbers.
                const at = root.row === 3 ? 0 : root.col / (root.lines[root.row].length - 1);
                if (to !== root.row)
                    root.col = Math.round(at * (root.lines[to].length - 1));
                root.row = to;
                return true;
            }
        case "left":
        case "right":
            root.col = Math.max(0, Math.min(root.lines[root.row].length - 1, root.col + (a === "right" ? 1 : -1)));
            return true;
        case "accept":
            root.pick();
            return true;
        }
        return false;
    }

    component Choice: Rectangle {
        id: choice

        property int line
        property int at
        property bool picked

        FocusRing {
            anchors.fill: parent
            gap: 4
            radius: choice.radius + 8
            shown: root.row === choice.line && root.col === choice.at
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.row = choice.line;
                root.col = choice.at;
                root.pick();
            }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 34

        Row {
            spacing: (root.across - 8 * 64) / 7

            Repeater {
                model: Profiles.colours

                Choice {
                    id: colour

                    required property string modelData
                    required property int index

                    line: 0
                    at: index
                    picked: (root.profile?.colour ?? 0) === index
                    width: 64
                    height: 64
                    radius: 32
                    color: modelData

                    Symbol {
                        anchors.centerIn: parent
                        visible: colour.picked
                        text: "check"
                        size: 34
                        color: "#1b1b1f"
                    }
                }
            }
        }

        Repeater {
            model: 2

            Row {
                id: iconRow

                required property int index

                spacing: (root.across - 6 * 100) / 5

                Repeater {
                    model: root.lines[iconRow.index + 1]

                    Choice {
                        id: icon

                        required property string modelData
                        required property int index

                        line: iconRow.index + 1
                        at: index
                        picked: (root.profile?.icon ?? "") === modelData
                        width: 100
                        height: 100
                        radius: 34
                        color: picked ? Colours.palette.m3primary : Colours.palette.m3surfaceContainerHigh

                        Symbol {
                            anchors.centerIn: parent
                            text: icon.modelData
                            fill: 1
                            size: 48
                            color: icon.picked ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        }

                        // No icon: the first letter.
                        TText {
                            anchors.centerIn: parent
                            visible: icon.modelData === ""
                            text: (root.profile?.name ?? "").charAt(0).toUpperCase()
                            font.pixelSize: 42
                            font.weight: 700
                            color: icon.picked ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        }
                    }
                }
            }
        }

        PillButton {
            text: qsTr("Continue")
            button: ""
            primary: true
            focused: root.row === 3
            fontSize: 26
            onClicked: root.next()
        }
    }
}
