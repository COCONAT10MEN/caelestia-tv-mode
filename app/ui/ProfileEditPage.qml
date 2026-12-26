import QtQuick
import qs.services
import qs.components

// Edit a profile: name, picture and colour, and which Steam account its games start on.
// A new profile is made when "Add profile" is pressed; B before "Save" drops it again.
TvPage {
    id: root

    property string profileId: "me"
    property bool isNew: false
    property int index: 0
    property bool editing: false
    property bool confirmDelete: false
    property bool saved: false

    readonly property var p: Profiles.all.find(x => x.id === root.profileId) ?? null
    readonly property bool isMe: profileId === "me"
    // Yours comes from the KDE account, where there is one (not on Caelestia TV OS).
    readonly property bool kde: isMe && !Os.enabled
    readonly property bool typing: editing

    // The one account this profile always uses, if it is set to exactly one.
    readonly property var steamOne: {
        const list = Profiles.steamAccess(root.p);
        return Array.isArray(list) && list.length === 1 ? Profiles.steamAccount(list[0]) : null;
    }

    signal editSteam(string id)
    signal browseImage(var done)
    // A picture of its own (yours is the KDE account's until you choose one).
    readonly property string own: (root.isMe ? Profiles.meData.picture : (root.p?.picture ?? "")) || ""

    readonly property var rows: {
        const r = [{ id: "name", kind: "text", label: qsTr("Name"), value: p?.name ?? "" }];
        if (root.kde)
            r.push({ id: "picture", kind: "action", label: qsTr("Picture"), sub: root.own ? qsTr("Your own") : qsTr("From your KDE account"), icon: "image" });
        else if (root.own)
            r.push({ id: "picture", kind: "action", label: qsTr("Picture"), sub: qsTr("Your own"), icon: "image" });
        else {
            r.push({ id: "icon", kind: "choice", label: qsTr("Picture"), value: (p?.icon ?? "") === "" ? qsTr("First letter") : "" });
            r.push({ id: "colour", kind: "choice", label: qsTr("Colour"), value: "" });
            r.push({ id: "picture", kind: "action", label: qsTr("Use a picture of your own"), icon: "image" });
        }
        if (root.own)
            r.push({ id: "unpicture", kind: "action", label: root.kde ? qsTr("Use the KDE account's picture") : qsTr("Take the picture out"), icon: "hide_image" });
        if (Profiles.steamAccounts.length > 0)
            r.push({ id: "steam", kind: "choice", label: qsTr("Steam accounts"), sub: qsTr("Which accounts this profile can play on"), value: Profiles.steamSummary(root.p) });
        if (!root.isNew)
            r.push({ id: "pin", kind: "choice", label: qsTr("PIN"), sub: qsTr("Ask for a 4-digit PIN before opening this profile"), value: p?.locked ? qsTr("On") : qsTr("Off") });
        if (root.isNew)
            r.push({ id: "save", kind: "action", label: qsTr("Save profile"), icon: "check" });
        else if (!root.isMe)
            r.push({ id: "delete", kind: "action", label: root.confirmDelete ? qsTr("Press again to delete this profile and its history") : qsTr("Delete profile"), icon: "delete", danger: true });
        return r;
    }
    readonly property var current: rows[index] ?? null

    scrim: "page"
    backLabel: root.isNew ? qsTr("Cancel") : qsTr("Back")
    hints: root.pinStep !== "" ? [{ button: "accept", label: qsTr("Press") }, { button: "back", label: qsTr("Delete") }] : root.editing ? [
        { button: "accept", label: qsTr("Type") },
        { button: "x", label: qsTr("Delete") },
        { button: "options", label: qsTr("Done") },
        { button: "back", label: qsTr("Cancel") }
    ] : root.current?.kind === "choice" ? [
        { button: "accept", label: qsTr("Change") },
        { button: "back", label: root.isNew ? qsTr("Cancel") : qsTr("Back") }
    ] : [
        { button: "accept", label: qsTr("Select") },
        { button: "back", label: root.isNew ? qsTr("Cancel") : qsTr("Back") }
    ]

    // A new profile that wasn't saved is dropped.
    Component.onDestruction: {
        if (root.isNew && !root.saved)
            Profiles.remove(root.profileId);
    }

    function selectable(r: var): bool {
        return r && r.kind !== "info";
    }

    function cycle(id: string, step: int): void {
        if (id === "icon") {
            const list = Profiles.icons;
            const i = Math.max(0, list.indexOf(root.p?.icon ?? ""));
            Profiles.update(root.profileId, { icon: list[(i + step + list.length) % list.length] });
        } else if (id === "colour") {
            const n = Profiles.colours.length;
            Profiles.update(root.profileId, { colour: ((root.p?.colour ?? 0) + step + n) % n });
        }
    }

    function typeText(t: string): void {
        keyboard.type(t);
    }

    function finishEdit(save: bool): void {
        if (save) {
            const t = keyboard.text.trim();
            // Your own profile with an empty name goes back to the KDE name.
            if (t || root.kde)
                Profiles.update(root.profileId, { name: t });
        }
        root.editing = false;
    }

    function run(r: var): void {
        if (!r)
            return;
        const was = root.confirmDelete;
        root.confirmDelete = false;
        switch (r.id) {
        case "pin":
            // On: the current PIN turns it off. Off: a new one, twice.
            root.pinStep = root.p?.locked ? "old" : "new";
            root.firstPin = "";
            pad.reset("");
            return;
        case "picture":
            root.browseImage(path => Profiles.update(root.profileId, { picture: path }));
            return;
        case "unpicture":
            Profiles.update(root.profileId, { picture: "" });
            return;
        case "name":
            keyboard.text = root.isMe ? (TvConfig.data.profileName || "") : (root.p?.name ?? "");
            keyboard.row = 1;
            keyboard.col = 0;
            root.editing = true;
            return;
        case "icon":
        case "colour":
            root.cycle(r.id, 1);
            return;
        case "steam":
            root.editSteam(root.profileId);
            return;
        case "save":
            root.saved = true;
            root.closed();
            return;
        case "delete":
            if (was) {
                Profiles.remove(root.profileId);
                root.closed();
            } else {
                root.confirmDelete = true;
            }
            return;
        }
    }

    function nav(a: string): bool {
        if (root.pinStep !== "")
            return pad.nav(a);
        if (root.editing) {
            if (a === "back") {
                root.finishEdit(false);
                return true;
            }
            if (a === "options") {
                root.finishEdit(true);
                return true;
            }
            keyboard.nav(a);
            return true;
        }
        switch (a) {
        case "up":
        case "down":
            {
                const dir = a === "down" ? 1 : -1;
                for (let k = root.index + dir; k >= 0 && k < root.rows.length; k += dir)
                    if (root.selectable(root.rows[k])) {
                        root.index = k;
                        break;
                    }
                root.confirmDelete = false;
                return true;
            }
        case "left":
        case "right":
            if (root.current?.kind === "choice")
                root.cycle(root.current.id, a === "right" ? 1 : -1);
            return true;
        case "accept":
            root.run(root.current);
            return true;
        }
        return false;
    }

    TText {
        x: 96
        y: 150
        text: root.isNew ? qsTr("New profile") : root.isMe ? qsTr("Your profile") : qsTr("Edit profile")
        font.pixelSize: 56
        font.weight: 700
    }

    TText {
        x: 96
        y: 222
        width: 1000
        wrapMode: Text.Wrap
        text: root.kde ? qsTr("Your KDE account. Its own Continue watching and history.") : qsTr("Its own Continue watching and history.")
        font.pixelSize: 19
        color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
    }

    Column {
        x: 96 - 12 + 12
        y: 290
        width: 1040
        spacing: 6

        Repeater {
            model: root.rows

            Item {
                id: row

                required property var modelData
                required property int index
                readonly property bool on: root.index === index && !root.editing

                width: 1040
                height: 84

                Rectangle {
                    anchors.fill: parent
                    radius: 24
                    color: row.on ? Colours.palette.m3surfaceContainerHigh : Qt.alpha(Colours.palette.m3surfaceContainer, 0.7)

                    Behavior on color {
                        CAnim {}
                    }
                }

                FocusRing {
                    anchors.fill: parent
                    radius: 28
                    shown: row.on
                }

                Column {
                    x: 26
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 420
                    spacing: 3

                    TText {
                        width: parent.width
                        text: row.modelData.label
                        font.pixelSize: 21
                        font.weight: 500
                        color: row.modelData.danger ? Colours.palette.m3error : Colours.palette.m3onSurface
                    }

                    TText {
                        width: parent.width
                        visible: text !== ""
                        text: row.modelData.sub ?? ""
                        font.pixelSize: 16
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.62)
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 22
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    visible: row.modelData.kind !== "action"

                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.modelData.kind === "choice"
                        text: "chevron_left"
                        size: 26
                        opacity: row.on ? 0.9 : 0.35
                    }

                    // The picture and colour rows show what they are.
                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.modelData.id === "icon" && (root.p?.icon ?? "") !== ""
                        text: root.p?.icon ?? ""
                        fill: 1
                        size: 30
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.modelData.id === "colour"
                        width: 30
                        height: 30
                        radius: 15
                        color: Profiles.colourOf(root.p)
                    }

                    ProfileAvatar {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.modelData.id === "steam" && root.steamOne !== null
                        size: 32
                        picture: root.steamOne?.avatar ? "file://" + root.steamOne.avatar : ""
                        name: root.steamOne?.persona ?? ""
                        colour: Colours.palette.m3secondaryContainer
                    }

                    TText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: text !== ""
                        width: Math.min(implicitWidth, 340)
                        text: row.modelData.value ?? ""
                        font.pixelSize: 19
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
                    }

                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.modelData.kind !== "info"
                        text: row.modelData.kind === "choice" ? "chevron_right" : "edit"
                        size: 26
                        opacity: row.on ? 0.9 : 0.35
                    }
                }

                Symbol {
                    visible: row.modelData.kind === "action"
                    anchors.right: parent.right
                    anchors.rightMargin: 26
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.icon ?? ""
                    size: 28
                    color: row.modelData.danger ? Colours.palette.m3error : Colours.palette.m3onSurface
                    opacity: row.on ? 1 : 0.5
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !root.editing && root.selectable(row.modelData)
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: if (TvConfig.data.hoverFocus) root.index = row.index
                    onClicked: root.run(row.modelData)
                }
            }
        }
    }

    // How the profile looks.
    Column {
        x: 1300
        y: 300
        spacing: 24
        visible: !root.editing

        ProfileAvatar {
            anchors.horizontalCenter: parent.horizontalCenter
            profile: root.p
            size: 220
        }

        TText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.p?.name ?? ""
            font.pixelSize: 30
            font.weight: 600
        }
    }

    // While typing: the page dims a little, the entry sits bottom centre.
    Rectangle {
        anchors.fill: parent
        z: 9
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.55)
        opacity: root.editing ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }
    }

    // Typing the name: bottom right, clear of the rows.
    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 96
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 96
        z: 10
        width: keyboard.implicitWidth + 64
        height: editCol.implicitHeight + 64
        radius: 32
        color: Colours.palette.m3surfaceContainerHigh
        opacity: root.editing ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }

        Column {
            id: editCol

            x: 32
            y: 32
            spacing: 22

            TText {
                text: qsTr("Name")
                font.pixelSize: 24
                font.weight: 600
            }

            Rectangle {
                width: keyboard.implicitWidth
                height: 60
                radius: 30
                color: Colours.palette.m3surfaceContainer
                border.width: 3
                border.color: Colours.palette.m3primary

                TText {
                    x: 24
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 48
                    elide: Text.ElideLeft
                    text: keyboard.text !== "" ? keyboard.text : (root.kde ? qsTr("Empty: your KDE name") : qsTr("Type a name"))
                    font.pixelSize: 22
                    color: keyboard.text !== "" ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.5)
                }
            }

            Keyboard {
                id: keyboard

                onDone: root.finishEdit(true)
            }
        }
    }

    property string pinStep: ""
    property string firstPin: ""

    PinPad {
        id: pad

        visible: root.pinStep !== ""
        z: 10
        title: root.pinStep === "old" ? qsTr("Turn off the PIN") : root.pinStep === "again" ? qsTr("Once more") : qsTr("Choose a PIN")
        subtitle: root.pinStep === "old" ? qsTr("Enter the current PIN") : root.pinStep === "again" ? qsTr("Enter the same 4 digits") : qsTr("4 digits, asked before this profile opens")
        onCancelled: root.pinStep = ""
        onEntered: pin => {
            const id = root.p?.id ?? "";
            if (root.pinStep === "old") {
                Profiles.pin("check", id, pin, ok => {
                    if (ok)
                        Profiles.clearPin(id, () => root.pinStep = "");
                    else
                        pad.reset(qsTr("That's not it. Try again"));
                });
            } else if (root.pinStep === "new") {
                root.firstPin = pin;
                root.pinStep = "again";
                pad.reset("");
            } else if (pin !== root.firstPin) {
                root.pinStep = "new";
                pad.reset(qsTr("Those didn't match. Start again"));
            } else {
                Profiles.setPin(id, pin, ok => {
                    if (ok)
                        root.pinStep = "";
                    else
                        pad.reset(qsTr("Couldn't save it. Try again"));
                });
            }
        }
    }
}
