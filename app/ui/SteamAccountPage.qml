import QtQuick
import qs.services
import qs.components

// "Play <game> on which account?": the Steam accounts this PC has signed in to, so the
// choice is made here instead of in Steam's own account picker. Y makes the focused
// account the profile's default (no more asking).
TvPage {
    id: root

    property var game: null
    // The accounts this profile may use (all of them by default).
    property var accounts: Profiles.steamAccounts
    property int index: Math.max(0, accounts.findIndex(a => a.account.toLowerCase() === Profiles.steamCurrent.toLowerCase()))
    readonly property var focusedAccount: accounts[index] ?? null

    signal picked(string account)

    scrim: "page"
    backLabel: qsTr("Cancel")
    hints: [
        { button: "accept", label: qsTr("Play") },
        { button: "details", label: qsTr("Always use this account") },
        { button: "back", label: qsTr("Cancel") }
    ]

    function choose(i: int): void {
        const a = root.accounts[i];
        if (!a)
            return;
        root.picked(a.account);
        root.closed();
    }

    function nav(a: string): bool {
        switch (a) {
        case "left":
            if (root.index > 0)
                root.index--;
            return true;
        case "right":
            if (root.index < root.accounts.length - 1)
                root.index++;
            return true;
        case "accept":
            root.choose(root.index);
            return true;
        case "details":
            if (root.focusedAccount) {
                Profiles.update(Profiles.current, { steam: [root.focusedAccount.account] });
                root.choose(root.index);
            }
            return true;
        case "up":
        case "down":
            return true;
        }
        return false;
    }

    Component.onCompleted: Profiles.refreshSteam()

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.6)
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 230
        spacing: 14

        TText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("Which Steam account?")
            font.pixelSize: 60
            font.weight: 700
            font.letterSpacing: -1.2
        }

        TText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.game ? qsTr("To play %1").arg(root.game.title) : ""
            font.pixelSize: 24
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 420
        spacing: 64

        Repeater {
            model: root.accounts

            Item {
                id: tile

                required property var modelData
                required property int index
                readonly property bool on: root.index === index
                readonly property bool signedIn: modelData.account.toLowerCase() === Profiles.steamCurrent.toLowerCase()

                width: 240
                height: 340

                Item {
                    id: pic

                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 184
                    height: 184
                    scale: tile.on ? 1.08 : 1

                    Behavior on scale {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }

                    ProfileAvatar {
                        anchors.fill: parent
                        size: 184
                        picture: tile.modelData.avatar ? "file://" + tile.modelData.avatar : ""
                        name: tile.modelData.persona
                        colour: Colours.palette.m3secondaryContainer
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
                        width: Math.min(implicitWidth, 280)
                        horizontalAlignment: Text.AlignHCenter
                        text: tile.modelData.persona
                        font.pixelSize: 26
                        font.weight: tile.on ? 600 : 500
                    }

                    TText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: tile.signedIn ? (Profiles.steamRunning ? qsTr("Signed in") : qsTr("Steam opens on this one")) : tile.modelData.remembered ? qsTr("Switches without a password") : qsTr("Needs a sign-in in Steam")
                        font.pixelSize: 17
                        color: tile.signedIn ? Colours.palette.m3primary : tile.modelData.remembered ? Qt.alpha(Colours.palette.m3onSurface, 0.6) : Colours.palette.m3error
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.index = tile.index
                    onClicked: root.choose(tile.index)
                }
            }
        }
    }

    TText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 830
        width: 1100
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        visible: Profiles.steamRunning
        text: qsTr("Picking the other account closes Steam and opens it again on that account. Change the default in your profile (the picture at the top right).")
        font.pixelSize: 19
        color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
    }
}
