import QtQuick
import qs.services
import qs.components
import qs.ui

// Home: a full-screen backdrop of the focused item, its hero section, and "Continue":
// games, movies and shows you were in the middle of, apps pinned from Apps, plus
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
        const recent = games.concat(media).sort((a, b) => (b.lastPlayed || 0) - (a.lastPlayed || 0)).slice(0, 14);
        // Apps pinned from the Apps tab follow what you were in the middle of.
        return recent.concat(Apps.pinned);
    }
    readonly property var focused: row.currentItem
    readonly property string backdrop: focused ? (focused.hero || focused.cover || "") : ""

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
        description: root.focused?.description ?? (root.items.length ? qsTr("Add a movie, a show, or a game with its own launch command.") : qsTr("Your games, movies, shows and apps, in one place. Games from Steam show up here as soon as you play them; add movies and shows from Watch."))
        primaryText: root.focusedMedia ? qsTr("Open") : (root.focused?.cta ?? qsTr("Add"))
        primaryIcon: root.focused ? "" : ""
        secondaryText: root.focusedMedia ? qsTr("Edit") : root.focused ? qsTr("Details") : ""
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
        active: root.active && TvState.zone === "content"
        pixelScale: root.pixelScale
        onActivated: i => root.activate(i)
        onFocusRequested: i => {
            row.current = i;
            TvState.zone = "content";
        }
    }
}
