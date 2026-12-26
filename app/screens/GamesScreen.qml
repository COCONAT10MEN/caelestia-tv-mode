import QtQuick
import qs.services
import qs.components
import qs.ui

// Games: one library for every source. Sources are filters (All · Installed · Favorites ·
// Source ▾), not tabs. "Recently played" first, then a row for each connected source.
Item {
    id: root

    property real pixelScale: 1
    property bool active

    signal openDetails(var item)
    signal play(var item)
    signal secondary(var item)
    signal more(var item)
    signal addGame
    signal search

    // all | installed | favorites
    property string filter: "all"
    // "" (every source) | steam | atlauncher | shortcut
    property string source: ""

    // No launcher on this device (Caelestia TV OS): the tab only says so.
    readonly property bool none: Launchers.none

    readonly property var favorites: TvConfig.data.favorites ?? []

    function card(g: var): var {
        return Object.assign(Shared.gameCard(g), { badge: "" });
    }

    function keep(g: var): bool {
        if (root.filter === "installed" && !g.installed)
            return false;
        if (root.filter === "favorites" && root.favorites.indexOf(g.id) < 0)
            return false;
        return root.source === "" || g.source === root.source;
    }

    // Cozy ("home"): laid out like Home, the hero on top and one row of covers under it
    // (up / down go to the next row, which peeks in at the bottom). Compact ("grid"):
    // every game in one grid beside the details (on the side picked in Settings).
    readonly property bool home: (TvConfig.data.gamesLayout ?? "home") !== "grid"
    readonly property bool detailsLeft: TvConfig.data.detailsSide === "left"
    readonly property string coverStyle: TvConfig.data.gamesCovers ?? "portrait"
    readonly property real coversX: root.home || !root.detailsLeft ? 96 : 1920 - 96 - 1080
    // Recently played, Steam and the wishlist follow the cover style (the others only
    // have wide art). The same sizes as Home's row.
    readonly property string coverSize: root.coverStyle === "landscape" ? "landscape" : "cover"

    readonly property var rows: {
        const out = [];
        if (root.none)
            return out;
        const recent = Library.recentGames.filter(keep).slice(0, 20);
        if (recent.length)
            out.push({ key: "recent", title: qsTr("Recently played"), size: root.coverSize, items: recent.map(g => root.card(g)) });
        const steam = Library.bySource("steam").filter(keep);
        if (Library.sources.steam?.available && (root.source === "" || root.source === "steam") && steam.length)
            out.push({ key: "steam", title: "Steam", size: root.coverSize, items: steam.map(g => root.card(g)) });
        // Your Steam wishlist, sales marked.
        if (root.filter === "all" && (root.source === "" || root.source === "steam") && Steam.wishlist.length)
            out.push({ key: "wishlist", title: qsTr("Wishlist"), size: root.coverSize, items: Steam.wishlist.map(w => Steam.wishCard(w)) });
        const atl = Library.bySource("atlauncher").filter(keep);
        if (Library.sources.atlauncher?.available && (root.source === "" || root.source === "atlauncher"))
            out.push({ key: "atlauncher", title: "ATLauncher", size: "landscape", items: atl.map(g => root.card(g)) });
        if (root.source === "" || root.source === "shortcut")
            out.push({ key: "shortcut", title: qsTr("Your shortcuts"), size: "landscape", add: qsTr("Add a game"), items: Library.bySource("shortcut").filter(keep).map(g => root.card(g)) });
        return out;
    }

    // Grid: every game the filters keep, the last played first.
    readonly property var gridCards: root.home ? [] : Library.games.filter(keep).slice().sort((a, b) => (b.lastPlayed || 0) - (a.lastPlayed || 0) || (a.title ?? "").localeCompare(b.title ?? "")).map(g => root.card(g))
    property int gridIndex: 0

    onGridCardsChanged: if (gridIndex >= gridCards.length) gridIndex = Math.max(0, gridCards.length - 1)

    // -1: the filter chips at the top.
    property int rowIndex: 0
    property int chipIndex: 0
    // The row last picked from (it stays framed while the chips or the bar have the focus).
    property int lastRow: 0
    onRowIndexChanged: if (rowIndex >= 0) lastRow = rowIndex
    readonly property int rowShown: Math.max(0, Math.min(rowIndex >= 0 ? rowIndex : lastRow, rows.length - 1))
    readonly property var currentRow: rows[rowShown] ?? null
    readonly property Item currentRowItem: rowRepeater.count > 0 ? rowRepeater.itemAt(rowShown) : null
    readonly property var focused: root.home ? (currentRowItem?.currentItem ?? null) : (root.gridCards[root.gridIndex] ?? null)
    readonly property string backdrop: focused ? (focused.hero || focused.cover || "") : ""
    readonly property bool softBackdrop: !!focused && !focused.hero && !!focused.cover

    onRowsChanged: if (rowIndex >= rows.length) rowIndex = Math.max(0, rows.length - 1)

    readonly property string sourceText: root.source === "" ? qsTr("Source") : Library.sourceLabel(root.source)
    // The first ones are tabs (LT / RT go through them); the rest are buttons.
    readonly property int tabCount: 3
    readonly property var chips: [
        { id: "all", type: "chip", label: qsTr("All") + "  " + Library.games.length, selected: root.filter === "all" },
        { id: "installed", type: "chip", icon: "download_done", label: qsTr("Installed"), selected: root.filter === "installed" },
        { id: "favorites", type: "chip", icon: "favorite", label: qsTr("Favorites"), selected: root.filter === "favorites" },
        { id: "source", type: "chip", icon: "filter_list", label: root.sourceText + " ▾", selected: root.source !== "" },
        { id: "search", type: "chip", icon: "search", label: qsTr("Search"), selected: false }
    ].concat(root.home ? [] : [{ id: "add", type: "chip", icon: "add", label: qsTr("Add a game"), selected: false }])

    // Home: the hero's own buttons say what A and Y do.
    readonly property var hints: root.home || root.none ? [] : root.focused ? [
        { button: "accept", label: root.focused.cta },
        { button: "details", label: root.focused.secondary?.label ?? qsTr("Details") },
        { button: "options", label: qsTr("More") }
    ] : []

    function headerAction(id: string): void {
        if (id === "search") {
            root.search();
            return;
        }
        if (id === "add") {
            root.addGame();
            return;
        }
        if (id === "source") {
            const order = [""].concat(["steam", "atlauncher", "shortcut"].filter(s => s === "shortcut" || Library.sources[s]?.available));
            root.source = order[(order.indexOf(root.source) + 1) % order.length];
        } else {
            root.filter = id;
        }
        root.rowIndex = 0;
    }

    function nav(a: string): bool {
        if (root.none)
            return false;
        // LT / RT: through the tabs (All, Installed, Favorites), from anywhere on the tab.
        // Source and Search come after them, with their own buttons.
        if (a === "prevPage" || a === "nextPage") {
            const n = root.tabCount;
            const i = (Math.max(0, root.chips.findIndex(c => c.id === root.filter)) + (a === "nextPage" ? 1 : -1) + n) % n;
            root.headerAction(root.chips[i].id);
            root.rowIndex = -1;
            root.chipIndex = i;
            return true;
        }
        if (root.rowIndex < 0) {
            switch (a) {
            case "left":
                root.chipIndex = Math.max(0, root.chipIndex - 1);
                return true;
            case "right":
                root.chipIndex = Math.min(root.chips.length - 1, root.chipIndex + 1);
                return true;
            case "accept":
                root.headerAction(root.chips[root.chipIndex].id);
                root.rowIndex = -1;
                return true;
            case "down":
                if (root.home ? root.rows.length : root.gridCards.length)
                    root.rowIndex = 0;
                return true;
            }
            return false;
        }
        if (!root.home) {
            if (a === "up" && !grid.nav("up")) {
                root.rowIndex = -1;
                return true;
            }
            if (["left", "right", "down", "up"].includes(a)) {
                grid.nav(a);
                return true;
            }
            if (a === "accept") {
                if (root.focused)
                    root.play(root.focused);
                return true;
            }
        }
        if (!root.home && ["details", "options", "x"].includes(a) && root.focused) {
            if (a === "options")
                root.more(root.focused);
            else if (a === "details" && root.focused.secondary)
                root.secondary(root.focused);
            else
                root.openDetails(root.focused);
            return true;
        }
        const row = root.currentRowItem;
        if (!row)
            return false;
        if (a === "up") {
            if (root.rowIndex > 0)
                root.rowIndex--;
            else
                root.rowIndex = -1;
            return true;
        }
        if (a === "down") {
            if (root.rowIndex < root.rows.length - 1)
                root.rowIndex++;
            return true;
        }
        if (a === "accept") {
            activate(row.current);
            return true;
        }
        if (a === "details" && root.focused) {
            if (root.focused.secondary)
                root.secondary(root.focused);
            else
                root.openDetails(root.focused);
            return true;
        }
        if (a === "options" && root.focused) {
            root.more(root.focused);
            return true;
        }
        if (a === "x" && root.focused) {
            root.openDetails(root.focused);
            return true;
        }
        return row.nav(a);
    }

    function activate(i: int): void {
        const row = root.currentRow;
        if (!row)
            return;
        if (i >= row.items.length)
            root.addGame();
        else
            root.play(row.items[i]);
    }

    // Filters.
    Row {
        x: root.coversX
        y: root.home ? 118 + TvState.topInset : 168
        spacing: 12

        // A search open over the tab: its bar takes this row's place.
        opacity: TvState.searching ? 0 : 1
        visible: opacity > 0 && !root.none

        Behavior on opacity {
            NumberAnimation {
                duration: 220
                easing.type: Easing.OutCubic
            }
        }

        SubTabGlyph {
            button: "prevPage"
        }

        Repeater {
            model: root.chips.slice(0, root.tabCount)
            delegate: chipDelegate
        }

        SubTabGlyph {
            button: "nextPage"
        }

        Repeater {
            model: root.chips.slice(root.tabCount)
            delegate: chipDelegate
        }

        Component {
            id: chipDelegate

            Item {
                id: chip

                required property var modelData
                // Its place in root.chips (two Repeaters share this).
                readonly property int at: root.chips.findIndex(c => c.id === chip.modelData.id)

                width: chipRow.implicitWidth + 40
                height: 46

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: chip.modelData.selected ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, chipArea.containsMouse ? 0.14 : 0.08)

                    Behavior on color {
                        CAnim {}
                    }
                }

                FocusRing {
                    anchors.fill: parent
                    radius: height / 2
                    shown: root.active && TvState.zone === "content" && root.rowIndex === -1 && root.chipIndex === chip.at
                }

                Row {
                    id: chipRow

                    anchors.centerIn: parent
                    spacing: 8

                    // Its own shortcut, from anywhere on the tab.
                    ButtonGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: chip.modelData.id === "search"
                        button: "search"
                        keyText: "/"
                        filled: false
                        size: 24
                    }

                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: text !== ""
                        text: chip.modelData.icon ?? ""
                        size: 22
                        fill: chip.modelData.selected ? 1 : 0
                        color: chip.modelData.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    }

                    TText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: chip.modelData.label ?? ""
                        font.pixelSize: 18
                        font.weight: 500
                        color: chip.modelData.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    }
                }

                MouseArea {
                    id: chipArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.chipIndex = chip.at;
                        root.headerAction(chip.modelData.id);
                        TvState.zone = "content";
                    }
                }
            }
        }
    }

    // Clear of the navigation bar when it sits at the bottom (as on Home).
    readonly property real lift: TvState.bottomInset > 0 ? 44 : 0

    Hero {
        visible: root.home && !root.none
        x: 96
        // Where Home has it, moved up only if a long description would reach the row.
        y: Math.min(236, viewport.y + 16 - 38 - height)
        width: 1000
        titleSize: 72
        chipSize: 15
        buttonSize: 20
        descriptionLines: 2
        kind: root.focused ? (root.focused.kind || qsTr("Game")) : ""
        source: root.focused?.sourceLabel ?? ""
        title: root.focused?.title ?? (root.currentRow?.add ? qsTr("Add a game") : qsTr("No games here yet"))
        meta: root.focused?.meta ?? (root.currentRow?.add ? qsTr("Anything with a launch command, with its own cover and backdrop.") : qsTr("Try another filter."))
        description: root.focused?.description ?? ""
        primaryText: root.focused?.cta ?? (root.currentRow?.add ? qsTr("Add") : "")
        secondaryText: root.focused?.secondary?.label ?? (root.focused ? qsTr("Details") : "")
        showMore: root.focused !== null
        onPrimary: root.activate(root.currentRowItem?.current ?? 0)
        onSecondary: {
            if (root.focused?.secondary)
                root.secondary(root.focused);
            else if (root.focused)
                root.openDetails(root.focused);
        }
        onMore: if (root.focused) root.more(root.focused)

        Behavior on y {
            Anim {
                type: Anim.DefaultSpatial
            }
        }
    }

    // The focused row sits where Home's row does; the ones above slide up and fade out,
    // the next one peeks in under it, fading out towards the bottom.
    Item {
        id: viewport

        visible: root.home && !root.none
        // The focused row's bottom, inside the viewport.
        readonly property real rowEnd: 16 + (root.currentRowItem?.height ?? 0)

        y: 632 - root.lift
        width: parent.width
        // With the bar at the bottom the row ends just over it (as on Home) and nothing
        // peeks in under it; otherwise the next row shows below, fading out.
        height: TvState.bottomInset > 0 ? rowEnd + 12 : parent.height - y
        clip: true
        layer.enabled: root.home && !root.none
        layer.textureSize: Qt.size(Math.ceil(width * TvState.pixelScale), Math.ceil(height * TvState.pixelScale))
        layer.effect: ShaderEffect {
            property real fadeTop: Math.min(1, 16 / Math.max(1, viewport.height))
            property real fadeBottom: Math.max(0, Math.min(1, (viewport.height - viewport.rowEnd - 6) / Math.max(1, viewport.height)))

            fragmentShader: Qt.resolvedUrl("../ui/shaders/edgefade.frag.qsb")
        }

        Column {
            id: rowsColumn

            y: 16 - root.rowOffset(root.rowIndex)
            width: parent.width
            spacing: 26

            Behavior on y {
                Anim {
                    type: Anim.DefaultSpatial
                }
            }

            Repeater {
                id: rowRepeater

                model: root.rows

                TileRow {
                    required property var modelData
                    required property int index

                    width: rowsColumn.width
                    title: modelData.title
                    subtitle: modelData.key === "atlauncher" && modelData.items.length === 0 ? qsTr("no instances yet") : ""
                    size: modelData.size
                    mixed: root.coverStyle === "mixed" && modelData.size === "cover"
                    items: modelData.items
                    addLabel: modelData.add ?? ""
                    active: root.active && root.rowShown === index
                    held: TvState.zone !== "content" || root.rowIndex !== index
                    pixelScale: root.pixelScale
                    // Rows above the focused one fade as they slide up under the hero.
                    opacity: index < root.rowShown ? 0 : 1
                    onActivated: i => root.activate(i)
                    onFocusRequested: i => {
                        root.rowIndex = index;
                        current = i;
                        TvState.zone = "content";
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 250
                        }
                    }
                }
            }
        }
    }

    CoverGrid {
        id: grid

        visible: !root.home
        x: root.coversX - pad
        y: 244
        width: 1080 + 2 * pad + 28
        height: 1080 - y - Math.max(96, TvState.bottomInset)
        cards: root.gridCards
        index: root.gridIndex
        style: root.coverStyle
        shown: root.active
        held: TvState.zone !== "content" || root.rowIndex < 0
        badges: false
        pixelScale: root.pixelScale
        iconFor: c => "sports_esports"
        subtitle: c => c?.sourceLabel ?? ""
        onActivated: i => root.play(root.gridCards[i])
        onPicked: i => {
            root.gridIndex = i;
            root.rowIndex = 0;
            TvState.zone = "content";
        }
    }

    Details {
        visible: !root.home && opacity > 0
        x: root.detailsLeft ? 96 : 1920 - 96 - 600
        width: 600
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 130
        opacity: root.focused !== null ? 1 : 0
        card: root.focused

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    // Grid, nothing kept by the filters.
    TText {
        visible: !root.home && root.gridCards.length === 0 && !root.none
        x: root.coversX
        y: 300
        text: qsTr("No games here yet")
        font.pixelSize: 48
        font.weight: 700
    }

    // Nothing to play games with.
    Column {
        x: 96
        y: 300
        spacing: 14
        visible: root.none

        Symbol {
            text: "sports_esports"
            size: 64
            color: Colours.palette.m3primary
        }

        TText {
            text: qsTr("Games aren't available on this device")
            font.pixelSize: 48
            font.weight: 700
        }

        TText {
            width: 960
            wrapMode: Text.Wrap
            lineHeight: 1.3
            text: qsTr("Your movies, shows and music are in Watch and Music.")
            font.pixelSize: 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
        }
    }

    function rowOffset(i: int): real {
        // The focused row at the top of the viewport.
        let top = 0;
        for (let k = 0; k < i && k < rowRepeater.count; k++)
            top += (rowRepeater.itemAt(k)?.height ?? 0) + rowsColumn.spacing;
        return top;
    }
}
