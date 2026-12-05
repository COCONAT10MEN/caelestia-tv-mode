import QtQuick
import qs.services
import qs.components

// "Who's watching?": pick a profile, add one, or edit one (Y).
TvPage {
    id: root

    // Opened by itself when TV mode starts: B picks nobody new (stays on the current one).
    property bool atStart: false
    // 0..all.length-1 a profile, all.length "Add profile", -1 the "ask at start" switch.
    property int index: Math.max(0, Profiles.all.findIndex(p => p.id === Profiles.current))
    readonly property var tiles: Profiles.all.concat([{ id: "add" }])
    readonly property var focusedProfile: index >= 0 && index < Profiles.all.length ? Profiles.all[index] : null

    signal editProfile(string id)
    signal addProfile

    scrim: "page"
    backLabel: root.atStart ? "" : qsTr("Back")
    hints: root.index === -1 ? [
        { button: "accept", label: qsTr("Change") },
        { button: "back", label: qsTr("Back") }
    ] : root.focusedProfile ? [
        { button: "accept", label: qsTr("Choose") },
        { button: "details", label: qsTr("Edit") },
        { button: "back", label: qsTr("Back") }
    ] : [
        { button: "accept", label: qsTr("Add profile") },
        { button: "back", label: qsTr("Back") }
    ]

    function choose(i: int): void {
        const t = root.tiles[i];
        if (!t)
            return;
        if (t.id === "add") {
            root.addProfile();
            return;
        }
        Profiles.switchTo(t.id);
        root.closed();
    }

    function nav(a: string): bool {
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
            if (root.index >= 0 && Profiles.all.length > 1)
                root.index = -1;
            return true;
        case "up":
            if (root.index === -1)
                root.index = Math.max(0, Profiles.all.findIndex(p => p.id === Profiles.current));
            return true;
        case "accept":
            if (root.index === -1) {
                Profiles.setAskAtStart(!Profiles.askAtStart);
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
        anchors.horizontalCenter: parent.horizontalCenter
        y: 250
        text: qsTr("Who's watching?")
        font.pixelSize: 64
        font.weight: 700
        font.letterSpacing: -1.4
    }

    Row {
        id: tilesRow

        anchors.horizontalCenter: parent.horizontalCenter
        y: 410
        spacing: 56

        Repeater {
            model: root.tiles

            Item {
                id: tile

                required property var modelData
                required property int index
                readonly property bool on: root.index === index
                readonly property bool isAdd: modelData.id === "add"
                readonly property bool isCurrent: modelData.id === Profiles.current

                width: 200
                height: 300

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
                        visible: !tile.isAdd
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
                        text: tile.isCurrent ? qsTr("Watching now") : tile.modelData.session ? qsTr("Your account") : ""
                        font.pixelSize: 17
                        color: tile.isCurrent ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.55)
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

    // Ask at start
    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 800
        width: askRow.implicitWidth + 60
        height: 64
        visible: Profiles.all.length > 1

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
                text: qsTr("Ask who's watching when TV mode opens")
                font.pixelSize: 20
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 56
                height: 32
                radius: 16
                color: Profiles.askAtStart ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.16)

                Rectangle {
                    x: Profiles.askAtStart ? parent.width - width - 4 : 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24
                    height: 24
                    radius: 12
                    color: Profiles.askAtStart ? Colours.palette.m3onPrimary : Qt.alpha(Colours.palette.m3onSurface, 0.7)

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
        y: 760
        visible: Profiles.all.length === 1
        width: 900
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: qsTr("Add a profile for everyone who watches here: each one keeps its own Continue watching and history.")
        font.pixelSize: 20
        color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
    }
}
