import QtQuick
import qs.services
import qs.components
import qs.ui

// Watch: TV shows and movies, each on its own (never mixed), plus Continue watching.
// "New" opens a small menu (TV show / Movie) and then asks for the folder. Each online
// source (a source plugin, SourcePlugins) gets a tab of its own after the kinds: its whole
// library, to open, play, add to yours or download from.
// New videos found in the default folders that need a look show up as "to check".
// A opens a movie's or a show's page (Play is there); Y edits it.
Item {
    id: root

    property real pixelScale: 1
    property bool active

    signal play(var card)
    signal openShow(var card)
    signal openDetails(var card)
    signal openEdit(var card)
    signal openImport(string kind)
    signal openReview
    signal search

    // all | show | movie | continue | "src:<source id>"
    property string filter: "all"
    // -1: the top row; 0..: the grid
    property int index: cards.length ? 0 : -1
    // Focus in the top row: an id from topRow.
    property string topFocus: "new"
    property bool menuOpen: false
    property int menuIndex: 0

    readonly property var filters: [
        { id: "all", label: qsTr("All"), count: Media.library.length },
        { id: "show", icon: "live_tv", label: qsTr("TV shows"), count: Media.shows.length },
        { id: "movie", icon: "movie", label: qsTr("Movies"), count: Media.movies.length },
        { id: "continue", icon: "history", label: qsTr("Continue watching"), count: Media.continueItems.length }
    ]
    // One tab per online source.
    readonly property var sourceTabs: SourcePlugins.list.map(s => ({ id: "src:" + s.id, plugin: s.id, icon: s.icon, label: s.name, count: 0 }))
    readonly property var tabs: filters.concat(sourceTabs)
    // On a source's tab the right-hand button is Filter (if it has any), not New.
    readonly property var topRow: tabs.map(f => f.id).concat(["search"]).concat(Media.review.length ? ["review"] : []).concat(root.canFilter ? ["filter"] : []).concat(root.hasAction ? ["new"] : [])
    // Whose filter this tab has: a source's, or your library's.
    readonly property string filterOf: root.plugin || (root.filter === "continue" ? "" : SourcePlugins.mine)
    // Your library's tabs have it beside New.
    readonly property bool canFilter: !root.plugin && root.filterOf !== "" && Media.library.length > 0
    // The open menu: Filter's, or New's.
    property string menuFor: "new"
    readonly property bool filterMenu: root.plugin !== "" || root.menuFor === "filter"
    readonly property var filterRows: {
        const _ = TvConfig.data.pluginFilters;
        return root.filterOf ? SourcePlugins.filterRows(root.filterOf) : [];
    }
    readonly property int filtersOn: {
        const _ = TvConfig.data.pluginFilters;
        return root.filterOf ? SourcePlugins.filtersOn(root.filterOf) : 0;
    }
    readonly property string filterSummary: {
        const _ = TvConfig.data.pluginFilters;
        return root.filterOf ? SourcePlugins.filterSummary(root.filterOf) : "";
    }
    readonly property bool hasAction: !root.plugin || root.filterRows.length > 0

    // A source with rows of its own ("Trending" ...), while no filter is set: they stack
    // under the details like Home, its whole list as the last row ("Everything").
    readonly property var rowsData: {
        const _ = SourcePlugins.rows;
        return root.plugin ? (SourcePlugins.rows[root.plugin] ?? null) : null;
    }
    readonly property bool rowsMode: root.plugin !== "" && root.filtersOn === 0 && (root.rowsData?.rows?.length ?? 0) > 0
    readonly property var rowList: {
        const _ = History.items;
        if (!root.rowsMode)
            return [];
        return root.rowsData.rows.map(r => ({ title: r.title, cards: Media.cardsOf(r.items) })).concat(root.cards.length ? [{ title: qsTr("Everything"), cards: root.cards, all: true }] : []);
    }
    property int rowAt: 0
    // The column each row was left at.
    property var colAt: ({})
    function col(r: int): int {
        return Math.min(root.colAt[r] ?? 0, Math.max(0, (root.rowList[r]?.cards.length ?? 1) - 1));
    }
    function setCol(r: int, c: int): void {
        const m = Object.assign({}, root.colAt);
        m[r] = c;
        root.colAt = m;
        // Near the end of everything loaded: the next page.
        if (root.rowList[r]?.all && c >= root.rowList[r].cards.length - 12 && root.catalog?.more)
            SourcePlugins.loadCatalog(root.plugin, true);
    }
    readonly property var menu: root.filterMenu ? root.filterRows.map(r => ({ id: r.id, icon: r.id === "kind" ? "category" : ["sort", "order", "tvsort"].includes(r.id) ? "sort" : "tune", label: r.label, sub: r.choices.find(c => c.id === SourcePlugins.filterValue(root.filterOf, r))?.label ?? "", stepper: true })) : [
        { id: "show", icon: "live_tv", label: qsTr("TV show"), sub: qsTr("A show's folder, with all its seasons") },
        { id: "movie", icon: "movie", label: qsTr("Movie"), sub: qsTr("A movie, or a folder of movies") }
    ]

    // The source whose tab is open ("" on the library's own tabs), and its library.
    readonly property string plugin: root.filter.startsWith("src:") ? root.filter.slice(4) : ""
    readonly property var catalog: root.plugin ? (SourcePlugins.catalogs[root.plugin] ?? null) : null

    readonly property var cards: {
        const _ = History.items;
        // A source's tab: what's already in your library shows as it is there.
        if (root.plugin) {
            // shortcut: TV mode's sort only orders the pages loaded so far; fine for a tab you scroll, a plugin wanting a true sort adds its own "sort" filter.
            const by = SourcePlugins.filtersFor(root.plugin).tvsort ?? "";
            const list = (root.catalog?.items ?? []).slice();
            if (by === "az")
                list.sort((a, b) => (a.title ?? "").localeCompare(b.title ?? ""));
            else if (by)
                list.sort((a, b) => by === "new" ? (b.year ?? 0) - (a.year ?? 0) : (a.year ?? 9999) - (b.year ?? 9999));
            return Media.cardsOf(list);
        }
        if (root.filter === "continue")
            return Media.continueItems;
        const set = SourcePlugins.filtersFor(SourcePlugins.mine);
        const list = (root.filter === "all" ? Media.library : root.filter === "show" ? Media.shows : Media.movies).filter(m => !set.genre || (m.genres ?? []).includes(set.genre));
        if (set.sort === "new")
            list.sort((a, b) => (b.added ?? 0) - (a.added ?? 0));
        else if (root.filter === "all")
            list.sort((a, b) => (a.title ?? "").localeCompare(b.title ?? ""));
        return list.map(m => Media.card(m));
    }
    // The card last picked: it stays framed (and its picture behind) while the chips or
    // the bar have the focus; the first one if none was, or it's gone.
    property int lastIndex: 0
    readonly property int shownIndex: cards.length ? Math.min(index >= 0 ? index : lastIndex, cards.length - 1) : -1
    readonly property var focused: root.rowsMode ? (root.rowList[root.rowAt]?.cards[root.col(root.rowAt)] ?? null) : shownIndex >= 0 ? cards[shownIndex] : null
    readonly property string backdrop: focused ? (focused.hero || focused.cover || "") : ""
    // Only a poster to show (no wide picture): blurred and dimmed, like album covers.
    readonly property bool softBackdrop: !!focused && !focused.hero && !!focused.cover

    readonly property var notice: {
        if (SourcePlugins.lastError)
            return { icon: "error", text: SourcePlugins.lastError, bad: true };
        // Some or all of it couldn't be fetched, but there's something to show.
        if (root.plugin && root.catalog?.error && root.cards.length) {
            const when = root.catalog.stale ? Qt.formatDateTime(new Date(root.catalog.stale * 1000), "d MMM, hh:mm") : "";
            const off = root.catalog.error.code === "offline";
            return { icon: "cloud_off", text: when ? (off ? qsTr("Offline · as it was %1").arg(when) : qsTr("Couldn't refresh · as it was %1").arg(when)) : (off ? qsTr("Offline · some of it is missing") : qsTr("Couldn't load all of it")), bad: false };
        }
        const d = Object.values(SourcePlugins.downloads);
        if (d.length)
            return { icon: "download", text: d.length === 1 ? qsTr("Downloading 1 video") : qsTr("Downloading %1 videos").arg(d.length), bad: false };
        return { icon: "", text: "", bad: false };
    }

    readonly property bool focusedRemote: !!root.focused?.item?.plugin && !Media.viewOwn(root.focused.id)
    // Only on another device: nothing to edit here.
    readonly property bool focusedAway: !!root.focused?.from

    // (The hero's buttons, Search and New / Filter carry their own.)
    readonly property var hints: root.menuOpen ? (root.filterMenu ? [
        { button: "accept", label: qsTr("Next choice") },
        { button: "back", label: qsTr("Done") }
    ] : [
        { button: "accept", label: qsTr("Choose") },
        { button: "back", label: qsTr("Close") }
    ]) : root.focused && !root.home ? [
        { button: "accept", label: qsTr("Open") }
    ].concat(root.focusedAway ? [] : [{ button: "details", label: root.focusedRemote ? qsTr("Add to library") : qsTr("Edit") }]) : []

    // The top row has the focus because you went there (not just because nothing was
    // loaded yet), so a list that fills in later doesn't pull the focus away.
    property bool inTop: false

    onIndexChanged: {
        if (index >= 0) {
            inTop = false;
            lastIndex = index;
        }
        // Near the end of what a source sent: its next page.
        if (root.plugin && root.index >= root.cards.length - 12 && root.catalog?.more)
            SourcePlugins.loadCatalog(root.plugin, true);
    }
    onCardsChanged: {
        if (index >= cards.length)
            index = cards.length - 1;
        else if (index < 0 && !inTop && cards.length)
            index = 0;
    }
    onFilterChanged: {
        grid.contentY = -grid.topMargin;
        root.index = root.inTop || !root.cards.length ? -1 : 0;
        root.rowAt = 0;
        root.colAt = ({});
        // (From filter itself: `plugin` may not have caught up yet in here.)
        if (root.filter.startsWith("src:")) {
            SourcePlugins.loadCatalog(root.filter.slice(4), false);
            SourcePlugins.loadRows(root.filter.slice(4));
        }
    }
    // A source taken away while its tab was open.
    onSourceTabsChanged: if (root.plugin && !SourcePlugins.source(root.plugin)) root.filter = "all"

    Connections {
        target: Media

        function onAdded(entry: var): void {
            if (root.filter !== "all")
                root.filter = entry.kind === "movie" ? "movie" : "show";
            Qt.callLater(() => {
                const i = root.cards.findIndex(c => c.id === entry.id);
                if (i >= 0)
                    root.index = i;
            });
        }
    }

    function openMenu(which: string): void {
        root.index = -1;
        root.inTop = true;
        root.topFocus = which;
        root.menuFor = which;
        root.menuIndex = 0;
        root.menuOpen = true;
    }

    function choose(id: string): void {
        if (root.filterMenu) {
            SourcePlugins.stepFilter(root.filterOf, id, 1);
            return;
        }
        root.menuOpen = false;
        root.openImport(id);
    }

    // Y on a source's show or movie that isn't in your library yet.
    function addFocused(): void {
        SourcePlugins.add(root.focused.item, null);
    }

    // "home": the details on top, one row of covers along the bottom. "grid": a grid of
    // covers beside the details (on the side picked in Settings).
    // (A source's rows always look like Home.)
    readonly property bool home: TvConfig.data.watchLayout === "home" || root.rowsMode
    readonly property bool detailsLeft: TvConfig.data.detailsSide === "left"
    // Where the covers (and the row of kinds above them) go.
    readonly property real coversX: root.home || !root.detailsLeft ? 96 : 1920 - 96 - 1080
    readonly property real coversW: root.home ? 1920 - 192 : 1080
    // One row: the mouse wheel moves along it.
    readonly property bool wheelSideways: root.home && root.index >= 0 && !root.menuOpen

    function nav(a: string): bool {
        if (root.menuOpen) {
            switch (a) {
            case "up":
                root.menuIndex = Math.max(0, root.menuIndex - 1);
                return true;
            case "down":
                root.menuIndex = Math.min(root.menu.length - 1, root.menuIndex + 1);
                return true;
            case "accept":
                root.choose(root.menu[root.menuIndex].id);
                return true;
            case "left":
            case "right":
                if (root.filterMenu) {
                    SourcePlugins.stepFilter(root.filterOf, root.menu[root.menuIndex].id, a === "left" ? -1 : 1);
                    return true;
                }
                root.menuOpen = false;
                return true;
            case "back":
            case "x":
                root.menuOpen = false;
                return true;
            }
            return true;
        }
        // LT / RT: through the tabs (All, TV shows ... a plugin's tab), from anywhere on
        // the tab. Search and New have their own buttons.
        if (a === "prevPage" || a === "nextPage") {
            const t = root.tabs.map(f => f.id);
            const i = Math.max(0, t.indexOf(root.filter));
            root.inTop = true;
            root.index = -1;
            root.topFocus = t[(i + (a === "nextPage" ? 1 : -1) + t.length) % t.length];
            root.filter = root.topFocus;
            return true;
        }
        if (a === "x") {
            if (!root.hasAction)
                return true;
            root.openMenu("new");
            return true;
        }
        if (root.index < 0) {
            const i = root.topRow.indexOf(root.topFocus);
            switch (a) {
            case "left":
                root.topFocus = root.topRow[Math.max(0, i - 1)];
                if (root.tabs.some(f => f.id === root.topFocus))
                    root.filter = root.topFocus;
                return true;
            case "right":
                root.topFocus = root.topRow[Math.min(root.topRow.length - 1, i + 1)];
                if (root.tabs.some(f => f.id === root.topFocus))
                    root.filter = root.topFocus;
                return true;
            case "down":
                if (root.cards.length)
                    root.index = 0;
                return true;
            case "accept":
                if (root.topFocus === "new" || root.topFocus === "filter") {
                    root.openMenu(root.topFocus);
                } else if (root.topFocus === "search") {
                    root.search();
                } else if (root.topFocus === "review") {
                    root.openReview();
                } else if (root.plugin && root.catalog?.error) {
                    SourcePlugins.reload(root.plugin);
                } else if (root.cards.length) {
                    root.index = 0;
                }
                return true;
            case "up":
                return false;
            }
            return false;
        }
        if (root.rowsMode) {
            const n = root.rowList[root.rowAt]?.cards.length ?? 0;
            const c = root.col(root.rowAt);
            switch (a) {
            case "up":
                if (root.rowAt > 0) {
                    root.rowAt--;
                } else {
                    root.topFocus = root.filter;
                    root.index = -1;
                    root.inTop = true;
                }
                return true;
            case "down":
                if (root.rowAt >= root.rowList.length - 1)
                    return false;
                root.rowAt++;
                return true;
            case "left":
            case "right": {
                const to = Math.max(0, Math.min(n - 1, c + (a === "left" ? -1 : 1)));
                if (to === c)
                    return false;
                root.setCol(root.rowAt, to);
                return true;
            }
            }
        }
        switch (a) {
        case "up":
            if (!grid.nav("up")) {
                root.topFocus = root.filter;
                root.index = -1;
                root.inTop = true;
            }
            return true;
        case "accept":
            root.activate(root.focused);
            return true;
        case "details":
            if (root.focusedRemote)
                root.addFocused();
            else if (root.focused)
                root.openEdit(root.focused);
            return true;
        case "left":
        case "right":
        case "down":
            grid.nav(a);
            return true;
        }
        return false;
    }

    function activate(c: var): void {
        if (!c)
            return;
        if (c.mediaKind === "show")
            root.openShow(c);
        else
            root.openDetails(c);
    }

    readonly property bool topActive: root.active && TvState.zone === "content" && root.index < 0 && !root.menuOpen

    // Kinds (never mixed), Continue watching, then each online source
    Row {
        id: tabRow

        x: root.coversX
        // Like Home: up where Games has its filters, so the details fit under them.
        y: root.home ? 118 + TvState.topInset : 168
        spacing: 12

        // A search open over the tab: its bar takes this row's place.
        opacity: TvState.searching ? 0 : 1
        visible: opacity > 0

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
            model: root.tabs

            Rectangle {
                id: chip

                required property var modelData
                required property int index
                readonly property bool chosen: root.filter === modelData.id

                width: chipRow.implicitWidth + 40
                height: 50
                radius: 25
                color: chosen ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, area.containsMouse ? 0.14 : 0.08)

                Behavior on color {
                    CAnim {}
                }

                FocusRing {
                    anchors.fill: parent
                    radius: height / 2
                    shown: root.topActive && root.topFocus === chip.modelData.id
                }

                Row {
                    id: chipRow

                    anchors.centerIn: parent
                    spacing: 10

                    Glyph {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: icon !== ""
                        icon: chip.modelData.icon ?? ""
                        size: 23
                        fill: chip.chosen ? 1 : 0
                        color: chip.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    }

                    TText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: chip.modelData.label
                        font.pixelSize: 19
                        font.weight: chip.chosen ? 600 : 500
                        color: chip.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: chip.modelData.count > 0
                        width: Math.max(28, countText.implicitWidth + 14)
                        height: 28
                        radius: 14
                        color: chip.chosen ? Qt.alpha(Colours.palette.m3onSecondaryContainer, 0.14) : Qt.alpha(Colours.palette.m3onSurface, 0.1)

                        TText {
                            id: countText

                            anchors.centerIn: parent
                            text: String(chip.modelData.count)
                            font.pixelSize: 15
                            font.weight: 600
                            color: chip.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                        }
                    }
                }

                MouseArea {
                    id: area

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.filter === chip.modelData.id && root.plugin && root.catalog?.error)
                            SourcePlugins.reload(root.plugin);
                        root.index = -1;
                        root.inTop = true;
                        root.filter = chip.modelData.id;
                        root.topFocus = chip.modelData.id;
                        TvState.zone = "content";
                    }
                }
            }
        }

        SubTabGlyph {
            button: "nextPage"
        }
    }

    // Right side of the top row: things to check, and New. When it doesn't fit beside the
    // tabs, it goes down a line, and what's under it makes room.
    readonly property bool wrapped: tabRow.x + tabRow.width + 24 + actions.width > 1920 - 96
    property real wrapDrop: root.wrapped ? 66 : 0
    // The backdrop's top shade reaches past the second line, so its buttons read on bright art.
    readonly property real shadeTo: 194 + root.wrapDrop * 1.5

    Behavior on wrapDrop {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    component Act: Rectangle {
        id: btn

        property string which: "new"
        property bool tonal
        readonly property bool open: root.menuOpen && root.menuFor === btn.which
        readonly property color ink: btn.tonal ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onPrimary

        width: btnRow.implicitWidth + 44
        height: 54
        radius: 27
        color: btn.tonal ? Colours.palette.m3secondaryContainer : Colours.palette.m3primary

        FocusRing {
            anchors.fill: parent
            radius: height / 2
            shown: root.topActive && root.topFocus === btn.which && !root.menuOpen
        }

        Row {
            id: btnRow

            anchors.centerIn: parent
            spacing: 8

            // Its own shortcut, from anywhere on the tab.
            ButtonGlyph {
                anchors.verticalCenter: parent.verticalCenter
                visible: btn.which === "new"
                tint: btn.ink
                button: "x"
                keyText: "X"
                filled: false
                size: 24
            }

            Symbol {
                anchors.verticalCenter: parent.verticalCenter
                text: btn.tonal ? "filter_list" : "add"
                size: 26
                weight: 600
                color: btn.ink
            }

            // What the filters are set to, once any is.
            TText {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 420)
                elide: Text.ElideRight
                text: !btn.tonal ? qsTr("New") : root.filterSummary || qsTr("Filter")
                font.pixelSize: 19
                font.weight: 600
                color: btn.ink
            }

            Symbol {
                anchors.verticalCenter: parent.verticalCenter
                text: "expand_more"
                size: 24
                color: btn.ink
                rotation: btn.open ? 180 : 0

                Behavior on rotation {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                TvState.zone = "content";
                if (root.menuOpen)
                    root.menuOpen = false;
                else
                    root.openMenu(btn.which);
            }
        }
    }

    Row {
        id: actions

        // At the covers' right edge, or after the tabs when there are many sources; on the
        // next line, right-aligned, when there's no room beside them.
        x: root.wrapped ? Math.min(1920 - 96, root.coversX + root.coversW) - width : Math.max(root.coversX + root.coversW - width, tabRow.x + tabRow.width + 24)
        y: (root.home ? 116 + TvState.topInset : 166) + root.wrapDrop

        // A search open over the tab: its bar takes this row's place.
        opacity: TvState.searching ? 0 : 1
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 220
                easing.type: Easing.OutCubic
            }
        }
        spacing: 12
        layoutDirection: Qt.RightToLeft

        // New, or on a source's tab: Filter (tonal, with what's set).
        Act {
            id: newBtn

            which: "new"
            visible: root.hasAction
            tonal: root.plugin !== ""
        }

        // Your library's own filter.
        Act {
            id: filterBtn

            which: "filter"
            visible: root.canFilter
            tonal: true
        }

        Rectangle {
            id: reviewBtn

            visible: Media.review.length > 0
            width: reviewRow.implicitWidth + 40
            height: 54
            radius: 27
            color: Colours.palette.m3tertiaryContainer

            FocusRing {
                anchors.fill: parent
                radius: height / 2
                shown: root.topActive && root.topFocus === "review"
            }

            Row {
                id: reviewRow

                anchors.centerIn: parent
                spacing: 10

                Symbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "fact_check"
                    size: 24
                    color: Colours.palette.m3onTertiaryContainer
                }

                TText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Media.review.length === 1 ? qsTr("1 new to check") : qsTr("%1 new to check").arg(Media.review.length)
                    font.pixelSize: 18
                    font.weight: 600
                    color: Colours.palette.m3onTertiaryContainer
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openReview()
            }
        }

        // Search: this tab's things (on a plugin's tab, its library online).
        Rectangle {
            width: searchRow.implicitWidth + 40
            height: 54
            radius: 27
            color: Qt.alpha(Colours.palette.m3onSurface, searchArea.containsMouse ? 0.14 : 0.08)

            FocusRing {
                anchors.fill: parent
                radius: height / 2
                shown: root.topActive && root.topFocus === "search"
            }

            Row {
                id: searchRow

                anchors.centerIn: parent
                spacing: 8

                // Its own shortcut, from anywhere on the tab.
                ButtonGlyph {
                    anchors.verticalCenter: parent.verticalCenter
                    button: "search"
                    keyText: "/"
                    filled: false
                    size: 24
                }

                Symbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "search"
                    size: 24
                }

                TText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Search")
                    font.pixelSize: 18
                    font.weight: 600
                }
            }

            MouseArea {
                id: searchArea

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.search()
            }
        }

        // Online sources: a failure, a saved copy shown while offline, downloads going.
        Rectangle {
            visible: root.notice.text !== ""
            width: noticeRow.implicitWidth + 40
            height: 54
            radius: 27
            color: root.notice.bad ? Colours.palette.m3errorContainer : Colours.palette.m3secondaryContainer

            Row {
                id: noticeRow

                anchors.centerIn: parent
                spacing: 10

                Symbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.notice.icon
                    size: 24
                    color: root.notice.bad ? Colours.palette.m3onErrorContainer : Colours.palette.m3onSecondaryContainer
                }

                TText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.notice.text
                    font.pixelSize: 18
                    font.weight: 600
                    color: root.notice.bad ? Colours.palette.m3onErrorContainer : Colours.palette.m3onSecondaryContainer
                }
            }
        }
    }

    CoverGrid {
        id: grid

        visible: !root.rowsMode
        x: root.coversX - pad
        y: root.home ? 1080 - Math.max(96, TvState.bottomInset) - rowHeight - topMargin : 244 + root.wrapDrop
        width: root.home ? 1920 - x : root.coversW + 2 * pad + 28
        height: root.home ? rowHeight + topMargin : 1080 - y - Math.max(96, TvState.bottomInset)
        cards: root.cards
        index: root.shownIndex
        style: TvConfig.data.coverStyle ?? "portrait"
        single: root.home
        shown: root.active
        held: TvState.zone !== "content" || root.index < 0 || root.menuOpen
        badges: root.filter === "continue" || root.filter === "all"
        pixelScale: root.pixelScale
        iconFor: c => c.mediaKind === "show" ? "tv" : "movie"
        subtitle: c => {
            const m = c?.item;
            if (!m)
                return "";
            if (m.kind === "show" && m.partial)
                return m.year ? qsTr("Show · %1").arg(m.year) : qsTr("Show");
            if (m.kind === "show") {
                const n = m.seasons?.length ?? 0;
                return n === 1 ? qsTr("1 season") : qsTr("%1 seasons").arg(n);
            }
            return [m.year ? String(m.year) : "", Media.len(m.runtime)].filter(x => x).join(" · ");
        }
        opacity: root.menuOpen ? 0.35 : 1
        onActivated: i => root.activate(root.cards[i])
        onPicked: i => {
            root.index = i;
            TvState.zone = "content";
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    // A source's own rows, the focused one where Home has its row.
    ListView {
        id: rowsView

        readonly property real lift: TvState.bottomInset > 0 ? 44 : 0

        y: 648 - lift
        width: parent.width
        height: 1080 - y
        visible: root.rowsMode
        interactive: false
        spacing: 12
        model: root.rowList
        currentIndex: root.rowAt
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: 0
        preferredHighlightEnd: 1
        highlightMoveDuration: 420
        highlightMoveVelocity: -1
        opacity: root.menuOpen ? 0.35 : 1

        delegate: TileRow {
            id: tr

            required property var modelData
            required property int index

            width: rowsView.width
            title: modelData.title
            items: modelData.cards
            size: TvConfig.data.homeCovers === "landscape" ? "landscape" : "cover"
            mixed: TvConfig.data.homeCovers === "mixed"
            current: root.col(index)
            active: root.active && root.rowAt === index && root.index >= 0 && !root.menuOpen
            // The row last in has its tile framed while the focus is elsewhere.
            held: root.rowAt === index && (TvState.zone !== "content" || root.index < 0 || root.menuOpen)
            pixelScale: root.pixelScale
            // One row at a time (the next would run under the bar); beside its title,
            // which one comes next.
            subtitle: root.rowList.length < 2 ? "" : index < root.rowList.length - 1 ? qsTr("%1 of %2 · next: %3").arg(index + 1).arg(root.rowList.length).arg(root.rowList[index + 1].title) : qsTr("%1 of %2").arg(index + 1).arg(root.rowList.length)
            opacity: index === root.rowAt ? 1 : 0
            onActivated: i => {
                root.setCol(index, i);
                root.activate(modelData.cards[i]);
            }
            onFocusRequested: i => {
                root.rowAt = index;
                root.setCol(index, i);
                root.index = 0;
                TvState.zone = "content";
            }

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }
    }

    // Home-like: the focused one's details above the row.
    Hero {
        x: 96
        // Its buttons end well above the row (a focused cover grows up toward them).
        y: Math.min(240, (root.rowsMode ? rowsView.y : grid.y) - 28 - height)
        width: 1000
        visible: root.home
        opacity: root.focused !== null && !root.menuOpen && !TvState.searching ? 1 : 0
        titleSize: 72
        chipSize: 15
        buttonSize: 20
        descriptionLines: 2
        kind: root.focused?.kind ?? ""
        source: root.focused?.sourceLabel ?? ""
        title: root.focused?.title ?? ""
        meta: root.focused?.meta ?? ""
        description: root.focused?.description ?? ""
        primaryText: root.focused?.cta ?? qsTr("Play")
        secondaryText: root.focusedAway ? "" : root.focusedRemote ? qsTr("Add to library") : qsTr("Edit")
        onPrimary: root.activate(root.focused)
        onSecondary: root.nav("details")

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on y {
            Anim {
                type: Anim.DefaultSpatial
            }
        }
    }

    // Background work: folder pickup, adding.
    Row {
        x: 96
        y: 1080 - 150
        spacing: 14
        opacity: status.text !== "" ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        LoadingDots {
            anchors.verticalCenter: parent.verticalCenter
            scale: 0.6
        }

        TText {
            id: status

            anchors.verticalCenter: parent.verticalCenter
            text: Importer.state === "adding" ? (Importer.total ? qsTr("Adding to your library… %1 of %2").arg(Importer.done).arg(Importer.total) : qsTr("Adding to your library…")) : Importer.autoScanning ? Importer.autoText : Media.pending.length ? qsTr("Adding %1…").arg(Media.pending[0].title) : ""
            font.pixelSize: 20
        }
    }

    // Nothing yet
    Column {
        x: 96
        y: 300
        spacing: 14
        visible: root.cards.length === 0
        opacity: visible ? 1 : 0

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        // A source's tab: loading, or why there's nothing.
        LoadingDots {
            visible: root.plugin !== "" && (root.catalog?.loading ?? true)
        }

        Symbol {
            visible: root.plugin !== "" && !!root.catalog?.error && !root.catalog.loading
            text: root.catalog?.error?.code === "offline" ? "wifi_off" : "cloud_off"
            size: 64
            color: Colours.palette.m3primary
        }

        TText {
            visible: root.plugin !== ""
            width: 1100
            wrapMode: Text.Wrap
            text: !root.catalog || root.catalog.loading ? qsTr("Opening %1…").arg(SourcePlugins.name(root.plugin)) : root.catalog.error ? root.catalog.error.title : (root.filtersOn ? qsTr("Nothing here matches your filters") : qsTr("%1 has nothing to show yet").arg(SourcePlugins.name(root.plugin)))
            font.pixelSize: 48
            font.weight: 700
        }

        TText {
            visible: root.plugin !== "" && !!root.catalog?.error && !root.catalog.loading
            width: 960
            wrapMode: Text.Wrap
            lineHeight: 1.3
            text: (root.catalog?.error?.message ? root.catalog.error.message + "\n\n" : "") + qsTr("Nothing from it is saved on this computer yet, so there's nothing to show offline.")
            font.pixelSize: 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
        }

        PillButton {
            visible: root.plugin !== "" && !!root.catalog?.error && !root.catalog.loading
            text: qsTr("Try again")
            icon: "refresh"
            button: "accept"
            primary: true
            focused: root.topActive
            onClicked: SourcePlugins.reload(root.plugin)
        }

        TText {
            visible: root.plugin === ""
            text: root.canFilter && root.filtersOn ? qsTr("Nothing matches the filter") : root.filter === "continue" ? qsTr("Nothing to pick up") : root.filter === "all" ? qsTr("Nothing to watch yet") : root.filter === "show" ? qsTr("No TV shows yet") : qsTr("No movies yet")
            font.pixelSize: 48
            font.weight: 700
        }

        TText {
            visible: root.plugin === ""
            width: 960
            wrapMode: Text.Wrap
            lineHeight: 1.3
            text: root.canFilter && root.filtersOn ? qsTr("Pick another genre in Filter.") : root.filter === "continue" ? qsTr("Movies and shows you stop in the middle of show up here.") : root.filter === "all" ? qsTr("Press New and pick a TV show's folder or a movie. Seasons and episodes are worked out from the folders and file names, and you check everything before it's added.\n\nOr set TV shows and Movies folders in Settings: new videos there appear by themselves.") : root.filter === "show" ? qsTr("Press New → TV show and pick the show's folder. Seasons and episodes are worked out from the folders and file names, and you check everything before it's added.\n\nOr set a TV shows folder in Settings: new shows there appear by themselves.") : qsTr("Press New → Movie and pick a movie, or a folder of them. You check the matches before anything is added.\n\nOr set a Movies folder in Settings: new movies there appear by themselves.")
            font.pixelSize: 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
        }
    }

    // The focused item, beside the grid.
    Details {
        x: root.detailsLeft ? 96 : 1920 - 96 - 600
        width: 600
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 130
        visible: !root.home && opacity > 0
        opacity: root.focused !== null && !root.menuOpen && !TvState.searching ? 1 : 0
        card: root.focused

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    // The New (or Filter) menu opens out of its button (ButtonMenuShape), in its fill.
    property real menuT: root.menuOpen ? 1 : 0
    readonly property Item menuBtn: root.menuFor === "filter" ? filterBtn : newBtn
    // (Kept while it's open: a filter's new name makes the button longer.)
    readonly property rect menuFrom: {
        const p = root.menuBtn.mapToItem(root, 0, 0), _ = [actions.x, actions.y, root.menuBtn.x];
        return Qt.rect(p.x, p.y, root.menuBtn.width, root.menuBtn.height);
    }

    Behavior on menuT {
        NumberAnimation {
            duration: root.menuT > 0.5 ? 240 : 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.menuT > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    ButtonMenuShape {
        id: menuShape

        anchors.fill: parent
        z: 20
        visible: root.menuT > 0.001
        btn: root.menuFrom
        fill: root.menuBtn.color
        t: root.menuT
        endW: 460
        // Its right edge under the button's.
        endX: Math.max(48, Math.min(1920 - 48 - 460, root.menuFrom.x + root.menuFrom.width - 460))
        endH: menuCol.implicitHeight + 24
    }

    // The button over it, as it is.
    ShaderEffectSource {
        z: 20
        visible: root.menuT > 0.001
        x: root.menuFrom.x
        y: root.menuFrom.y
        width: root.menuFrom.width
        height: root.menuFrom.height
        sourceItem: root.menuBtn
        live: true
    }

    Item {
        z: 20
        x: menuShape.panelX
        y: menuShape.panelY
        width: menuShape.panelW
        height: menuShape.panelH
        visible: root.menuT > 0.001
        clip: true

        Item {
            id: menuBox

            readonly property color ink: root.menuBtn.ink

            x: menuShape.endX - parent.x
            y: root.menuFrom.y + root.menuFrom.height + menuShape.curve - parent.y
            width: 460
            height: menuCol.implicitHeight + 24
            opacity: Math.max(0, Math.min(1, (root.menuT - 0.55) / 0.45))

            Column {
                id: menuCol

                x: 12
                y: 12
                width: parent.width - 24
                spacing: 4

                Repeater {
                    model: root.menu

                    Item {
                        id: opt

                        required property var modelData
                        required property int index
                        readonly property bool on: root.menuIndex === index

                        width: menuCol.width
                        height: 84

                        Rectangle {
                            anchors.fill: parent
                            radius: 20
                            color: opt.on ? Qt.alpha(menuBox.ink, 0.14) : (optArea.containsMouse ? Qt.alpha(menuBox.ink, 0.07) : "transparent")

                            Behavior on color {
                                CAnim {}
                            }
                        }

                        Rectangle {
                            x: 16
                            anchors.verticalCenter: parent.verticalCenter
                            width: 52
                            height: 52
                            radius: 26
                            color: opt.on ? menuBox.ink : Qt.alpha(menuBox.ink, 0.12)

                            Behavior on color {
                                CAnim {}
                            }

                            Symbol {
                                anchors.centerIn: parent
                                text: opt.modelData.icon
                                size: 28
                                color: opt.on ? root.menuBtn.color : menuBox.ink
                            }
                        }

                        Column {
                            x: 84
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - (opt.modelData.stepper ? 150 : 100)
                            spacing: 2

                            TText {
                                text: opt.modelData.label
                                font.pixelSize: 21
                                font.weight: 600
                                color: menuBox.ink
                            }

                            TText {
                                width: parent.width
                                elide: Text.ElideRight
                                text: opt.modelData.sub
                                font.pixelSize: 16
                                color: Qt.alpha(menuBox.ink, 0.7)
                            }
                        }

                        // A filter: left / right (or A) go through its choices.
                        Row {
                            visible: !!opt.modelData.stepper
                            anchors.right: parent.right
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter

                            Symbol {
                                text: "chevron_left"
                                size: 26
                                color: Qt.alpha(menuBox.ink, 0.7)
                            }

                            Symbol {
                                text: "chevron_right"
                                size: 26
                                color: Qt.alpha(menuBox.ink, 0.7)
                            }
                        }

                        MouseArea {
                            id: optArea

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: if (TvConfig.data.hoverFocus) root.menuIndex = opt.index
                            onClicked: root.choose(opt.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
