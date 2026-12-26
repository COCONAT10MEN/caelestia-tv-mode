import QtQuick
import qs.services

// A page of Settings → System (Caelestia TV OS): rows in the same panel as Home Link's pages,
// a line on top that says how things are, and a question or a password over it when needed.
LinkPanel {
    id: root

    property string name: ""
    readonly property string where: "system:" + name
    property string status: ""
    property bool wrong: false
    property alias rows: list.rows
    property alias index: list.index
    property alias list: list
    property alias sheet: sheet
    property alias entry: entry
    // Something in the list's place (Wi-Fi, a time zone): nav() goes to it.
    property Item instead: null
    // A row's second press ("Press again ...").
    property string confirm: ""
    readonly property bool typing: entry.open || (instead?.typing ?? false)
    // Room left under the rows for something of the page's own.
    property real below: 0

    signal picked(var row)
    signal stepped(var row, int step)

    onConfirmChanged: if (root.confirm !== "") Sounds.play("warn")
    onIndexChanged: root.confirm = ""

    hints: entry.open ? entry.hints : root.instead?.hints ?? [{ button: "accept", label: ["choice", "toggle"].includes(list.current?.kind ?? "") ? qsTr("Change") : qsTr("Select") }, { button: "back", label: qsTr("Close") }]

    // True on the second press on that row (not a button held down).
    function sure(id: string): bool {
        if (Input.held)
            return false;
        if (root.confirm === id) {
            root.confirm = "";
            return true;
        }
        root.confirm = id;
        return false;
    }

    function say(text: string, bad: bool): void {
        root.wrong = bad;
        root.status = text;
        if (bad)
            Sounds.play("error");
    }

    /// Runs a command and says what went wrong; `then` only when it worked.
    function call(args: var, then: var, input: var): void {
        Os.run(args, r => {
            if (!root) // The page has closed meanwhile.
                return;
            if (r.ok)
                then?.(r);
            else
                root.say(r.error || qsTr("That didn't work. Try again."), true);
        }, null, input);
    }

    function typeText(t: string): void {
        if (entry.open)
            entry.type(t);
        else
            root.instead?.typeText?.(t);
    }

    function nav(a: string): bool {
        if (sheet.open)
            return sheet.nav(a);
        if (entry.open) {
            entry.nav(a);
            return true;
        }
        if (root.instead) {
            if (root.instead.nav(a))
                return true;
            return a !== "back";
        }
        return list.nav(a) || a !== "back";
    }

    TText {
        x: 68
        y: 104
        width: root.panelWidth - 136
        text: root.status
        font.pixelSize: 20
        color: root.wrong ? Colours.palette.m3error : Qt.alpha(Colours.palette.m3onSurface, 0.7)
    }

    OsList {
        id: list

        visible: root.instead === null
        active: visible && !sheet.open && !entry.open
        x: 60
        y: 144
        width: root.panelWidth - 120
        height: root.panelHeight - y - 24 - root.below
        base: root.base
        onPicked: r => root.picked(r)
        onStepped: (r, step) => root.stepped(r, step)
    }

    NameSheet {
        id: entry

        parent: root
    }

    AskSheet {
        id: sheet

        parent: root
    }
}
