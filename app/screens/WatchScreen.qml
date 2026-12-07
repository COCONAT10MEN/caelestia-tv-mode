import QtQuick
import qs.services
import qs.components
import qs.ui

// Watch: TV shows and movies, each on its own (never mixed), plus Continue watching.
// "New" opens a small menu (TV show / Movie / Stream link) and then asks for the folder.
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
    signal openLink
    signal openReview

    // all | show | movie | continue
    property string filter: "all"
    // -1: the top row; 0..: the grid
    property int index: cards.length ? 0 : -1
    // Focus in the top row: an id from topRow.
    property string topFocus: "new"
    property bool menuOpen: false
    property int menuIndex: 0

    readonly property var filters: [
        { id: "all", label: qsTr("All"), count: Media.items.length },
        { id: "show", label: qsTr("TV shows"), count: Media.shows.length },
        { id: "movie", label: qsTr("Movies"), count: Media.movies.length },
        { id: "continue", label: qsTr("Continue watching"), count: Media.continueItems.length }
    ]
    readonly property var topRow: filters.map(f => f.id).concat(Media.review.length ? ["review"] : []).concat(["new"])
    readonly property var menu: [
        { id: "show", icon: "live_tv", label: qsTr("TV show"), sub: qsTr("A show's folder, with all its seasons") },
        { id: "movie", icon: "movie", label: qsTr("Movie"), sub: qsTr("A movie, or a folder of movies") },
        { id: "link", icon: "link", label: qsTr("Stream link"), sub: qsTr("A video or a playlist from the web") }
    ]

    readonly property var cards: {
        const _ = History.items;
        if (root.filter === "continue")
            return Media.continueItems;
        if (root.filter === "all")
            return Media.items.slice().sort((a, b) => (a.title ?? "").localeCompare(b.title ?? "")).map(m => Media.card(m));
        return (root.filter === "show" ? Media.shows : Media.movies).map(m => Media.card(m));
    }
    readonly property var focused: index >= 0 && index < cards.length ? cards[index] : null
    readonly property string backdrop: focused ? (focused.hero || focused.cover || "") : ""

    readonly property var hints: root.menuOpen ? [
        { button: "accept", label: qsTr("Choose") },
        { button: "back", label: qsTr("Close") }
    ] : root.focused ? [
        { button: "accept", label: qsTr("Open") },
        { button: "details", label: qsTr("Edit") },
        { button: "x", label: qsTr("New") },
        { button: "back", label: qsTr("Back") }
    ] : [
        { button: "accept", label: qsTr("Select") },
        { button: "back", label: qsTr("Back") }
    ]

    // The top row has the focus because you went there (not just because nothing was
    // loaded yet), so a list that fills in later doesn't pull the focus away.
    property bool inTop: false

    onIndexChanged: if (index >= 0) inTop = false
    onCardsChanged: {
        if (index >= cards.length)
            index = cards.length - 1;
        else if (index < 0 && !inTop && cards.length)
            index = 0;
    }
    onFilterChanged: {
        grid.contentY = -grid.topMargin;
        root.index = root.inTop || !root.cards.length ? -1 : 0;
    }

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

    function choose(id: string): void {
        root.menuOpen = false;
        if (id === "link")
            root.openLink();
        else
            root.openImport(id);
    }

    // Portrait posters five to a row, or landscape backdrops three to a row.
    readonly property bool wideCovers: TvConfig.data.coverStyle === "landscape"
    // Mixed: posters filling every row, and the focused one opens out into its landscape
    // picture. The rest of its row moves along (one pushed past the edge fades away), and
    // near the end the row slides left so the open one is always whole.
    readonly property bool mixedCovers: TvConfig.data.coverStyle === "mixed"
    readonly property int cols: wideCovers ? 3 : 5
    readonly property real tileH: wideCovers ? Math.round((grid.cellWidth - 28) * 9 / 16) : 290
    readonly property real posterW: Math.round(tileH * 2 / 3)
    readonly property real wideW: Math.round(tileH * 16 / 9)
    readonly property real rowW: 1080
    readonly property int openIndex: root.mixedCovers && root.active && TvState.zone === "content" && !root.menuOpen && !!root.cards[root.index]?.wideCover ? root.index : -1
    // Mixed: rows are filled by width, the open one wide. One that only partly fits stays
    // at the end (fading out, so you can tell there's more); what comes after it starts
    // the next row, so nothing is ever pushed out of reach. The open one never wraps: if
    // it's too wide for the end of its row, that row slides left instead.
    readonly property var flow: {
        if (!root.mixedCovers)
            return null;
        const at = [], slide = {};
        let row = 0, x = 0;
        for (let i = 0; i < root.cards.length; i++) {
            const w = i === root.openIndex ? root.wideW : root.posterW;
            if (x > 0 && i !== root.openIndex && x + 0.4 * w > root.rowW) {
                row++;
                x = 0;
            }
            at.push({ row: row, x: x, w: w });
            if (i === root.openIndex && x + w > root.rowW)
                slide[row] = x + w - root.rowW;
            x += w + 28;
        }
        return { at: at, slide: slide, rows: row + 1 };
    }

    function rowOf(i: int): int {
        return root.flow ? (root.flow.at[i]?.row ?? 0) : Math.floor(i / root.cols);
    }

    // Mixed, up/down: the one in the next row whose middle is nearest this one's.
    function nearestIn(row: int): int {
        const f = root.flow, me = f.at[root.index];
        const mid = me.x + me.w / 2;
        let best = -1, d = 1e9;
        for (let i = 0; i < f.at.length; i++) {
            if (f.at[i].row !== row)
                continue;
            const dd = Math.abs(f.at[i].x + root.posterW / 2 - mid);
            if (dd < d) {
                d = dd;
                best = i;
            }
        }
        return best;
    }

    function nav(a: string): bool {
        const cols = root.cols;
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
            case "back":
            case "left":
            case "right":
            case "x":
                root.menuOpen = false;
                return true;
            }
            return true;
        }
        if (a === "x") {
            root.index = -1;
            root.inTop = true;
            root.topFocus = "new";
            root.menuIndex = 0;
            root.menuOpen = true;
            return true;
        }
        if (root.index < 0) {
            const i = root.topRow.indexOf(root.topFocus);
            switch (a) {
            case "left":
                root.topFocus = root.topRow[Math.max(0, i - 1)];
                if (root.filters.some(f => f.id === root.topFocus))
                    root.filter = root.topFocus;
                return true;
            case "right":
                root.topFocus = root.topRow[Math.min(root.topRow.length - 1, i + 1)];
                if (root.filters.some(f => f.id === root.topFocus))
                    root.filter = root.topFocus;
                return true;
            case "down":
                if (root.cards.length)
                    root.index = 0;
                return true;
            case "accept":
                if (root.topFocus === "new") {
                    root.menuIndex = 0;
                    root.menuOpen = true;
                } else if (root.topFocus === "review") {
                    root.openReview();
                } else if (root.cards.length) {
                    root.index = 0;
                }
                return true;
            case "up":
                return false;
            }
            return false;
        }
        if (root.flow && root.index >= 0) {
            const r = root.rowOf(root.index);
            if (a === "left") {
                if (root.index > 0 && root.rowOf(root.index - 1) === r)
                    root.index--;
                return true;
            }
            if (a === "right") {
                if (root.index + 1 < root.cards.length && root.rowOf(root.index + 1) === r)
                    root.index++;
                return true;
            }
            if (a === "down") {
                const n = root.nearestIn(r + 1);
                if (n >= 0)
                    root.index = n;
                return true;
            }
            if (a === "up" && r > 0) {
                root.index = root.nearestIn(r - 1);
                return true;
            }
        }
        switch (a) {
        case "left":
            if (root.index % cols > 0)
                root.index--;
            return true;
        case "right":
            if (root.index % cols < cols - 1 && root.index < root.cards.length - 1)
                root.index++;
            return true;
        case "up":
            if (root.index >= cols)
                root.index -= cols;
            else {
                root.topFocus = root.filter;
                root.index = -1;
                root.inTop = true;
            }
            return true;
        case "down":
            if (root.index + cols < root.cards.length)
                root.index += cols;
            else if (Math.floor(root.index / cols) < Math.floor((root.cards.length - 1) / cols))
                root.index = root.cards.length - 1;
            return true;
        case "accept":
            root.activate(root.focused);
            return true;
        case "details":
            if (root.focused)
                root.openEdit(root.focused);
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

    // Kinds (never mixed) and Continue watching
    Row {
        x: 96
        y: 168
        spacing: 12

        Repeater {
            model: root.filters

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
                        root.index = -1;
                        root.inTop = true;
                        root.filter = chip.modelData.id;
                        root.topFocus = chip.modelData.id;
                        TvState.zone = "content";
                    }
                }
            }
        }
    }

    // Right side of the top row: things to check, and New.
    Row {
        id: actions

        x: 96 + 1080 - width
        y: 166
        spacing: 12
        layoutDirection: Qt.RightToLeft

        Rectangle {
            id: newBtn

            width: newRow.implicitWidth + 44
            height: 54
            radius: 27
            color: Colours.palette.m3primary

            FocusRing {
                anchors.fill: parent
                radius: height / 2
                shown: (root.topActive && root.topFocus === "new") || root.menuOpen
            }

            Row {
                id: newRow

                anchors.centerIn: parent
                spacing: 8

                Symbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "add"
                    size: 26
                    weight: 600
                    color: Colours.palette.m3onPrimary
                }

                TText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("New")
                    font.pixelSize: 19
                    font.weight: 600
                    color: Colours.palette.m3onPrimary
                }

                Symbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "expand_more"
                    size: 24
                    color: Colours.palette.m3onPrimary
                    rotation: root.menuOpen ? 180 : 0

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
                    root.index = -1;
                    root.inTop = true;
                    root.topFocus = "new";
                    root.menuIndex = 0;
                    root.menuOpen = !root.menuOpen;
                    TvState.zone = "content";
                }
            }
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
    }

    GridView {
        id: grid

        x: 96 - 14
        y: 244
        width: 1080 + 28 + 28
        height: 1080 - y - Math.max(96, TvState.bottomInset)
        clip: true
        topMargin: 20
        leftMargin: 14
        cellWidth: (1080 + 28) / root.cols
        cellHeight: root.tileH + 96
        interactive: false
        currentIndex: Math.max(0, root.index)
        highlightFollowsCurrentItem: false
        model: root.cards.length
        cacheBuffer: 800
        // Room for a row the flow adds at the end (mixed).
        footer: Item {
            width: 1
            height: root.flow && root.flow.rows > Math.ceil(root.cards.length / root.cols) ? grid.cellHeight : 0
        }
        opacity: root.menuOpen ? 0.35 : 1

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        onCurrentIndexChanged: positionTimer.restart()

        // New cards rise in: on a kind switch or a newly added item.
        add: Transition {
            ParallelAnimation {
                NumberAnimation {
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: 320
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    property: "scale"
                    from: 0.92
                    to: 1
                    duration: 380
                    easing.type: Easing.OutBack
                }
            }
        }

        Timer {
            id: positionTimer

            interval: 1
            onTriggered: {
                const rowTop = root.rowOf(grid.currentIndex) * grid.cellHeight - grid.topMargin;
                const target = Math.max(-grid.topMargin, Math.min(rowTop - (rowTop > 0 ? 40 : 0), grid.contentHeight - grid.height + 20));
                scroll.to = Math.max(-grid.topMargin, target);
                scroll.restart();
            }
        }

        NumberAnimation {
            id: scroll

            target: grid
            property: "contentY"
            duration: 380
            easing.type: Easing.OutCubic
        }

        delegate: Item {
            id: cell

            required property int index
            readonly property var card: root.cards[index] ?? null
            readonly property bool on: root.active && TvState.zone === "content" && root.index === index && !root.menuOpen

            width: grid.cellWidth
            height: grid.cellHeight
            z: on ? 2 : 0

            // Mixed: where this one sits in its row (after the open one: moved along).
            readonly property int col: index % root.cols
            readonly property bool open: root.openIndex === index
            readonly property bool wide: root.wideCovers || (open && !!cell.card?.wideCover)
            // Where the tile starts along its row.
            readonly property real leftAt: {
                if (!root.flow)
                    return cell.col * grid.cellWidth;
                const p = root.flow.at[cell.index];
                return p ? p.x - (root.flow.slide[p.row] ?? 0) : 0;
            }
            // Mixed: moved to another row by the flow.
            property real shiftY: root.flow ? ((root.flow.at[cell.index]?.row ?? 0) - Math.floor(cell.index / root.cols)) * grid.cellHeight : 0

            Behavior on shiftY {
                Anim {
                    type: Anim.DefaultSpatial
                }
            }

            transform: Translate {
                y: cell.shiftY
            }
            readonly property real shift: cell.leftAt - cell.col * grid.cellWidth
            // Pushed (partly) past either end of the row: fades away.
            readonly property real edgeFade: root.mixedCovers ? Math.max(0, Math.min(1, (root.rowW - cell.leftAt) / root.posterW, (cell.leftAt + tile.width) / root.posterW)) : 1
            // Scrolled up out of sight, all but its name: the name goes too, rather than
            // a lone line of captions above the rows.
            property real captionShown: cell.y + root.tileH / 2 < grid.contentY ? 0 : 1

            Behavior on captionShown {
                NumberAnimation {
                    duration: 200
                }
            }

            Tile {
                id: tile

                x: cell.shift
                opacity: cell.edgeFade
                width: root.mixedCovers ? (cell.wide ? root.wideW : root.posterW) : cell.width - 28
                // (Decoded once at the open size: no reload while it grows.)
                sourceWidth: root.mixedCovers ? root.wideW : width
                focusScale: root.mixedCovers ? 1 : 1.1
                radius: root.mixedCovers ? 22 : (width >= 200 ? 24 : 20)
                height: root.tileH
                title: cell.card?.title ?? ""
                cover: (cell.wide ? cell.card?.wideCover : cell.card?.cover) ?? ""
                icon: cell.card && !(cell.wide ? cell.card.wideCover : cell.card.cover) ? (cell.card.mediaKind === "show" ? "tv" : "movie") : ""

                Behavior on opacity {
                    enabled: root.mixedCovers
                    NumberAnimation {
                        duration: 300
                    }
                }

                // The open tile and the ones it moves along glide together, no bounce,
                // so the gaps between them never close.
                Behavior on x {
                    enabled: root.mixedCovers
                    NumberAnimation {
                        duration: 420
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
                    }
                }

                Behavior on width {
                    enabled: root.mixedCovers
                    NumberAnimation {
                        duration: 420
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
                    }
                }
                badge: root.filter === "continue" || root.filter === "all" ? (cell.card?.badge ?? "") : ""
                progress: cell.card?.progress ?? 0
                focused: cell.on
                pixelScale: root.pixelScale
                onClicked: {
                    if (root.index === cell.index)
                        root.activate(cell.card);
                    root.index = cell.index;
                    TvState.zone = "content";
                }
                onHovered: {
                    root.index = cell.index;
                    TvState.zone = "content";
                }
            }

            Column {
                x: tile.x
                opacity: tile.opacity * cell.captionShown
                y: root.tileH + 12 + (cell.on && !root.mixedCovers ? 14 : 0)
                width: tile.width
                spacing: 2

                Behavior on y {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                TText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: cell.card?.title ?? ""
                    font.pixelSize: 19
                    font.weight: 500
                }

                TText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: {
                        const m = cell.card?.item;
                        if (!m)
                            return "";
                        if (m.kind === "show") {
                            const n = m.seasons?.length ?? 0;
                            return n === 1 ? qsTr("1 season") : qsTr("%1 seasons").arg(n);
                        }
                        return [m.year ? String(m.year) : "", Media.len(m.runtime)].filter(x => x).join(" · ");
                    }
                    font.pixelSize: 15
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                }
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

        TText {
            text: root.filter === "continue" ? qsTr("Nothing to pick up") : root.filter === "all" ? qsTr("Nothing to watch yet") : root.filter === "show" ? qsTr("No TV shows yet") : qsTr("No movies yet")
            font.pixelSize: 48
            font.weight: 700
        }

        TText {
            width: 960
            wrapMode: Text.Wrap
            lineHeight: 1.3
            text: root.filter === "continue" ? qsTr("Movies and shows you stop in the middle of show up here.") : root.filter === "all" ? qsTr("Press New and pick a TV show's folder or a movie. Seasons and episodes are worked out from the folders and file names, and you check everything before it's added.\n\nOr set TV shows and Movies folders in Settings: new videos there appear by themselves.") : root.filter === "show" ? qsTr("Press New → TV show and pick the show's folder. Seasons and episodes are worked out from the folders and file names, and you check everything before it's added.\n\nOr set a TV shows folder in Settings: new shows there appear by themselves.") : qsTr("Press New → Movie and pick a movie, or a folder of them. You check the matches before anything is added.\n\nOr set a Movies folder in Settings: new movies there appear by themselves.")
            font.pixelSize: 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
        }
    }

    // The focused item, beside the grid.
    Column {
        x: 1260
        width: 564
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 130
        spacing: 14
        opacity: root.focused !== null && !root.menuOpen ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Row {
            spacing: 10

            Chip {
                text: root.focused?.kind ?? ""
                accent: true
                fontSize: 14
            }

            Chip {
                text: root.focused?.sourceLabel ?? ""
                fontSize: 14
            }
        }

        TText {
            width: parent.width
            animate: true
            text: root.focused?.title ?? ""
            font.pixelSize: 48
            font.weight: 700
            font.letterSpacing: -1
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        TText {
            width: parent.width
            visible: text !== ""
            animate: true
            text: root.focused?.meta ?? ""
            font.pixelSize: 20
            color: Qt.alpha(Colours.palette.m3onSurface, 0.78)
        }

        TText {
            width: parent.width
            visible: text !== ""
            animate: true
            text: root.focused?.description ?? ""
            font.pixelSize: 19
            lineHeight: 1.4
            wrapMode: Text.Wrap
            maximumLineCount: 4
            elide: Text.ElideRight
            color: Qt.alpha(Colours.palette.m3onSurface, 0.82)
        }
    }

    // The New menu, dropping down from its button.
    Item {
        id: menuBox

        x: actions.x + actions.width - width
        y: actions.y + 54 + 12
        width: 440
        height: menuCol.implicitHeight + 24
        opacity: root.menuOpen ? 1 : 0
        visible: opacity > 0
        scale: root.menuOpen ? 1 : 0.92
        transformOrigin: Item.TopRight
        z: 20

        Behavior on opacity {
            Anim {
                type: Anim.FastEffects
            }
        }

        Behavior on scale {
            Anim {
                type: Anim.FastSpatial
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: 28
            color: Colours.palette.m3surfaceContainerHigh
        }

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
                        color: opt.on ? Colours.palette.m3secondaryContainer : (optArea.containsMouse ? Qt.alpha(Colours.palette.m3onSurface, 0.08) : "transparent")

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
                        color: opt.on ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.1)

                        Behavior on color {
                            CAnim {}
                        }

                        Symbol {
                            anchors.centerIn: parent
                            text: opt.modelData.icon
                            size: 28
                            color: opt.on ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        }
                    }

                    Column {
                        x: 84
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 100
                        spacing: 2

                        TText {
                            text: opt.modelData.label
                            font.pixelSize: 21
                            font.weight: 600
                            color: opt.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                        }

                        TText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: opt.modelData.sub
                            font.pixelSize: 16
                            color: Qt.alpha(opt.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface, 0.7)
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
