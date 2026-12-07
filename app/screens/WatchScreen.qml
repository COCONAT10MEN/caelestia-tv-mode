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
        { id: "show", icon: "live_tv", label: qsTr("TV shows"), count: Media.shows.length },
        { id: "movie", icon: "movie", label: qsTr("Movies"), count: Media.movies.length },
        { id: "continue", icon: "history", label: qsTr("Continue watching"), count: Media.continueItems.length }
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

    // "home": the details on top, one row of covers along the bottom. "grid": a grid of
    // covers beside the details (on the side picked in Settings).
    readonly property bool home: TvConfig.data.watchLayout === "home"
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
            if (root.focused)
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

    // Kinds (never mixed) and Continue watching
    Row {
        x: root.coversX
        // Like Home: up where Games has its filters, so the details fit under them.
        y: root.home ? 118 : 168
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

                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: text !== ""
                        text: chip.modelData.icon ?? ""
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

        x: root.coversX + root.coversW - width
        y: root.home ? 116 : 166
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

    CoverGrid {
        id: grid

        x: root.coversX - pad
        y: root.home ? 1080 - Math.max(96, TvState.bottomInset) - rowHeight - topMargin : 244
        width: root.home ? 1920 - x : root.coversW + 2 * pad + 28
        height: root.home ? rowHeight + topMargin : 1080 - y - Math.max(96, TvState.bottomInset)
        cards: root.cards
        index: root.index
        style: TvConfig.data.coverStyle ?? "portrait"
        single: root.home
        shown: root.active && TvState.zone === "content" && !root.menuOpen
        badges: root.filter === "continue" || root.filter === "all"
        pixelScale: root.pixelScale
        iconFor: c => c.mediaKind === "show" ? "tv" : "movie"
        subtitle: c => {
            const m = c?.item;
            if (!m)
                return "";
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

    // Home-like: the focused one's details above the row.
    Hero {
        x: 96
        // Its buttons end well above the row (a focused cover grows up toward them).
        y: Math.min(240, grid.y - 28 - height)
        width: 1000
        visible: root.home
        opacity: root.focused !== null && !root.menuOpen ? 1 : 0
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
        secondaryText: qsTr("Edit")
        onPrimary: root.activate(root.focused)
        onSecondary: if (root.focused) root.openEdit(root.focused)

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
    Details {
        x: root.detailsLeft ? 96 : 1920 - 96 - 600
        width: 600
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 130
        visible: !root.home && opacity > 0
        opacity: root.focused !== null && !root.menuOpen ? 1 : 0
        card: root.focused

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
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
