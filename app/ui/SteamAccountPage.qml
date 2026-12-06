import QtQuick
import qs.services
import qs.components

// "Play <game> as …": a small card that grows out of the Play button (or the game's
// tile) with the Steam accounts this profile may use, so the choice is made here and
// never in Steam's own account chooser. Y makes the focused account the profile's
// default (no more asking). B shrinks it back into the button.
TvPage {
    id: root

    property var game: null
    // The accounts this profile may use (all of them by default).
    property var accounts: Profiles.steamAccounts
    property int index: Math.max(0, accounts.findIndex(a => a.account.toLowerCase() === Profiles.steamCurrent.toLowerCase()))
    readonly property var focusedAccount: accounts[index] ?? null
    readonly property bool overlay: true

    signal picked(string account)

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 380
    hints: [
        { button: "accept", label: qsTr("Play") },
        { button: "details", label: qsTr("Always use this account") },
        { button: "back", label: qsTr("Cancel") }
    ]

    // ------------------------------------------------------------------ the morph
    // It comes out of the Play button: first a strip slides out beneath it (or above it,
    // when there is no room below), the width of the button, then the strip opens out
    // into the card. t: 0 nothing, 0.3 the strip, 1 the card.
    property real t: 0
    property string chosen: ""
    readonly property var src: root.morphFrom ?? ({
            x: (root.width - 200) / 2,
            y: root.height - 260,
            width: 200,
            height: 60,
            radius: 30
        })
    readonly property real gap: 14
    readonly property real stripH: 10
    readonly property bool below: src.y + src.height + gap + card.endH < root.height - 130
    readonly property real stripY: below ? src.y + src.height + gap : src.y - gap - stripH
    readonly property real k1: Math.min(1, root.t / 0.3)
    readonly property real k2: Math.max(0, (root.t - 0.3) / 0.7)

    function lerp(a: real, b: real, k: real): real {
        return a + (b - a) * k;
    }

    Component.onCompleted: {
        Profiles.refreshSteam();
        root.t = 1;
    }

    onLeave: {
        // Picked: the card lifts away (the game's card grows out of the account);
        // cancelled: it folds back into the button.
        if (root.chosen)
            root.liftOff = true;
        else
            root.t = 0;
    }
    property bool liftOff: false

    Behavior on t {
        NumberAnimation {
            duration: root.leaving ? 360 : 560
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.leaving ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.2, 0, 0, 1, 1, 1]
        }
    }

    function choose(i: int): void {
        const a = root.accounts[i];
        if (!a || root.leaving)
            return;
        root.index = i;
        root.chosen = a.account;
        root.picked(a.account);
        root.closed();
    }

    function nav(a: string): bool {
        if (root.leaving)
            return true;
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

    // Dims what is behind; a click on it cancels.
    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 0.35 * Math.min(1, root.t * 1.4) * (root.liftOff ? 0 : 1)

        Behavior on opacity {
            enabled: root.liftOff
            NumberAnimation {
                duration: 260
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    Rectangle {
        id: card

        readonly property int tileW: 168
        readonly property real endW: Math.max(420, root.accounts.length * tileW + (root.accounts.length - 1) * 12 + 48)
        readonly property real endH: content.implicitHeight + 48
        readonly property real endX: Math.max(48, Math.min(root.width - 48 - endW, root.src.x))
        readonly property real endY: root.below ? root.stripY : root.stripY + root.stripH - endH
        // The strip under the button.
        readonly property real sx: root.src.x
        readonly property real sw: root.src.width

        x: root.lerp(sx, endX, root.k2)
        y: root.below ? root.stripY : root.lerp(root.stripY + root.stripH * (1 - root.k1), endY, root.k2)
        width: root.lerp(sw * (0.6 + 0.4 * root.k1), endW, root.k2)
        height: root.lerp(root.stripH * root.k1, endH, root.k2)
        radius: Math.min(height / 2, root.lerp(root.stripH / 2, 28, root.k2))
        color: Qt.tint(Colours.palette.m3surfaceContainerHigh, Qt.alpha(Colours.palette.m3primary, Math.max(0, 1 - root.k2 * 1.5)))
        clip: true
        opacity: root.liftOff ? 0 : (root.t > 0.02 ? 1 : 0)
        scale: root.liftOff ? 1.03 : 1
        transformOrigin: root.below ? Item.Top : Item.Bottom

        Behavior on opacity {
            NumberAnimation {
                duration: 260
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: 300
                easing.type: Easing.OutCubic
            }
        }

        // Swallows clicks so they don't reach the dimmer.
        MouseArea {
            anchors.fill: parent
        }

        // Laid out at the card's final size and revealed as the card grows around it.
        Column {
            id: content

            x: 24
            y: root.below ? 22 : card.height - card.endH + 22
            width: card.endW - 48
            spacing: 14
            opacity: Math.max(0, (root.k2 - 0.35) / 0.65)

            Column {
                width: parent.width
                spacing: 4

                TText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: qsTr("Play as")
                    font.pixelSize: 15
                    font.weight: 600
                    font.letterSpacing: 1.4
                    font.capitalization: Font.AllUppercase
                    color: Colours.palette.m3primary
                }

                TText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: root.game?.title ?? ""
                    font.pixelSize: 24
                    font.weight: 700
                    font.letterSpacing: -0.5
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12

                Repeater {
                    model: root.accounts

                    Item {
                        id: tile

                        required property var modelData
                        required property int index
                        readonly property bool on: root.index === index
                        readonly property bool signedIn: modelData.account.toLowerCase() === Profiles.steamCurrent.toLowerCase()

                        width: card.tileW
                        height: 160
                        // Each account arrives a beat after the one before it.
                        opacity: Math.max(0, Math.min(1, (root.k2 - 0.45 - index * 0.1) / 0.35))
                        transform: Translate {
                            y: 18 * (1 - tile.opacity)
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 24
                            color: tile.on ? Colours.palette.m3secondaryContainer : "transparent"

                            Behavior on color {
                                ColorAnimation {
                                    duration: 160
                                }
                            }
                        }

                        Item {
                            id: pic

                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 16
                            width: 80
                            height: 80
                            scale: tile.on ? 1.06 : 1

                            Behavior on scale {
                                Anim {
                                    type: Anim.FastSpatial
                                }
                            }

                            ProfileAvatar {
                                anchors.fill: parent
                                size: 80
                                picture: tile.modelData.avatar ? "file://" + tile.modelData.avatar : ""
                                name: tile.modelData.persona
                                colour: Colours.palette.m3tertiaryContainer
                            }

                            FocusRing {
                                anchors.fill: parent
                                radius: width / 2 + 7
                                gap: 3
                                shown: tile.on
                            }
                        }

                        Column {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: pic.y + pic.height + 10
                            spacing: 2

                            TText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(implicitWidth, card.tileW - 20)
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: tile.modelData.persona
                                font.pixelSize: 18
                                font.weight: 600
                                color: tile.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                            }

                            TText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: tile.signedIn && Profiles.steamRunning ? qsTr("Signed in") : tile.modelData.remembered ? qsTr("Ready") : qsTr("Needs a sign-in")
                                font.pixelSize: 13
                                color: tile.signedIn && Profiles.steamRunning ? Colours.palette.m3primary : tile.modelData.remembered ? Qt.alpha(tile.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface, 0.6) : Colours.palette.m3error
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
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: Profiles.steamRunning && root.focusedAccount && root.focusedAccount.account.toLowerCase() !== Profiles.steamCurrent.toLowerCase()
                text: qsTr("Steam restarts on this account first.")
                font.pixelSize: 14
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }
        }
    }
}
