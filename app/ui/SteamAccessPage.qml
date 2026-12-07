pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.components

// Which Steam accounts a profile can play on: all of them (asks which on Play), whatever
// Steam is signed in to, or only the ones ticked (one: always that one; several: asks
// which of those).
TvPage {
    id: root

    property string profileId: "me"
    property int index: 0

    readonly property var p: Profiles.all.find(x => x.id === root.profileId) ?? null
    readonly property var access: Profiles.steamAccess(p)
    readonly property var names: Profiles.steamAccounts.map(a => a.account)
    readonly property var rows: [
        { id: "all", label: qsTr("All accounts"), sub: Profiles.steamAccounts.length > 1 ? qsTr("Asks which one when you press Play") : qsTr("Every account that signs in on this PC, now and later") },
        { id: "steam", label: qsTr("Whatever Steam is signed in to"), sub: qsTr("Never switches accounts") }
    ].concat(Profiles.steamAccounts.map(a => ({ id: "acc", account: a })))

    scrim: "page"
    backLabel: qsTr("Back")
    hints: [
        { button: "accept", label: root.rows[root.index]?.id === "acc" ? qsTr("Tick / untick") : qsTr("Choose") },
        { button: "back", label: qsTr("Done") }
    ]

    function ticked(account: string): bool {
        if (root.access === "all")
            return true;
        if (root.access === "steam")
            return false;
        return root.access.some(n => n.toLowerCase() === account.toLowerCase());
    }

    function set(value: var): void {
        Profiles.update(root.profileId, { steam: value });
    }

    function run(i: int): void {
        const r = root.rows[i];
        if (!r)
            return;
        if (r.id !== "acc") {
            root.set(r.id);
            return;
        }
        let list = root.names.filter(n => root.ticked(n));
        if (root.access === "steam")
            list = [];
        const name = r.account.account;
        if (list.some(n => n.toLowerCase() === name.toLowerCase()))
            list = list.filter(n => n.toLowerCase() !== name.toLowerCase());
        else
            list.push(name);
        // None ticked, or every one: that's "all accounts" (new ones included).
        root.set(list.length === 0 || list.length === root.names.length ? "all" : list);
    }

    function nav(a: string): bool {
        switch (a) {
        case "up":
            root.index = Math.max(0, root.index - 1);
            return true;
        case "down":
            root.index = Math.min(root.rows.length - 1, root.index + 1);
            return true;
        case "accept":
            root.run(root.index);
            return true;
        case "left":
        case "right":
            return true;
        }
        return false;
    }

    Component.onCompleted: Profiles.refreshSteam()

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.55)
    }

    Column {
        x: 420
        y: 150
        width: 1080
        spacing: 10

        TText {
            text: qsTr("Steam accounts")
            font.pixelSize: 52
            font.weight: 700
            font.letterSpacing: -1
        }

        TText {
            width: parent.width
            wrapMode: Text.Wrap
            text: qsTr("Which accounts %1 can play on. With more than one, Play asks which, right here in TV mode.").arg(root.p?.name ?? "")
            font.pixelSize: 20
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }

        Item {
            width: 1
            height: 24
        }

        Repeater {
            model: root.rows

            Item {
                id: row

                required property var modelData
                required property int index
                readonly property bool on: root.index === index
                readonly property bool isAcc: modelData.id === "acc"
                readonly property bool checked: isAcc ? root.ticked(modelData.account.account) : root.access === modelData.id

                width: parent.width
                height: (index === 2 ? 56 : 0) + 84

                TText {
                    visible: row.index === 2
                    y: 14
                    x: 8
                    text: qsTr("OR ONLY THESE")
                    font.pixelSize: 14
                    font.weight: 700
                    font.letterSpacing: 1.4
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.55)
                }

                Rectangle {
                    id: box

                    y: row.index === 2 ? 56 : 0
                    width: parent.width
                    height: 76
                    radius: 22
                    color: row.on ? Colours.palette.m3surfaceContainerHigh : Qt.alpha(Colours.palette.m3surfaceContainer, 0.7)

                    FocusRing {
                        anchors.fill: parent
                        radius: 26
                        shown: row.on
                    }

                    // Radio for the first two, tick box for accounts
                    Rectangle {
                        x: 26
                        anchors.verticalCenter: parent.verticalCenter
                        width: 28
                        height: 28
                        radius: row.isAcc ? 8 : 14
                        color: row.checked ? Colours.palette.m3primary : "transparent"
                        border.width: row.checked ? 0 : 2
                        border.color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                        opacity: row.isAcc && root.access === "all" ? 0.55 : 1

                        Symbol {
                            anchors.centerIn: parent
                            visible: row.checked
                            text: row.isAcc ? "check" : "circle"
                            fill: 1
                            size: row.isAcc ? 22 : 12
                            color: Colours.palette.m3onPrimary
                        }
                    }

                    ProfileAvatar {
                        id: av

                        x: 76
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.isAcc
                        size: 44
                        picture: row.isAcc && row.modelData.account.avatar ? "file://" + row.modelData.account.avatar : ""
                        name: row.isAcc ? row.modelData.account.persona : ""
                        colour: Colours.palette.m3secondaryContainer
                    }

                    Column {
                        x: row.isAcc ? 140 : 76
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        TText {
                            text: row.isAcc ? row.modelData.account.persona : row.modelData.label
                            font.pixelSize: 22
                            font.weight: row.checked ? 600 : 500
                        }

                        TText {
                            text: row.isAcc ? (row.modelData.account.remembered ? row.modelData.account.account : qsTr("%1 · needs a sign-in in Steam once").arg(row.modelData.account.account)) : row.modelData.sub
                            font.pixelSize: 16
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: if (TvConfig.data.hoverFocus) root.index = row.index
                        onClicked: {
                            root.index = row.index;
                            root.run(row.index);
                        }
                    }
                }
            }
        }

        TText {
            topPadding: 20
            visible: Profiles.steamAccounts.length === 0
            text: qsTr("No Steam accounts found on this PC yet.")
            font.pixelSize: 20
            color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
        }
    }
}
