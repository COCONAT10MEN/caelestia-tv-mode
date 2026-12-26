import QtQuick
import Quickshell
import qs.services
import qs.components

// On-screen keyboard for the controller. D-pad moves, A types; X deletes, Y adds a
// space, Start (or "Done") finishes. A physical keyboard types straight into the
// field as well (TvRoot forwards keys while a page is `typing`); while the keyboard or
// mouse is in use the keys aren't shown at all, only how to finish.
Item {
    id: root

    property string text
    property bool symbols: false
    property bool shift: false
    // A key or a password: what's typed is never sent to a phone (Link).
    property bool secret: false
    // A password that can be looked at: a key for it instead of Paste (`revealed`).
    property bool canReveal: false
    property bool revealed: false
    // Caelestia TV OS: a remote may only have arrows and Enter, so there the keys always
    // show, and Enter presses the one picked until something is typed on a real keyboard.
    property bool picking: false

    // On screen: a phone can type into it.
    onVisibleChanged: root.offer()
    Component.onCompleted: root.offer()
    Component.onDestruction: if (Link.keyboard === root) Link.keyboard = null

    function offer(): void {
        if (root.visible) {
            root.picking = root.text === "";
            root.revealed = false;
            Link.keyboard = root;
        } else if (Link.keyboard === root)
            Link.keyboard = null;
    }

    property int row: 1
    property int col: 0

    signal edited(string text)
    signal done

    readonly property var letters: [
        "1234567890".split(""),
        "qwertyuiop".split(""),
        "asdfghjkl'".split(""),
        "zxcvbnm,.-".split("")
    ]
    readonly property var symbolRows: [
        "1234567890".split(""),
        "!@#$%&*()?".split(""),
        "/\\:;_+=\"~|".split(""),
        "[]{}<>^`,.".split("")
    ]
    // The bottom row: [id, label, width in keys]
    readonly property var bottomKeys: [
        ["shift", "", 1.5],
        ["symbols", "", 1.5],
        ["space", qsTr("Space"), 3],
        ["back", "", 1.2],
        root.canReveal ? ["reveal", "", 1.4] : ["paste", qsTr("Paste"), 1.4],
        ["done", qsTr("Done"), 1.4]
    ]
    readonly property var rows: symbols ? symbolRows : letters
    property real key: 52
    readonly property real gap: 8

    // The keys only show with a controller (or on Caelestia TV OS: see `picking`).
    readonly property bool keysShown: Input.usingPad || Os.enabled

    implicitWidth: 10 * key + 9 * gap
    implicitHeight: keysShown ? 5 * key + 4 * gap : keyHint.implicitHeight + 16

    function type(t: string): void {
        root.picking = false;
        if (t === "\b")
            root.text = root.text.slice(0, -1);
        else
            root.text += t;
        root.edited(root.text);
    }

    function press(id: string): void {
        switch (id) {
        case "shift":
            root.shift = !root.shift;
            break;
        case "symbols":
            root.symbols = !root.symbols;
            break;
        case "space":
            root.type(" ");
            break;
        case "back":
            root.type("\b");
            break;
        case "paste":
            if (Quickshell.clipboardText)
                root.type(Quickshell.clipboardText.trim());
            break;
        case "reveal":
            root.revealed = !root.revealed;
            break;
        case "done":
            root.done();
            break;
        default:
            root.type(root.shift && !root.symbols ? id.toUpperCase() : id);
            if (root.shift && root.text.length > 1)
                root.shift = false;
        }
    }

    // Column in the bottom row nearest to a column of the letter rows.
    function bottomIndexFor(c: int): int {
        let x = 0;
        for (let i = 0; i < root.bottomKeys.length; i++) {
            x += root.bottomKeys[i][2];
            if (c < x * 10 / 10)
                return i;
        }
        return root.bottomKeys.length - 1;
    }

    function bottomStart(i: int): int {
        let x = 0;
        for (let k = 0; k < i; k++)
            x += root.bottomKeys[k][2];
        return Math.min(9, Math.floor(x));
    }

    function nav(a: string): bool {
        const handled = root.navKeys(a);
        root.picking = true;
        return handled;
    }

    function navKeys(a: string): bool {
        const last = root.rows.length;
        switch (a) {
        case "up":
            if (root.row === 0)
                return false;
            if (root.row === last)
                root.col = root.bottomStart(root.col);
            root.row--;
            return true;
        case "down":
            if (root.row === last)
                return false;
            root.row++;
            if (root.row === last)
                root.col = root.bottomIndexFor(root.col);
            return true;
        case "left":
            root.col = root.col > 0 ? root.col - 1 : (root.row === last ? root.bottomKeys.length - 1 : 9);
            return true;
        case "right":
            root.col = root.row === last ? (root.col + 1) % root.bottomKeys.length : (root.col + 1) % 10;
            return true;
        case "accept":
            root.press(root.row === last ? root.bottomKeys[root.col][0] : root.rows[root.row][root.col]);
            return true;
        case "x":
            root.type("\b");
            return true;
        case "details":
            root.type(" ");
            return true;
        case "options":
            root.done();
            return true;
        case "prevTab":
            root.shift = !root.shift;
            return true;
        case "nextTab":
            root.symbols = !root.symbols;
            return true;
        }
        return false;
    }

    component Key: Rectangle {
        id: k

        property string label
        property string icon
        property bool on
        property bool lit
        property real units: 1

        signal hit

        width: root.key * units + root.gap * (units - 1)
        height: root.key
        radius: 16
        color: on ? Colours.palette.m3primary : lit ? Colours.palette.m3secondaryContainer : Qt.alpha(Qt.tint(Colours.palette.m3surfaceContainerHigh, Qt.alpha(Colours.palette.m3onSurface, 0.1)), 0.92)
        scale: on ? 1.08 : 1
        z: on ? 1 : 0

        Behavior on scale {
            Anim {
                type: Anim.FastSpatial
            }
        }
        Behavior on color {
            CAnim {}
        }

        TText {
            anchors.centerIn: parent
            visible: k.icon === ""
            text: k.label
            font.pixelSize: Math.round((k.label.length > 1 ? 18 : 24) * root.key / 52)
            font.weight: 500
            color: k.on ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
        }

        Symbol {
            anchors.centerIn: parent
            visible: k.icon !== ""
            text: k.icon
            size: Math.round(26 * root.key / 52)
            color: k.on ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: k.hit()
        }
    }

    // Keyboard / mouse: just how to finish, on a soft pill so it reads over any picture.
    Rectangle {
        anchors.horizontalCenter: keyHint.horizontalCenter
        anchors.verticalCenter: keyHint.verticalCenter
        visible: keyHint.visible
        width: keyHint.width + 32
        height: keyHint.height + 16
        radius: height / 2
        color: Qt.alpha(Colours.palette.m3surfaceContainer, 0.82)
    }

    Row {
        id: keyHint

        visible: !root.keysShown
        x: (root.width - width) / 2
        y: 8
        spacing: 26

        Repeater {
            model: [
                { k: "Enter", t: qsTr("Done") },
                { k: "Esc", t: qsTr("Cancel") },
                { k: "Ctrl+V", t: qsTr("Paste") }
            ]

            Row {
                id: kh

                required property var modelData

                spacing: 10

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: khText.implicitWidth + 18
                    height: 28
                    radius: 7
                    color: "transparent"
                    border.width: 2
                    border.color: Qt.alpha(Colours.palette.m3onSurface, 0.85)

                    TText {
                        id: khText

                        anchors.centerIn: parent
                        text: kh.modelData.k
                        font.pixelSize: 13
                        font.weight: 700
                    }
                }

                TText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: kh.modelData.t
                    font.pixelSize: 18
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
                }
            }
        }
    }

    Column {
        visible: root.keysShown
        spacing: root.gap

        Repeater {
            model: root.rows

            Row {
                id: keyRow

                required property var modelData
                required property int index

                spacing: root.gap

                Repeater {
                    model: keyRow.modelData

                    Key {
                        required property string modelData
                        required property int index

                        label: root.shift && !root.symbols ? modelData.toUpperCase() : modelData
                        on: root.row === keyRow.index && root.col === index && (root.picking || Input.usingPad)
                        onHit: {
                            root.row = keyRow.index;
                            root.col = index;
                            root.press(modelData);
                        }
                    }
                }
            }
        }

        Row {
            spacing: root.gap

            Repeater {
                model: root.bottomKeys

                Key {
                    required property var modelData
                    required property int index

                    units: modelData[2]
                    label: modelData[0] === "symbols" ? (root.symbols ? "abc" : "?123") : modelData[1]
                    icon: modelData[0] === "shift" ? (root.shift ? "shift_lock" : "shift") : modelData[0] === "back" ? "backspace" : modelData[0] === "reveal" ? (root.revealed ? "visibility_off" : "visibility") : ""
                    lit: (modelData[0] === "shift" && root.shift) || modelData[0] === "done"
                    on: root.row === root.rows.length && root.col === index && (root.picking || Input.usingPad)
                    onHit: {
                        root.row = root.rows.length;
                        root.col = index;
                        root.press(modelData[0]);
                    }
                }
            }
        }
    }
}
