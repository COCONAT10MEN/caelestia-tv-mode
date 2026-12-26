import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components
import qs.ui

// Home: a full-screen backdrop of the focused item, its hero section, and "Continue":
// games, movies and shows you were in the middle of, plus
// "Add to library".
Item {
    id: root

    property real pixelScale: 1
    property bool active

    signal openDetails(var item)
    signal openEdit(var item)
    signal openAdd
    signal play(var item)

    readonly property var items: {
        const games = Library.recentGames.slice(0, 12).map(g => Shared.gameCard(g));
        const media = Media.continueItems.map(m => Shared.mediaCard(m));
        return games.concat(media).sort((a, b) => (b.lastPlayed || 0) - (a.lastPlayed || 0)).slice(0, 14);
    }
    readonly property var focused: row.currentItem
    readonly property string backdrop: focused ? (focused.hero || focused.cover || "") : ""
    readonly property bool softBackdrop: !!focused && !focused.hero && !!focused.cover

    // The hero's own buttons say what A and Y do.
    readonly property var hints: []

    // Movies and shows always open their page first (Play is there); Y edits them.
    // Games and apps play straight away; Y shows their details.
    readonly property bool focusedMedia: root.focused?.type === "media"

    function nav(a: string): bool {
        if (a === "details" && root.focused) {
            if (root.focusedMedia)
                root.openEdit(root.focused);
            else
                root.openDetails(root.focused);
            return true;
        }
        if (a === "accept") {
            activate(row.current);
            return true;
        }
        return row.nav(a);
    }

    function activate(i: int): void {
        if (i >= root.items.length)
            root.openAdd();
        else if (root.items[i]?.type === "media")
            root.openDetails(root.items[i]);
        else
            root.play(root.items[i]);
    }

    // Clear of the navigation bar when it sits at the bottom.
    readonly property real lift: TvState.bottomInset > 0 ? 44 : 0

    Hero {
        x: 96
        // The mockup's 236, moved up only if a long description would reach the row.
        y: Math.min(236, 610 - height) - root.lift

        Behavior on y {
            Anim {
                type: Anim.DefaultSpatial
            }
        }
        width: 860
        descriptionLines: 2
        visible: root.items.length > 0 || row.current >= root.items.length
        kind: root.focused?.kind ?? qsTr("Library")
        source: root.focused?.sourceLabel ?? ""
        title: root.focused?.title ?? (root.items.length ? qsTr("Add to library") : qsTr("Welcome to TV mode"))
        meta: root.focused?.meta ?? ""
        description: root.focused?.description ?? (Launchers.none ? (root.items.length ? qsTr("Add a movie or a show.") : qsTr("Your movies and shows, in one place. What you're in the middle of shows up here; add movies and shows from Watch.")) : root.items.length ? qsTr("Add a movie, a show, or a game with its own launch command.") : qsTr("Your games, movies, shows and apps, in one place. Games from Steam show up here as soon as you play them; add movies and shows from Watch."))
        primaryText: root.focusedMedia ? qsTr("Open") : (root.focused?.cta ?? qsTr("Add"))
        primaryIcon: root.focused ? "" : ""
        secondaryText: root.focused?.from ? "" : root.focusedMedia ? qsTr("Edit") : root.focused ? qsTr("Details") : ""
        onPrimary: root.activate(row.current)
        onSecondary: root.nav("details")
    }

    TileRow {
        id: row

        y: 648 - root.lift
        width: parent.width
        title: qsTr("Continue")
        size: TvConfig.data.homeCovers === "landscape" ? "landscape" : "cover"
        mixed: TvConfig.data.homeCovers === "mixed"
        items: root.items
        addLabel: qsTr("Add to library")
        // The last one picked stays framed while the focus is on the bar.
        active: root.active
        held: TvState.zone !== "content"
        pixelScale: root.pixelScale
        onActivated: i => root.activate(i)
        onFocusRequested: i => {
            row.current = i;
            TvState.zone = "content";
        }
    }

    // Steam friends who are online (with the Steam Web API key), the ones playing first.
    // Just to see: nothing here takes focus.
    Rectangle {
        id: friendsCard

        readonly property var list: Steam.friends.slice(0, 4)

        anchors.right: parent.right
        anchors.rightMargin: 96
        y: 150
        width: 380
        height: friendsCol.implicitHeight + 44
        radius: 28
        color: Qt.alpha(Colours.palette.m3surfaceContainer, 0.82)
        opacity: TvConfig.data.steamFriends && list.length > 0 ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 300
            }
        }

        Column {
            id: friendsCol

            x: 24
            y: 22
            width: parent.width - 48
            spacing: 14

            Row {
                spacing: 10

                Symbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "group"
                    size: 22
                    fill: 1
                    color: Colours.palette.m3primary
                }

                TText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Steam.playing.length ? qsTr("Friends playing") : qsTr("Friends online")
                    font.pixelSize: 18
                    font.weight: 600
                }

                TText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(Steam.friends.length)
                    font.pixelSize: 16
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                }
            }

            Repeater {
                model: friendsCard.list

                Row {
                    id: friend

                    required property var modelData

                    width: friendsCol.width
                    spacing: 14

                    ClippingRectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 44
                        height: 44
                        radius: 22
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.12)

                        Image {
                            anchors.fill: parent
                            source: friend.modelData.avatar ?? ""
                            sourceSize.width: Math.ceil(44 * root.pixelScale)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 58
                        spacing: 1

                        TText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: friend.modelData.name ?? ""
                            font.pixelSize: 17
                            font.weight: 500
                        }

                        TText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: friend.modelData.game || (friend.modelData.state === 1 ? qsTr("Online") : qsTr("Away"))
                            font.pixelSize: 14
                            color: friend.modelData.game ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.6)
                        }
                    }
                }
            }
        }
    }
}
