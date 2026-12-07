import QtQuick
import qs.services
import qs.components

// Which Steam account to play as: the Play button itself grows longer, and the part it
// grows holds the accounts this profile may use (picture and name, nothing else), so the
// choice is made here and never in Steam's own chooser. Same pill, same colour. Y makes
// the focused account the profile's default (no more asking). B shrinks it back.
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
    hints: []

    // ------------------------------------------------------------------ the morph
    // t: 0 the Play button as it is, 1 grown to hold the accounts.
    property real t: 0
    property string chosen: ""
    readonly property var src: root.morphFrom ?? ({
            x: (root.width - 200) / 2,
            y: root.height - 260,
            width: 200,
            height: 64,
            radius: 32
        })
    readonly property real fontSize: Math.round(src.height / 2.9)
    // Grows to the right, or to the left when there is no room.
    readonly property real endW: src.width + extra.implicitWidth + 10
    readonly property bool leftward: src.x + endW > root.width - 48

    function lerp(a: real, b: real, k: real): real {
        return a + (b - a) * k;
    }

    Component.onCompleted: {
        Profiles.refreshSteam();
        root.t = 1;
    }

    onLeave: {
        if (root.chosen)
            root.liftOff = true;
        else
            root.t = 0;
    }
    property bool liftOff: false

    Behavior on t {
        NumberAnimation {
            duration: root.leaving ? 340 : 520
            easing.type: Easing.BezierSpline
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

    // Dims what is behind a little; a click on it cancels.
    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 0.3 * root.t * (root.liftOff ? 0 : 1)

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

    // The Play button, longer.
    Rectangle {
        id: pill

        readonly property real w: root.lerp(root.src.width, root.endW, root.t)

        x: root.leftward ? root.src.x + root.src.width - w : root.src.x
        y: root.src.y
        width: w
        height: root.src.height
        radius: height / 2
        color: Colours.palette.m3primary
        opacity: root.liftOff ? 0 : 1

        Behavior on opacity {
            NumberAnimation {
                duration: 240
            }
        }

        MouseArea {
            anchors.fill: parent
        }

        FocusRing {
            anchors.fill: parent
            radius: height / 2 + 4
            shown: !root.leaving
        }

        // Y: always play as the focused account (Settings can make it ask again).
        Rectangle {
            visible: TvConfig.data.showHints && root.t > 0.6
            anchors.right: parent.right
            anchors.rightMargin: 14
            y: parent.height - height / 2
            z: 3
            width: alwaysRow.implicitWidth + 20
            height: 34
            radius: 17
            color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.12))
            border.width: 2
            border.color: Colours.palette.m3primary

            Row {
                id: alwaysRow

                x: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7

                ButtonGlyph {
                    anchors.verticalCenter: parent.verticalCenter
                    button: "details"
                    filled: false
                    size: 22
                }

                TText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Always use")
                    font.pixelSize: 15
                    font.weight: 500
                }
            }
        }

        // "A  Play", exactly where the button has it.
        Row {
            id: playLabel

            x: root.leftward ? pill.width - root.src.width + root.fontSize * 0.9 : root.fontSize * 0.9
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14

            ButtonGlyph {
                anchors.verticalCenter: parent.verticalCenter
                button: "accept"
                size: root.fontSize * 1.45
                filled: true
                tint: Colours.palette.m3onPrimary
                onTint: Colours.palette.m3primary
            }

            TText {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Play")
                font.pixelSize: root.fontSize
                font.weight: 600
                color: Colours.palette.m3onPrimary
            }
        }

        // The extension: the accounts.
        Item {
            x: root.leftward ? 0 : root.src.width
            width: pill.width - root.src.width
            height: parent.height
            clip: true

            Rectangle {
                x: root.leftward ? parent.width - 1 : 0
                anchors.verticalCenter: parent.verticalCenter
                width: 2
                height: parent.height * 0.44
                radius: 1
                color: Qt.alpha(Colours.palette.m3onPrimary, 0.3)
                opacity: root.t
            }

            Row {
                id: extra

                x: root.leftward ? parent.width - implicitWidth - 6 : 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                leftPadding: 4
                rightPadding: 4

                Repeater {
                    model: root.accounts

                    Rectangle {
                        id: chip

                        required property var modelData
                        required property int index
                        readonly property bool on: root.index === index

                        width: chipRow.implicitWidth + 28
                        height: root.src.height - 14
                        radius: height / 2
                        color: on ? Colours.palette.m3onPrimary : "transparent"
                        // One after the other, as the button grows past them.
                        opacity: Math.max(0, Math.min(1, (root.t - 0.25 - index * 0.12) / 0.4))

                        Behavior on color {
                            CAnim {}
                        }

                        Row {
                            id: chipRow

                            x: 7
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10

                            ProfileAvatar {
                                anchors.verticalCenter: parent.verticalCenter
                                width: chip.height - 14
                                height: width
                                size: width
                                picture: chip.modelData.avatar ? "file://" + chip.modelData.avatar : ""
                                name: chip.modelData.persona
                                colour: Colours.palette.m3tertiaryContainer
                            }

                            TText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: chip.modelData.persona
                                font.pixelSize: root.fontSize * 0.86
                                font.weight: 600
                                color: chip.on ? Colours.palette.m3primary : Colours.palette.m3onPrimary
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: if (TvConfig.data.hoverFocus) root.index = chip.index
                            onClicked: root.choose(chip.index)
                        }
                    }
                }
            }
        }
    }
}
