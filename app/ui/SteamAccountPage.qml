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
    // 0: the shape it grew from (the Play button); 1: the card.
    property real t: 0
    property string chosen: ""
    readonly property var start: root.morphFrom ?? ({
            x: card.endX + card.endW / 2 - 60,
            y: card.endY + card.endH + 40,
            width: 120,
            height: 56,
            radius: 28
        })

    function lerp(a: real, b: real, k: real): real {
        return a + (b - a) * k;
    }

    Component.onCompleted: {
        Profiles.refreshSteam();
        root.t = 1;
    }

    onLeave: {
        // Picked: the card lifts away; cancelled: it shrinks back into the button.
        if (root.chosen)
            root.liftOff = true;
        else
            root.t = 0;
    }
    property bool liftOff: false

    Behavior on t {
        NumberAnimation {
            duration: root.t > 0.5 ? 380 : 520
            easing.type: Easing.BezierSpline
            // Material's emphasized curves: decelerate in, accelerate out.
            easing.bezierCurve: root.leaving ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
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
        opacity: 0.5 * Math.min(1, root.t * 1.4) * (root.liftOff ? 0 : 1)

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

        readonly property int tileW: 196
        readonly property real endW: Math.max(600, root.accounts.length * tileW + (root.accounts.length - 1) * 20 + 96)
        readonly property real endH: content.implicitHeight + 88
        readonly property real endX: (root.width - endW) / 2
        readonly property real endY: root.height - 200 - endH

        x: root.lerp(root.start.x, endX, root.t)
        y: root.lerp(root.start.y, endY, root.t) - (root.liftOff ? 40 : 0)
        width: root.lerp(root.start.width, endW, root.t)
        height: root.lerp(root.start.height, endH, root.t)
        radius: root.lerp(root.start.radius, 36, root.t)
        // Starts in the button's colour and settles into a surface.
        color: Qt.tint(Colours.palette.m3surfaceContainerHigh, Qt.alpha(Colours.palette.m3primary, Math.max(0, 1 - root.t * 1.6)))
        clip: true
        opacity: root.liftOff ? 0 : 1
        scale: root.liftOff ? 1.04 : 1

        Behavior on y {
            enabled: root.liftOff
            NumberAnimation {
                duration: 340
                easing.type: Easing.OutCubic
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: 300
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: 340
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

            x: (card.width - card.endW) / 2 + 48
            y: (card.height - card.endH) / 2 + 44
            width: card.endW - 96
            spacing: 26
            opacity: Math.max(0, (root.t - 0.45) / 0.55)
            scale: 0.94 + 0.06 * root.t

            Column {
                width: parent.width
                spacing: 4

                TText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: qsTr("Play as")
                    font.pixelSize: 18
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
                    font.pixelSize: 34
                    font.weight: 700
                    font.letterSpacing: -0.5
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 20

                Repeater {
                    model: root.accounts

                    Item {
                        id: tile

                        required property var modelData
                        required property int index
                        readonly property bool on: root.index === index
                        readonly property bool signedIn: modelData.account.toLowerCase() === Profiles.steamCurrent.toLowerCase()

                        width: card.tileW
                        height: 196
                        // Each account arrives a beat after the one before it.
                        opacity: Math.max(0, Math.min(1, (root.t - 0.55 - index * 0.08) / 0.3))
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
                            y: 20
                            width: 104
                            height: 104
                            scale: tile.on ? 1.06 : 1

                            Behavior on scale {
                                Anim {
                                    type: Anim.FastSpatial
                                }
                            }

                            ProfileAvatar {
                                anchors.fill: parent
                                size: 104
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
                            y: pic.y + pic.height + 14
                            spacing: 3

                            TText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(implicitWidth, card.tileW - 20)
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: tile.modelData.persona
                                font.pixelSize: 21
                                font.weight: 600
                                color: tile.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                            }

                            TText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: tile.signedIn && Profiles.steamRunning ? qsTr("Signed in") : tile.modelData.remembered ? qsTr("Ready") : qsTr("Needs a sign-in")
                                font.pixelSize: 15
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
                font.pixelSize: 16
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }
        }
    }
}
