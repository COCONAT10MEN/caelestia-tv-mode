import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components
import qs.ui

// Music: Songs · Albums · Artists from your Music folder, Shuffle all, and what's
// playing (yours, or another app's) on the right. Music keeps playing while you
// browse the rest of TV mode.
Item {
    id: root

    property real pixelScale: 1
    property bool active

    signal openNowPlaying
    signal openNowPlayingAt(string tab)
    signal openCollection(var collection)
    signal search

    // songs | liked | playlists | albums | artists
    property string filter: "songs"
    // The mini player on the right has the focus.
    property bool inDeck: false
    // The More menu: { title, entries: [{ id, label, icon }] }
    property var menu: null
    property int menuIndex: 0
    // -1 the top row, 0.. the list or grid
    property int index: -1
    property string topFocus: "songs"

    readonly property var filters: [
        { id: "songs", label: qsTr("Songs"), count: Music.tracks.length },
        { id: "liked", label: qsTr("Liked"), count: Music.liked.length },
        { id: "playlists", label: qsTr("Playlists"), count: Music.playlists.length },
        { id: "albums", label: qsTr("Albums"), count: Music.albums.length },
        { id: "artists", label: qsTr("Artists"), count: Music.artists.length }
    ]
    readonly property var topRow: filters.map(f => f.id).concat(Music.tracks.length ? ["search", "shuffle"] : []).concat(Music.now ? ["now"] : [])
    readonly property var items: filter === "songs" ? Music.tracks : filter === "liked" ? Music.liked : filter === "playlists" ? Music.playlistCards : filter === "albums" ? Music.albums : Music.artists
    readonly property bool listMode: filter === "songs" || filter === "liked"
    // The song / album last picked: it stays highlighted while the chips, the deck or
    // the bar have the focus; the first one if none was, or it's gone.
    property int lastIndex: 0
    readonly property int shownIndex: items.length ? Math.min(index >= 0 ? index : lastIndex, items.length - 1) : -1
    readonly property var focused: shownIndex >= 0 ? (items[shownIndex] ?? null) : null
    readonly property int cols: 5
    readonly property bool grid: !listMode

    readonly property string backdrop: Music.now?.cover ?? ""
    readonly property bool softBackdrop: true
    readonly property var hints: {
        if (root.menu)
            return [{ button: "accept", label: qsTr("Choose") }, { button: "back", label: qsTr("Close") }];
        if (root.inDeck)
            return deck.hints;
        const h = [];
        if (root.index < 0)
            h.push({ button: "accept", label: root.topFocus === "now" ? qsTr("Now playing") : root.topFocus === "shuffle" ? qsTr("Shuffle all") : qsTr("Select") });
        else if (root.listMode)
            h.push({ button: "accept", label: Music.active && Music.track?.id === root.focused?.id ? qsTr("Now playing") : qsTr("Play") });
        else
            h.push({ button: "accept", label: qsTr("Open") });
        if (root.index >= 0)
            h.push({ button: "options", label: qsTr("More") });
        // (X Shuffle all and Y play / pause sit on those buttons.)
        return h;
    }

    onFilterChanged: {
        list.positionViewAtBeginning();
        gridView.positionViewAtBeginning();
        root.index = root.inTop || !root.items.length ? -1 : 0;
    }
    // The top row has the focus because you went there, not because nothing had loaded.
    property bool inTop: false

    onIndexChanged: if (index >= 0) {
        inTop = false;
        lastIndex = index;
    }
    onItemsChanged: {
        if (index >= items.length)
            index = items.length - 1;
        else if (index < 0 && !inTop && items.length)
            index = 0;
    }

    function activate(): void {
        if (root.index < 0) {
            if (root.topFocus === "now")
                root.openNowPlaying();
            else if (root.topFocus === "search")
                root.search();
            else if (root.topFocus === "shuffle")
                Music.shuffleAll(Music.tracks);
            else if (root.items.length)
                root.index = 0;
            return;
        }
        const it = root.focused;
        if (!it)
            return;
        if (root.listMode) {
            if (Music.active && Music.track?.id === it.id) {
                root.openNowPlaying();
            } else {
                if (Music.shuffle)
                    Music.setShuffle(false);
                Music.play(root.items, root.index);
            }
        } else {
            root.openCollection(it);
        }
    }

    // ≡ on a song, album or artist.
    function openMenu(): void {
        const it = root.focused;
        if (!it)
            return;
        const songs = root.listMode ? [it] : (it.tracks ?? []);
        const e = [];
        if (!root.listMode) {
            e.push({ id: "play", label: qsTr("Play"), icon: "play_arrow" });
            e.push({ id: "shuffle", label: qsTr("Shuffle"), icon: "shuffle" });
        }
        e.push({ id: "next", label: qsTr("Play next"), icon: "playlist_play" });
        e.push({ id: "queue", label: qsTr("Add to the queue"), icon: "playlist_add" });
        if (it.kind === "playlist")
            e.push({ id: "deletePl", label: qsTr("Delete this playlist"), icon: "delete" });
        else
            e.push({ id: "addTo", label: qsTr("Add to a playlist"), icon: "queue_music" });
        if (root.listMode)
            e.push({ id: "like", label: Music.isLiked(it) ? qsTr("Unlike") : qsTr("Like"), icon: "favorite" });
        else
            e.push({ id: "likeAll", label: songs.every(t => Music.isLiked(t)) ? qsTr("Unlike all %1").arg(songs.length) : qsTr("Like all %1").arg(songs.length), icon: "favorite" });
        if (root.listMode && it.album)
            e.push({ id: "album", label: qsTr("Go to the album"), icon: "album" });
        if (root.listMode && it.artist)
            e.push({ id: "artist", label: qsTr("Go to the artist"), icon: "person" });
        root.menu = { title: it.title, songs: songs, item: it, entries: e };
        root.menuIndex = 0;
    }

    // The mini player's playlist chip: what to play.
    function choosePlaylist(): void {
        const e = [{ id: "pick:", label: qsTr("All songs"), icon: "library_music" }];
        if (Music.liked.length)
            e.push({ id: "pick:liked", label: qsTr("Liked"), icon: "favorite" });
        for (const p of Music.playlistCards)
            if (p.tracks.length)
                e.push({ id: "pick:" + p.id, label: p.title, icon: "queue_music" });
        root.menu = { title: qsTr("Play"), songs: [], item: null, entries: e };
        root.menuIndex = Math.max(0, e.findIndex(x => x.id === "pick:" + Music.collection));
    }

    function runMenu(i: int): void {
        const m = root.menu;
        const e = m?.entries[i];
        root.menu = null;
        if (!e)
            return;
        if (e.id.startsWith("pick:")) {
            Music.playCollection(e.id.slice(5));
            return;
        }
        if (e.id.startsWith("to:")) {
            Music.addToPlaylist(e.id.slice(3), m.songs);
            return;
        }
        switch (e.id) {
        case "addTo":
            {
                const list = Music.playlists.map(p => ({ id: "to:" + p.id, label: p.name, icon: "queue_music" }));
                list.push({ id: "newPl", label: qsTr("New playlist"), icon: "add" });
                Qt.callLater(() => {
                    root.menu = { title: qsTr("Add to a playlist"), songs: m.songs, item: m.item, entries: list };
                    root.menuIndex = 0;
                });
                return;
            }
        case "newPl":
            Music.createPlaylist(m.songs);
            return;
        case "deletePl":
            Music.deletePlaylist(m.item.id);
            return;
        case "play":
            if (Music.shuffle)
                Music.setShuffle(false);
            if (m.item?.kind === "playlist")
                Music.playCollection(m.item.id);
            else
                Music.play(m.songs, 0);
            break;
        case "shuffle":
            Music.shuffleAll(m.songs);
            break;
        case "next":
            Music.addToQueue(m.songs, true);
            break;
        case "queue":
            Music.addToQueue(m.songs, false);
            break;
        case "like":
            Music.toggleLike(m.item);
            break;
        case "likeAll":
            {
                const all = m.songs.every(t => Music.isLiked(t));
                for (const t of m.songs)
                    if (Music.isLiked(t) === all)
                        Music.toggleLike(t);
                break;
            }
        case "album":
            {
                const a = Music.albums.find(x => x.title === m.item.album && (x.artist === (m.item.albumArtist || m.item.artist)));
                if (a)
                    root.openCollection(a);
                break;
            }
        case "artist":
            {
                const name = (m.item.artist ?? "").split(/\s*(?:,|&|;|\bx\b|\bfeat\.?|\bft\.?)\s*/i)[0].toLowerCase();
                const a = Music.artists.find(x => x.title.toLowerCase() === name);
                if (a)
                    root.openCollection(a);
                break;
            }
        }
    }

    function nav(a: string): bool {
        if (root.menu) {
            switch (a) {
            case "up":
                root.menuIndex = Math.max(0, root.menuIndex - 1);
                break;
            case "down":
                root.menuIndex = Math.min(root.menu.entries.length - 1, root.menuIndex + 1);
                break;
            case "accept":
                root.runMenu(root.menuIndex);
                break;
            case "back":
            case "options":
                root.menu = null;
                break;
            }
            return true;
        }
        if (root.inDeck) {
            if (a === "back") {
                root.inDeck = false;
                return true;
            }
            if (deck.nav(a))
                return true;
            if (a === "left") {
                root.inDeck = false;
                if (root.index < 0 && root.items.length)
                    root.index = 0;
                return true;
            }
            return a === "right" || a === "up" || a === "down";
        }
        if (a === "options") {
            if (root.index >= 0)
                root.openMenu();
            return true;
        }
        // Into the mini player from the right edge.
        if (a === "right" && Music.now && (root.listMode || root.index < 0 && root.topRow.indexOf(root.topFocus) === root.topRow.length - 1 || root.grid && (root.index % root.cols === root.cols - 1 || root.index === root.items.length - 1))) {
            if (root.index >= 0 || root.topFocus === root.topRow[root.topRow.length - 1]) {
                root.inDeck = true;
                deck.enter();
                return true;
            }
        }
        if (a === "x") {
            Music.shuffleAll(Music.tracks);
            return true;
        }
        // LT / RT: along the whole top row (Songs ... Artists, Search, Shuffle all, Now
        // playing), from anywhere on the tab. A kind is picked as it's reached; A uses the rest.
        if (a === "prevPage" || a === "nextPage") {
            const t = root.topRow;
            const i = Math.max(0, t.indexOf(root.index < 0 ? root.topFocus : root.filter));
            root.inTop = true;
            root.index = -1;
            root.topFocus = t[(i + (a === "nextPage" ? 1 : -1) + t.length) % t.length];
            if (root.filters.some(f => f.id === root.topFocus))
                root.filter = root.topFocus;
            return true;
        }
        if (a === "details") {
            Music.toggle();
            return true;
        }
        if (root.index < 0) {
            const i = root.topRow.indexOf(root.topFocus);
            switch (a) {
            case "left":
            case "right":
                {
                    const j = Math.max(0, Math.min(root.topRow.length - 1, (i < 0 ? 0 : i) + (a === "right" ? 1 : -1)));
                    root.topFocus = root.topRow[j];
                    if (root.filters.some(f => f.id === root.topFocus))
                        root.filter = root.topFocus;
                    return true;
                }
            case "down":
                if (root.items.length)
                    root.index = 0;
                return true;
            case "accept":
                root.activate();
                return true;
            }
            return false;
        }
        const c = root.grid ? root.cols : 1;
        switch (a) {
        case "left":
            if (root.grid && root.index % c > 0)
                root.index--;
            return true;
        case "right":
            if (root.grid && root.index % c < c - 1 && root.index < root.items.length - 1)
                root.index++;
            return true;
        case "up":
            if (root.index >= c) {
                root.index -= c;
            } else {
                root.topFocus = root.filter;
                root.inTop = true;
                root.index = -1;
            }
            return true;
        case "down":
            if (root.index + c < root.items.length)
                root.index += c;
            else if (root.grid && Math.floor(root.index / c) < Math.floor((root.items.length - 1) / c))
                root.index = root.items.length - 1;
            return true;
        case "accept":
            root.activate();
            return true;
        }
        return false;
    }

    readonly property bool topActive: root.active && TvState.zone === "content" && root.index < 0

    // Top row: kinds, Shuffle all, Now playing.
    Row {
        x: 96
        y: 168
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
            model: root.filters

            Rectangle {
                id: chip

                required property var modelData
                readonly property bool chosen: root.filter === modelData.id

                width: chipRow.implicitWidth + 40
                height: 50
                radius: 25
                color: chosen ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, chipArea.containsMouse ? 0.14 : 0.08)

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
                    id: chipArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.inTop = true;
                        root.index = -1;
                        root.filter = chip.modelData.id;
                        root.topFocus = chip.modelData.id;
                        TvState.zone = "content";
                    }
                }
            }
        }

        Repeater {
            model: [
                { id: "search", icon: "search", label: qsTr("Search"), shown: Music.tracks.length > 0 },
                { id: "shuffle", icon: "shuffle", label: qsTr("Shuffle all"), shown: Music.tracks.length > 0 },
                { id: "now", icon: "graphic_eq", label: qsTr("Now playing"), shown: Music.now !== null }
            ]

            Rectangle {
                id: pill

                required property var modelData

                visible: modelData.shown

                ButtonGlyph {
                    visible: pill.modelData.id === "shuffle" && TvConfig.data.showHints
                    x: parent.width - width * 0.75
                    y: -height * 0.3
                    z: 2
                    button: "x"
                    size: 22
                    filled: true
                }
                width: pillRow.implicitWidth + 40
                height: 50
                radius: 25
                color: modelData.id === "now" ? Colours.palette.m3primaryContainer : Qt.alpha(Colours.palette.m3onSurface, pillArea.containsMouse ? 0.14 : 0.08)

                FocusRing {
                    anchors.fill: parent
                    radius: height / 2
                    shown: root.topActive && root.topFocus === pill.modelData.id
                }

                Row {
                    id: pillRow

                    anchors.centerIn: parent
                    spacing: 8

                    // Its own shortcut, from anywhere on the tab.
                    ButtonGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: pill.modelData.id === "search"
                        button: "search"
                        keyText: "/"
                        filled: false
                        size: 24
                    }

                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: pill.modelData.icon
                        size: 22
                        color: pill.modelData.id === "now" ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                    }

                    TText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: pill.modelData.label
                        font.pixelSize: 19
                        font.weight: 500
                        color: pill.modelData.id === "now" ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                    }
                }

                MouseArea {
                    id: pillArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.index = -1;
                        root.topFocus = pill.modelData.id;
                        TvState.zone = "content";
                        root.activate();
                    }
                }
            }
        }

        SubTabGlyph {
            button: "nextPage"
        }
    }

    // Songs
    ListView {
        id: list

        x: 96 - 12
        y: 246
        width: 1100 + 24
        height: 1080 - y - 110
        visible: root.listMode && root.items.length > 0
        clip: true
        interactive: false
        leftMargin: 12
        topMargin: 8
        bottomMargin: 20
        spacing: 6
        model: root.listMode ? root.items : []
        currentIndex: Math.max(0, root.index)
        highlight: Item {}
        highlightFollowsCurrentItem: true
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: 120
        preferredHighlightEnd: height - 140
        highlightMoveDuration: 260

        delegate: Item {
            id: song

            required property var modelData
            required property int index
            readonly property bool on: root.active && root.shownIndex === index
            readonly property bool current: Music.active && Music.track?.id === modelData.id

            width: 1100
            height: 78

            Rectangle {
                anchors.fill: parent
                radius: 22
                color: song.on ? Colours.palette.m3surfaceContainerHigh : song.current ? Qt.alpha(Colours.palette.m3primaryContainer, 0.55) : Qt.alpha(Colours.palette.m3surfaceContainer, 0.55)

                Behavior on color {
                    CAnim {}
                }
            }

            FocusRing {
                anchors.fill: parent
                radius: 26
                shown: song.on
                held: TvState.zone !== "content" || root.index < 0 || root.inDeck
            }

            ClippingRectangle {
                id: art

                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 56
                height: 56
                radius: 12
                color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                Image {
                    anchors.fill: parent
                    source: song.modelData.cover ? "file://" + song.modelData.cover : ""
                    sourceSize.width: Math.ceil(56 * root.pixelScale)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }

            Symbol {
                anchors.centerIn: art
                visible: !song.modelData.cover || song.current
                text: song.current ? (Music.playing ? "graphic_eq" : "pause") : "music_note"
                size: 28
                color: song.current ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }

            Column {
                x: 88
                anchors.verticalCenter: parent.verticalCenter
                width: 560
                spacing: 2

                TText {
                    width: parent.width
                    text: song.modelData.title
                    font.pixelSize: 21
                    font.weight: song.current ? 600 : 500
                    color: song.current ? Colours.palette.m3primary : Colours.palette.m3onSurface
                }

                Row {
                    spacing: 8

                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Music.isLiked(song.modelData)
                        text: "favorite"
                        fill: 1
                        size: 16
                        color: Colours.palette.m3error
                    }

                    TText {
                        text: song.modelData.artist || qsTr("Unknown artist")
                        font.pixelSize: 16
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                    }
                }
            }

            TText {
                x: 680
                anchors.verticalCenter: parent.verticalCenter
                width: 300
                text: song.modelData.album
                font.pixelSize: 17
                color: Qt.alpha(Colours.palette.m3onSurface, 0.55)
            }

            TText {
                anchors.right: parent.right
                anchors.rightMargin: 26
                anchors.verticalCenter: parent.verticalCenter
                text: Music.time(song.modelData.duration)
                font.pixelSize: 17
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onEntered: if (TvConfig.data.hoverFocus) {
                    if (root.menu)
                        return;
                    root.index = song.index;
                    root.inDeck = false;
                    TvState.zone = "content";
                }
                onClicked: mouse => {
                    root.index = song.index;
                    if (mouse.button === Qt.RightButton)
                        root.openMenu();
                    else
                        root.activate();
                }
            }
        }
    }

    // Albums / Artists
    GridView {
        id: gridView

        x: 96 - 14
        y: 246
        width: 1150 + 28
        height: 1080 - y - 110
        visible: root.grid && root.items.length > 0
        clip: true
        interactive: false
        leftMargin: 14
        topMargin: 14
        bottomMargin: 14
        cellWidth: (1150 + 28) / root.cols
        cellHeight: cellWidth - 28 + 84
        model: root.grid ? root.items : []
        currentIndex: Math.max(0, root.index)
        highlight: Item {}
        highlightFollowsCurrentItem: true
        highlightRangeMode: GridView.ApplyRange
        preferredHighlightBegin: 0
        preferredHighlightEnd: height - 40
        highlightMoveDuration: 280

        delegate: Item {
            id: cell

            required property var modelData
            required property int index
            readonly property bool on: root.active && root.shownIndex === index
            readonly property bool isArtist: root.filter === "artists"

            width: gridView.cellWidth
            height: gridView.cellHeight

            Item {
                id: cover

                width: cell.width - 28
                height: width
                scale: cell.on ? 1.05 : 1

                Behavior on scale {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                ClippingRectangle {
                    anchors.fill: parent
                    radius: cell.isArtist ? width / 2 : 20
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                    Image {
                        anchors.fill: parent
                        source: cell.modelData.cover ? "file://" + cell.modelData.cover : ""
                        sourceSize.width: Math.ceil(cover.width * 1.05 * root.pixelScale)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }

                Symbol {
                    anchors.centerIn: parent
                    visible: !cell.modelData.cover
                    text: cell.isArtist ? "person" : "album"
                    size: 56
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                }

                FocusRing {
                    anchors.fill: parent
                    radius: cell.isArtist ? width / 2 : 24
                    gap: 1
                    shown: cell.on
                    held: TvState.zone !== "content" || root.index < 0 || root.inDeck
                }
            }

            Column {
                y: cover.height + 14 + (cell.on ? 8 : 0)
                width: cover.width
                spacing: 2

                Behavior on y {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                TText {
                    width: parent.width
                    horizontalAlignment: cell.isArtist ? Text.AlignHCenter : Text.AlignLeft
                    text: cell.modelData.title
                    font.pixelSize: 19
                    font.weight: 500
                }

                TText {
                    width: parent.width
                    horizontalAlignment: cell.isArtist ? Text.AlignHCenter : Text.AlignLeft
                    text: cell.isArtist ? (cell.modelData.tracks.length === 1 ? qsTr("1 song") : qsTr("%1 songs").arg(cell.modelData.tracks.length)) : [cell.modelData.artist, cell.modelData.year ? String(cell.modelData.year) : ""].filter(x => x).join(" · ")
                    font.pixelSize: 15
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: if (TvConfig.data.hoverFocus) {
                    root.index = cell.index;
                    TvState.zone = "content";
                }
                onClicked: {
                    root.index = cell.index;
                    root.activate();
                }
            }
        }
    }

    // Nothing here yet
    Column {
        x: 96
        y: 300
        width: 1000
        spacing: 18
        visible: Music.scanned && root.items.length === 0

        TText {
            text: Music.tracks.length === 0 ? qsTr("No music yet") : root.filter === "liked" ? qsTr("No liked songs yet") : root.filter === "albums" ? qsTr("No albums") : qsTr("No artists")
            font.pixelSize: 48
            font.weight: 700
        }

        TText {
            width: 960
            wrapMode: Text.Wrap
            lineHeight: 1.3
            text: Music.tracks.length === 0 ? qsTr("Put songs in %1 and they show up here by themselves. Another folder can be picked in Settings → Music.").arg(Music.folder.replace(/^\/home\/[^/]+/, "~")) : root.filter === "liked" ? qsTr("Press %1 on a song, or ♥ in the player, to like it.").arg(Input.glyph("options")) : root.filter === "albums" ? qsTr("Songs show up as albums when their tags name one.") : ""
            font.pixelSize: 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
        }
    }

    // What's playing on the right (the mini player); when nothing is, the focused song,
    // album or artist.
    MusicDeck {
        id: deck

        x: 1300
        y: 236
        width: 524
        compact: true
        pixelScale: root.pixelScale
        active: root.inDeck && root.active && TvState.zone === "content" && !root.menu
        visible: Music.now !== null || root.focused !== null
        // (The deck shows what plays while the focus is up in it.)
        preview: root.focused && root.index >= 0 && !root.inDeck ? {
            title: root.focused.title,
            artist: root.filter === "artists" ? (root.focused.tracks.length === 1 ? qsTr("1 song") : qsTr("%1 songs").arg(root.focused.tracks.length)) : (root.focused.artist ?? ""),
            album: root.listMode ? (root.focused.album ?? "") : "",
            year: root.focused.year ?? 0,
            genre: root.listMode ? (root.focused.genre ?? "") : "",
            cover: root.focused.cover ? "file://" + root.focused.cover : "",
            icon: root.filter === "artists" ? "person" : root.filter === "albums" ? "album" : root.filter === "playlists" ? "queue_music" : "music_note"
        } : null
        onExpand: tab => root.openNowPlayingAt(tab)
        onChoosePlaylist: root.choosePlaylist()
    }

    onActiveChanged: if (!active) inDeck = false
    onInDeckChanged: if (inDeck) TvState.zone = "content"

    // The More menu
    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3scrim, 0.5)
        visible: root.menu !== null

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            onClicked: root.menu = null
            onWheel: wheel => wheel.accepted = true
        }
    }

    Rectangle {
        id: menuBox

        anchors.centerIn: parent
        width: 560
        height: menuCol.implicitHeight + 56
        radius: 32
        color: Colours.palette.m3surfaceContainer
        visible: root.menu !== null

        Column {
            id: menuCol

            x: 24
            y: 28
            width: parent.width - 48
            spacing: 4

            TText {
                x: 12
                width: parent.width - 24
                bottomPadding: 14
                text: root.menu?.title ?? ""
                elide: Text.ElideRight
                font.pixelSize: 28
                font.weight: 700
            }

            Repeater {
                model: root.menu?.entries ?? []

                Rectangle {
                    id: me

                    required property var modelData
                    required property int index
                    readonly property bool on: root.menuIndex === index

                    width: parent.width
                    height: 64
                    radius: 20
                    color: on ? Colours.palette.m3surfaceContainerHighest : "transparent"

                    FocusRing {
                        anchors.fill: parent
                        radius: 24
                        shown: me.on
                    }

                    Symbol {
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        text: me.modelData.icon
                        size: 28
                        fill: me.modelData.id.startsWith("like") ? 1 : 0
                        color: me.modelData.id.startsWith("like") ? Colours.palette.m3error : Colours.palette.m3onSurface
                    }

                    TText {
                        x: 66
                        anchors.verticalCenter: parent.verticalCenter
                        text: me.modelData.label
                        font.pixelSize: 21
                        font.weight: me.on ? 600 : 500
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: if (TvConfig.data.hoverFocus) root.menuIndex = me.index
                        onClicked: root.runMenu(me.index)
                    }
                }
            }
        }
    }
}
