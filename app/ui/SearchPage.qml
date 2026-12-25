import QtQuick
import qs.services
import qs.components
import qs.ui

// Search, opened from a tab (its Search button, or / and Ctrl+F on a keyboard): that
// tab's things only. Games: your games. Watch: your shows, movies, seasons and episodes,
// or on a plugin's tab that plugin's own library, online. Music: songs, albums, artists.
// Two layouts (Settings → Search):
//   home  the search bar in the middle at the top, the keyboard (or the focused
//         result's details) under it, results in one row along the bottom.
//   grid  results in a grid, the search bar on top of the details panel (on the side
//         picked in Settings), the keyboard under the bar while typing.
// A physical keyboard types too. Toward the results off the keyboard (or ≡) reaches
// them; B goes back to the keyboard, and B again closes it.
TvPage {
    id: root

    // "games", "watch" or "music"; plugin: a plugin's id, to search it online.
    property string scope: "watch"
    property string plugin: ""
    readonly property bool active: true
    backdrop: focused ? (focused.hero || focused.backdrop || focused.cover || "") : ""
    readonly property bool softBackdrop: !!focused && !focused.hero && !focused.backdrop && !!focused.cover

    property string query: ""
    // Until something is typed, the tab stays where it was (its pick and picture too)
    // and only the search bar grows in over it; the results take over with the first letter.
    readonly property bool overlay: root.query.trim() === ""
    scrim: root.overlay ? "none" : "page"
    enterSlide: false
    exitSlide: false
    property real grow: 0

    Binding {
        target: TvState
        property: "searching"
        value: root.overlay && !root.leaving
    }

    NumberAnimation {
        id: growAnim

        target: root
        property: "grow"
        to: 1
        duration: 520
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
    }

    Component.onCompleted: growAnim.start()

    // "keys", "chips" or "results"
    property string zone: "keys"
    property int index: 0
    property string filter: "all"
    readonly property bool typing: zone === "keys"

    readonly property bool home: TvConfig.data.searchLayout === "home"
    readonly property bool detailsLeft: TvConfig.data.detailsSide === "left"
    readonly property real panelX: root.detailsLeft ? 96 : 1920 - 96 - 600
    readonly property real coversX: root.home || !root.detailsLeft ? 96 : 1920 - 96 - 1080
    // One row: the mouse wheel moves along it.
    readonly property bool wheelSideways: root.home && root.zone === "results"

    signal play(var card)
    signal openDetails(var card)
    signal openCollection(var collection)

    readonly property var source: root.plugin ? SourcePlugins.source(root.plugin) : null
    readonly property string what: root.scope === "games" ? qsTr("your games") : root.scope === "music" ? qsTr("songs, albums and artists") : root.source ? qsTr("%1's library").arg(root.source.name) : qsTr("your shows, movies and episodes")

    readonly property var filters: (root.scope === "watch" ? (root.source ? [{ id: "all", label: qsTr("All") }].concat(root.source.kinds.length > 1 ? [
                { id: "show", icon: "live_tv", label: qsTr("Shows") },
                { id: "movie", icon: "movie", label: qsTr("Movies") }
            ] : []) : [
            { id: "all", label: qsTr("All") },
            { id: "show", icon: "live_tv", label: qsTr("Shows") },
            { id: "movie", icon: "movie", label: qsTr("Movies") },
            { id: "episode", icon: "video_library", label: qsTr("Episodes") }
        ]) : root.scope === "music" ? [
            { id: "all", label: qsTr("All") },
            { id: "song", icon: "music_note", label: qsTr("Songs") },
            { id: "album", icon: "album", label: qsTr("Albums") },
            { id: "artist", icon: "person", label: qsTr("Artists") }
        ] : [])

    // A plugin's answer for what's typed (asked for once typing stops for a moment).
    readonly property var online: root.plugin ? (SourcePlugins.searches[SourcePlugins.searchKey(root.plugin, root.asked)] ?? null) : null
    property string asked: ""

    onQueryChanged: if (root.plugin) ask.restart()

    Timer {
        id: ask

        interval: 600
        onTriggered: {
            root.asked = root.query.trim();
            SourcePlugins.search(root.plugin, root.asked);
        }
    }

    // Everything that matches, best first: [{ group, ...card }]. Games, movies, shows and
    // songs come first, then the rest (seasons, episodes, albums, artists); in each, the
    // closest to what was typed first. A title typed out in full always comes first.
    readonly property var matches: {
        const q = root.query.trim().toLowerCase();
        if (q === "")
            return [];
        if (root.plugin)
            return Media.cardsOf(root.online?.items ?? []).map(c => Object.assign({}, c, { group: c.mediaKind }));
        const _ = History.items;
        const out = [];
        // 0 the whole title, 1 its start, 2 the start of a word in it, 3 anywhere in it
        // (-1 not at all); the fraction is how much of the title is left over.
        const score = t => {
            const s = (t || "").toLowerCase().trim();
            const rest = s.length ? 0.5 * (1 - Math.min(1, q.length / s.length)) : 0;
            if (s === q)
                return 0;
            if (s.startsWith(q))
                return 1 + rest;
            if (s.split(/[\s\-_:.]+/).some(w => w.startsWith(q)))
                return 2 + rest;
            return s.includes(q) ? 3 + rest : -1;
        };
        // kind: below 1 for the ones that come first; also the order among equally close ones.
        const add = (sc, card, kind) => {
            if (sc >= 0)
                out.push([sc === 0 ? 0 : (kind < 1 ? 1 : 2), sc, kind, card]);
        };
        if (root.scope === "games")
            for (const g of Library.games)
                add(score(g.title), Object.assign(Shared.gameCard(g), { group: "game" }), 0);
        if (root.scope === "watch") {
            for (const m of Media.library) {
                const card = Media.card(m);
                add(score(m.title), Object.assign({}, card, { group: m.kind === "show" ? "show" : "movie" }), 0.1);
                for (const s of m.seasons ?? []) {
                    // "Season 2" would match every show: only real names.
                    if (s.name && !/^(season|series|specials?)\s*\d*$/i.test(s.name.trim()))
                        add(score(s.name), Object.assign({}, card, { group: "season", title: s.name, kind: qsTr("Season"), badge: qsTr("Season"), cover: s.poster || card.cover, hero: s.backdrop || card.hero, meta: m.title }), 1.2);
                    for (const e of s.episodes ?? []) {
                        if (Sources.generic(e.title))
                            continue;
                        const sc = score(e.title);
                        if (sc >= 0)
                            add(sc, Object.assign({}, card, {
                                group: "episode",
                                mediaKind: "episode",
                                title: e.title,
                                kind: qsTr("Episode"),
                                badge: qsTr("Episode"),
                                // A frame from the episode itself, in every cover style.
                                cover: e.thumb || s.poster || card.cover,
                                wideCover: e.thumb || card.wideCover,
                                hero: s.backdrop || card.hero,
                                meta: m.title + " · " + Media.epLabel(e),
                                description: e.description ?? "",
                                progress: History.progress(e.id),
                                cta: qsTr("Play"),
                                upNext: e
                            }), 1.1);
                    }
                }
            }
        }
        if (root.scope === "music") {
            for (const t of Music.tracks)
                add(score(t.title), { type: "song", group: "song", title: t.title, kind: qsTr("Song"), badge: qsTr("Song"), cover: t.cover ?? "", wideCover: t.cover ?? "", meta: [t.artist, t.album].filter(x => x).join(" · "), track: t }, 0.2);
            for (const a of Music.albums)
                add(score(a.title), { type: "collection", group: "album", title: a.title, kind: qsTr("Album"), badge: qsTr("Album"), cover: a.cover ?? "", wideCover: a.cover ?? "", meta: [a.artist, a.year ? String(a.year) : ""].filter(x => x).join(" · "), collection: a }, 1.3);
            for (const a of Music.artists)
                add(score(a.title), { type: "collection", group: "artist", title: a.title, kind: qsTr("Artist"), badge: qsTr("Artist"), cover: a.cover ?? "", wideCover: a.cover ?? "", meta: a.tracks.length === 1 ? qsTr("1 song") : qsTr("%1 songs").arg(a.tracks.length), collection: a }, 1.0);
        }
        return out.sort((x, y) => x[0] - y[0] || x[1] - y[1] || x[2] - y[2] || x[3].title.localeCompare(y[3].title)).map(x => x[3]);
    }
    readonly property var results: (root.filter === "all" ? root.matches : root.matches.filter(c => c.group === root.filter)).slice(0, 60)
    readonly property var focused: results.length ? results[Math.min(index, results.length - 1)] : null

    backLabel: root.overlay ? "" : root.scope === "games" ? qsTr("Back to Games") : root.scope === "music" ? qsTr("Back to Music") : qsTr("Back to Watch")
    hints: root.zone === "results" ? [
        { button: "accept", label: root.focused?.type === "collection" || root.focused?.mediaKind === "show" || root.focused?.mediaKind === "movie" ? qsTr("Open") : qsTr("Play") },
        { button: "back", label: qsTr("Keyboard") }
    ] : root.zone === "keys" && root.matches.length ? [{ button: "options", label: qsTr("To the results") }] : []

    onResultsChanged: if (index >= results.length) index = Math.max(0, results.length - 1)

    function typeText(t: string): void {
        keyboard.type(t);
    }

    function activate(c: var): void {
        if (!c)
            return;
        if (c.type === "song")
            Music.play([c.track], 0);
        else if (c.type === "collection")
            root.openCollection(c.collection);
        // A show or a movie: its page (to play, add, download ...), as on Home and Watch.
        else if (c.type === "media" && (c.mediaKind === "show" || c.mediaKind === "movie"))
            root.openDetails(c);
        else
            root.play(c);
    }

    function toChips(): void {
        if (root.filters.length)
            root.zone = "chips";
        else
            root.toResults();
    }

    function toResults(): void {
        if (root.results.length) {
            root.zone = "results";
            root.index = Math.min(root.index, root.results.length - 1);
        }
    }

    function nav(a: string): bool {
        if (root.zone === "keys") {
            const lastRow = keyboard.row === keyboard.rows.length;
            const atRight = lastRow ? keyboard.col === keyboard.bottomKeys.length - 1 : keyboard.col === 9;
            // Toward the results: down in the home layout, sideways off the keyboard in the grid.
            const toward = root.home ? (a === "down" && lastRow) : (root.detailsLeft ? a === "right" && atRight : a === "left" && keyboard.col === 0);
            if (toward || a === "options") {
                if (root.matches.length)
                    root.toChips();
                return root.matches.length > 0 || !(a === "down");
            }
            if (a === "back")
                return false;
            if (a === "down" && lastRow)
                return false;
            keyboard.nav(a);
            return true;
        }
        if (root.zone === "chips") {
            const i = root.filters.findIndex(f => f.id === root.filter);
            switch (a) {
            case "left":
                root.filter = root.filters[Math.max(0, i - 1)].id;
                root.index = 0;
                return true;
            case "right":
                root.filter = root.filters[Math.min(root.filters.length - 1, i + 1)].id;
                root.index = 0;
                return true;
            case "down":
            case "accept":
                root.toResults();
                return true;
            case "up":
            case "back":
                root.zone = "keys";
                return true;
            }
            return false;
        }
        switch (a) {
        case "accept":
            root.activate(root.focused);
            return true;
        case "details":
            if (root.focused && (root.focused.type === "media" || root.focused.type === "game"))
                root.openDetails(root.focused);
            return true;
        case "back":
            root.zone = "keys";
            return true;
        case "up":
            if (!grid.nav("up"))
                root.zone = root.filters.length ? "chips" : "keys";
            return true;
        case "down":
            return grid.nav("down");
        case "left":
        case "right":
            if (!grid.nav(a) && !root.home && (a === "left") === root.detailsLeft)
                root.zone = "keys";
            return true;
        }
        return false;
    }

    // The search bar: in the middle (home), or on top of the details panel (grid).
    Rectangle {
        id: bar

        x: root.home ? (1920 - width) / 2 : root.panelX
        y: root.home ? 140 : 160
        // Grows out of a round search button into the bar.
        width: height + ((root.home ? 760 : 600) - height) * root.grow
        height: 68
        clip: true
        radius: 34
        color: Colours.palette.m3surfaceContainer
        border.width: root.zone === "keys" ? 3 : 0
        border.color: Colours.palette.m3primary

        Symbol {
            x: 22
            anchors.verticalCenter: parent.verticalCenter
            text: "search"
            size: 28
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }

        TText {
            id: queryText

            x: 64
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 24
            elide: root.query !== "" ? Text.ElideLeft : Text.ElideRight
            text: root.query !== "" ? root.query : qsTr("Search %1").arg(root.what)
            font.pixelSize: 24
            color: root.query !== "" ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.5)
        }

        // Caret
        Rectangle {
            x: queryText.x + (root.query !== "" ? Math.min(queryText.width, queryText.contentWidth) + 3 : -6)
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            height: 30
            radius: 1.5
            color: Colours.palette.m3primary
            visible: root.zone === "keys"

            SequentialAnimation on opacity {
                loops: Animation.Infinite
                // (Only while it shows: a blink that runs unseen redraws the screen forever.)
                running: root.zone === "keys" && root.visible && TvState.onScreen

                NumberAnimation {
                    to: 0
                    duration: 500
                }
                NumberAnimation {
                    to: 1
                    duration: 500
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.IBeamCursor
            onClicked: root.zone = "keys"
        }
    }

    // Under the bar while typing.
    Keyboard {
        id: keyboard

        x: bar.x + (bar.width - implicitWidth) / 2
        y: bar.y + bar.height + 22
        text: root.query
        opacity: root.zone === "keys" && root.grow > 0.35 ? 1 : 0
        visible: opacity > 0
        transform: Translate {
            y: -24 * (1 - root.grow)
        }
        onEdited: t => {
            root.query = t;
            root.index = 0;
        }
        onDone: if (root.matches.length) root.toChips()

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    // The focused result's details, where the keyboard was.
    Details {
        x: root.home ? bar.x : root.panelX
        y: root.home ? bar.y + bar.height + 36 : 1080 - 130 - height
        width: root.home ? bar.width : 600
        descriptionLines: root.home ? 2 : 4
        opacity: root.zone !== "keys" && root.focused !== null && !root.overlay ? 1 : 0
        visible: opacity > 0
        card: root.focused

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    // Filters, above the results.
    Row {
        x: root.home ? (1920 - width) / 2 : root.coversX
        y: root.home ? grid.y - 62 : 168
        spacing: 10
        // Home: the keyboard reaches down to here, so the chips come once you leave it.
        opacity: root.matches.length && !(root.home && root.zone === "keys" && Input.usingPad) ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Repeater {
            model: root.filters

            Rectangle {
                id: chip

                required property var modelData
                readonly property bool chosen: root.filter === modelData.id
                readonly property int count: modelData.id === "all" ? root.matches.length : root.matches.filter(c => c.group === modelData.id).length

                width: chipRow.implicitWidth + 36
                height: 46
                radius: 23
                opacity: count > 0 || chosen ? 1 : 0.45
                color: chosen ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, chipArea.containsMouse ? 0.14 : 0.08)

                Behavior on color {
                    CAnim {}
                }

                FocusRing {
                    anchors.fill: parent
                    radius: height / 2
                    shown: root.active && TvState.zone === "content" && root.zone === "chips" && chip.chosen
                }

                Row {
                    id: chipRow

                    anchors.centerIn: parent
                    spacing: 8

                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: text !== ""
                        text: chip.modelData.icon ?? ""
                        size: 22
                        fill: chip.chosen ? 1 : 0
                        color: chip.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    }

                    TText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: chip.modelData.label + (chip.count ? "  " + chip.count : "")
                        font.pixelSize: 18
                        font.weight: chip.chosen ? 600 : 500
                        color: chip.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    }
                }

                MouseArea {
                    id: chipArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.filter = chip.modelData.id;
                        root.index = 0;
                        root.zone = "chips";
                        TvState.zone = "content";
                    }
                }
            }
        }
    }

    CoverGrid {
        id: grid

        x: root.coversX - pad
        y: root.home ? 1080 - Math.max(96, TvState.bottomInset) - rowHeight - topMargin : 244
        width: root.home ? 1920 - x : 1080 + 2 * pad + 28
        height: root.home ? rowHeight + topMargin : 1080 - y - Math.max(96, TvState.bottomInset)
        cards: root.results
        index: root.index
        style: TvConfig.data.searchCovers ?? "portrait"
        single: root.home
        shown: root.results.length > 0
        held: root.zone !== "results"
        pixelScale: root.pixelScale
        iconFor: c => c.icon ?? ""
        subtitle: c => c?.kind ?? ""
        onActivated: i => root.activate(root.results[i])
        onPicked: i => {
            root.index = i;
            root.zone = "results";
            TvState.zone = "content";
        }
    }

    // Nothing typed, or nothing found: where the results go.
    TText {
        x: root.home ? (1920 - width) / 2 : root.coversX
        y: root.home ? grid.y + 80 : 300
        width: root.home ? implicitWidth : 1000
        wrapMode: Text.Wrap
        text: {
            const q = root.query.trim();
            if (root.source && !root.source.search)
                return qsTr("%1 can't search. Everything it has is in its tab.").arg(root.source.name);
            if (q === "")
                return ""; // the tab shows through until something is typed
            if (root.plugin && (q !== root.asked || (root.online?.loading ?? true)))
                return qsTr("Looking on %1…").arg(root.source?.name ?? root.plugin);
            if (root.online?.error && !root.results.length)
                return root.online.error.title + (root.online.error.message ? " " + root.online.error.message : "");
            return root.results.length === 0 ? qsTr("Nothing matches “%1”").arg(q) : "";
        }
        font.pixelSize: 26
        color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
    }
}
