import QtQuick
import qs.services
import qs.components

// "Who's watching?": pick a profile, add one, or edit one (Y). Opens by itself each
// time TV mode starts, unless "Don't ask again" made the picked profile the default.
TvPage {
    id: root

    // Opened by itself when TV mode starts: a profile has to be picked. B and a Home tap
    // only remind you; holding Esc / Home still leaves TV mode.
    property bool atStart: false
    readonly property bool forced: atStart
    property int nudges: 0
    // The profile whose picture is flying to or from the bar (hidden here meanwhile).
    property string flying: ""
    // Opened from the picture on the navigation bar: it flies up into its place here,
    // and back down when the picker closes.
    property bool fromBar: false
    property bool picked: false

    morphs: false
    enterSlide: false
    exitSlide: false

    function picRect(i: int): var {
        const p = tilesRepeater.itemAt(i)?.picItem;
        if (!p)
            return null;
        const r = p.mapToItem(root, 0, 0, p.width, p.height);
        return { x: r.x, y: r.y, width: r.width, height: r.height };
    }

    readonly property int currentIndex: Profiles.all.findIndex(p => p.id === Profiles.current)

    Component.onCompleted: {
        if (root.atStart)
            entryAnim.start();
        if (!root.fromBar)
            return;
        root.flying = Profiles.current;
        Qt.callLater(() => {
            Morph.profileFlight(Morph.rectOf("navProfile", root), root.picRect(root.currentIndex), Profiles.active);
            if (!Morph.profileFlying)
                root.flying = "";
        });
    }

    onDismissing: {
        if (root.picked || !root.fromBar)
            return;
        const src = root.picRect(root.currentIndex);
        root.flying = Profiles.current;
        Morph.profileFlight(src, null, Profiles.active);
    }

    // Shown here again the moment the picture has landed in its place.
    Connections {
        target: Morph

        function onProfileFlyingChanged(): void {
            if (!Morph.profileFlying && !root.picked && !root.leaving)
                root.flying = "";
        }
    }
    // 0..all.length-1 a profile, all.length "Add profile", -1 the "Don't ask again" switch.
    property int index: Math.max(0, Profiles.all.findIndex(p => p.id === Profiles.current))
    readonly property var tiles: Profiles.all.concat([{ id: "add" }])
    readonly property var focusedProfile: index >= 0 && index < Profiles.all.length ? Profiles.all[index] : null
    // "Don't ask again": the profile picked next becomes the one TV mode starts as.
    property bool remember: Profiles.defaultProfile !== ""
    readonly property string defaultName: Profiles.all.find(p => p.id === Profiles.defaultProfile)?.name ?? ""

    signal editProfile(string id)
    signal addProfile

    scrim: "page"
    backLabel: root.atStart ? "" : qsTr("Back")
    hints: root.pinFor ? [{ button: "accept", label: qsTr("Press") }, { button: "back", label: qsTr("Delete") }] : (root.index === -1 ? [
        { button: "accept", label: qsTr("Change") }
    ] : root.focusedProfile ? [
        { button: "accept", label: qsTr("Choose") },
        { button: "details", label: qsTr("Edit") }
    ] : [
        { button: "accept", label: qsTr("Add profile") }
    ]).concat(root.forced ? [] : [{ button: "back", label: qsTr("Back") }])

    // A profile with a PIN: asked on the number pad first.
    property var pinFor: null

    function choose(i: int): void {
        const t = root.tiles[i];
        if (!t)
            return;
        if (t.id === "add") {
            root.addProfile();
            return;
        }
        if (t.locked && root.pinFor?.id !== t.id) {
            root.pinFor = t;
            pad.reset("");
            return;
        }
        root.pinFor = null;
        // The picture flies into the navigation bar's profile spot as the tabs arrive.
        const src = root.picRect(i) ?? Morph.source(root);
        root.flying = t.id;
        root.picked = true;
        Sounds.play("profile");
        Profiles.switchTo(t.id);
        if (root.remember)
            Profiles.setDefault(t.id);
        Morph.profileFlight(src, null, t);
        Morph.arrive();
        root.closed();
    }

    function nav(a: string): bool {
        if (root.pinFor)
            return pad.nav(a);
        switch (a) {
        case "left":
            if (root.index > 0)
                root.index--;
            return true;
        case "right":
            if (root.index >= 0 && root.index < root.tiles.length - 1)
                root.index++;
            return true;
        case "down":
            if (root.index >= 0)
                root.index = -1;
            return true;
        case "back":
            if (root.forced) {
                root.nudges++;
                shake.restart();
                return true;
            }
            // Leaving keeps the current profile (and makes it the default if asked to).
            if (root.remember && !Profiles.defaultProfile)
                Profiles.setDefault(Profiles.current);
            return false;
        case "up":
            if (root.index === -1)
                root.index = Math.max(0, Profiles.all.findIndex(p => p.id === Profiles.current));
            return true;
        case "accept":
            if (root.index === -1) {
                root.remember = !root.remember;
                // Off: ask again at every start.
                if (!root.remember)
                    Profiles.setDefault("");
            } else {
                root.choose(root.index);
            }
            return true;
        case "details":
            if (root.focusedProfile)
                root.editProfile(root.focusedProfile.id);
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.55)
    }

    TText {
        id: title

        anchors.horizontalCenter: parent.horizontalCenter
        y: 250
        text: qsTr("Who's watching?")
        font.pixelSize: 64
        font.weight: 700
        font.letterSpacing: -1.4
        opacity: root.entry
        transform: [
            Translate {
                id: shakeX
            },
            Translate {
                y: -36 * (1 - root.entry)
            }
        ]
    }

    // At start-up the boot logo shrinks away into the middle of the screen and the
    // profiles grow out of that same spot, one after another: one motion, not a cut.
    property real entry: atStart ? 0 : 1
    readonly property var entryCurve: [0.05, 0.7, 0.1, 1, 1, 1]

    NumberAnimation {
        id: entryAnim

        target: root
        property: "entry"
        to: 1
        duration: 700
        easing.type: Easing.BezierSpline
        easing.bezierCurve: root.entryCurve
    }

    // B at start: a little "no" shake, and how to leave instead.
    SequentialAnimation {
        id: shake

        NumberAnimation { target: shakeX; property: "x"; to: -14; duration: 60; easing.type: Easing.OutQuad }
        NumberAnimation { target: shakeX; property: "x"; to: 12; duration: 90; easing.type: Easing.InOutQuad }
        NumberAnimation { target: shakeX; property: "x"; to: -7; duration: 80; easing.type: Easing.InOutQuad }
        NumberAnimation { target: shakeX; property: "x"; to: 0; duration: 90; easing.type: Easing.OutQuad }
    }

    TText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 338
        opacity: root.nudges > 0 ? 1 : 0
        text: qsTr("Pick who's watching. To leave TV mode, %1.").arg(!Input.usingPad ? qsTr("hold Esc") : Input.padType === "ps" ? qsTr("hold the PS button") : qsTr("hold Home"))
        font.pixelSize: 21
        color: Colours.palette.m3primary

        Behavior on opacity {
            NumberAnimation {
                duration: 220
            }
        }
    }

    Row {
        id: tilesRow

        anchors.horizontalCenter: parent.horizontalCenter
        y: 410
        spacing: 56

        Repeater {
            id: tilesRepeater

            model: root.tiles

            Item {
                id: tile

                required property var modelData
                required property int index
                readonly property bool on: root.index === index
                readonly property bool isAdd: modelData.id === "add"
                readonly property var watching: Link.watching.filter(w => w.profile === modelData.id)
                readonly property string where: watching.length > 1 ? qsTr("Watching on %1 devices").arg(watching.length) : !watching.length ? "" : watching[0].device === "pc" ? qsTr("Watching here") : qsTr("Watching on %1").arg(watching[0].name)
                readonly property Item picItem: pic

                width: 200
                height: 300

                // 0 still in the logo's spot, 1 in its place.
                property real t: root.atStart ? 0 : 1
                opacity: Math.min(1, t * 1.6)
                transform: [
                    Translate {
                        x: (960 - (tilesRow.x + tile.x + tile.width / 2)) * (1 - tile.t)
                        y: (540 - (tilesRow.y + 90)) * (1 - tile.t)
                    },
                    Scale {
                        origin.x: tile.width / 2
                        origin.y: 90
                        xScale: 0.25 + 0.75 * tile.t
                        yScale: xScale
                    }
                ]

                SequentialAnimation {
                    running: root.atStart
                    PauseAnimation {
                        duration: 60 + tile.index * 70
                    }
                    NumberAnimation {
                        target: tile
                        property: "t"
                        to: 1
                        duration: 820
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: root.entryCurve
                    }
                }

                Item {
                    id: pic

                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 180
                    height: 180
                    scale: tile.on ? 1.08 : 1

                    Behavior on scale {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }

                    ProfileAvatar {
                        anchors.fill: parent
                        visible: !tile.isAdd && root.flying !== tile.modelData.id
                        profile: tile.isAdd ? null : tile.modelData
                        size: 180
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: tile.isAdd
                        radius: width / 2
                        color: Qt.alpha(Colours.palette.m3onSurface, tile.on ? 0.16 : 0.08)

                        Symbol {
                            anchors.centerIn: parent
                            text: "add"
                            size: 72
                            weight: 400
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.85)
                        }
                    }

                    FocusRing {
                        anchors.fill: parent
                        radius: width / 2
                        gap: 4
                        shown: tile.on
                    }
                }

                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: pic.height + 30
                    spacing: 6

                    TText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(implicitWidth, 240)
                        horizontalAlignment: Text.AlignHCenter
                        text: tile.isAdd ? qsTr("Add profile") : tile.modelData.name
                        font.pixelSize: 26
                        font.weight: tile.on ? 600 : 500
                        color: tile.on ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.75)
                    }

                    TText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: !tile.isAdd
                        width: tile.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        text: (tile.modelData.locked ? "🔒 " : "") + (tile.where ? tile.where : tile.modelData.session ? qsTr("Your account") : "")
                        font.pixelSize: 17
                        color: tile.where ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.55)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: if (TvConfig.data.hoverFocus) root.index = tile.index
                    onClicked: root.choose(tile.index)
                }
            }
        }
    }

    // Ask at start
    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 800
        width: askRow.implicitWidth + 60
        height: 64

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: root.index === -1 ? Colours.palette.m3surfaceContainerHigh : Qt.alpha(Colours.palette.m3surfaceContainer, 0.7)
        }

        FocusRing {
            anchors.fill: parent
            radius: height / 2
            shown: root.index === -1
        }

        Row {
            id: askRow

            anchors.centerIn: parent
            spacing: 18

            TText {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Don't ask again: always start as the profile I pick")
                font.pixelSize: 20
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 56
                height: 32
                radius: 16
                color: root.remember ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.16)

                Rectangle {
                    x: root.remember ? parent.width - width - 4 : 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24
                    height: 24
                    radius: 12
                    color: root.remember ? Colours.palette.m3onPrimary : Qt.alpha(Colours.palette.m3onSurface, 0.7)

                    Behavior on x {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.index = -1;
                root.nav("accept");
            }
        }
    }

    TText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 884
        visible: text !== ""
        width: 1100
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: root.remember && root.defaultName ? qsTr("TV mode starts as %1 without asking. Turn this off to be asked again (or change it here any time from the profile button).").arg(root.defaultName) : root.remember ? qsTr("The profile you pick now is the one TV mode will start as.") : ""
        font.pixelSize: 17
        color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
    }


    PinPad {
        id: pad

        visible: root.pinFor !== null
        z: 10
        title: root.pinFor?.name ?? ""
        subtitle: qsTr("Enter the PIN")
        onCancelled: root.pinFor = null
        onEntered: pin => Profiles.pin("check", root.pinFor.id, pin, ok => {
            if (ok)
                root.choose(root.tiles.findIndex(t => t.id === root.pinFor?.id));
            else
                pad.reset(qsTr("That's not it. Try again"));
        })
    }
}
