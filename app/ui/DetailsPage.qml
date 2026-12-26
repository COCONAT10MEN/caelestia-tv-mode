import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.components

// Details for a game: backdrop, cover, chips, title, details, description and its
// actions (Play / Install, the source's own action, Favorite).
TvPage {
    id: root

    property var card: null
    // The card as it is now: an edit made from here shows up straight away.
    readonly property var c: {
        const _ = [History.items, Overrides.items, Media.items];
        if (!root.card)
            return null;
        if (root.card.type === "media") {
            const m = Media.shown(root.card);
            return m ? Object.assign(Media.card(m), { type: "media" }) : root.card;
        }
        const g = Library.find(root.card.id);
        return g ? Shared.gameCard(g) : root.card;
    }
    readonly property var game: card?.item ?? null
    readonly property bool favorite: (TvConfig.data.favorites ?? []).indexOf(card?.id ?? "") >= 0

    signal play(var card)
    signal playFromStart(var card)
    signal secondary(var card)
    signal edit(var card)
    // Edit, at its Match tab.
    signal fixMatch(var card)
    // A movie from an online source: which resolution (DownloadPopup).
    signal openDownload(var movie)
    // A menu out of one of the buttons (ButtonMenu): mark, { title, items, choose }.
    signal openMenu(string mark, var props)

    readonly property bool isMedia: card?.type === "media"
    // The movie (as in your library when it's there).
    readonly property var movie: root.isMedia ? (Media.shown(card) ?? card?.item ?? null) : null
    readonly property bool inLibrary: root.isMedia && Media.viewOwn(card?.id ?? "") !== null
    // A plugin's movie in full (for its options), when it isn't in your library.
    property var fetched: null
    readonly property var full: root.inLibrary ? root.movie : root.fetched ?? root.movie
    readonly property var titleOptions: root.movie?.source === "plugin" ? ((root.inLibrary ? root.movie.options : root.fetched?.options) ?? []) : []

    function refreshMovie(): void {
        if (root.movie?.source !== "plugin")
            return;
        if (root.inLibrary)
            SourcePlugins.sync(root.movie.id);
        else
            SourcePlugins.fetchItem(root.movie.plugin, "movie", root.movie.remote, entry => {
                if (entry)
                    root.fetched = entry;
            });
    }

    Component.onCompleted: root.refreshMovie()
    // Downloading it, or why that or adding it failed.
    readonly property string status: {
        const why = root.isMedia ? Link.why(root.movie?.on) : "";
        if (why)
            return why;
        if (root.movie?.source !== "plugin")
            return "";
        const d = SourcePlugins.downloads[root.movie.id];
        if (d?.error)
            return qsTr("The download failed: %1").arg(d.error.title + (d.error.message ? " " + d.error.message : ""));
        if (d)
            return d.paused ? qsTr("Download paused") : d.waiting ? qsTr("Waiting to download…") : d.progress > 0 ? qsTr("Downloading… %1%").arg(Math.round(d.progress * 100)) : qsTr("Downloading…");
        return SourcePlugins.lastError;
    }
    readonly property bool isApp: card?.type === "app"

    backdrop: c ? (c.hero || c.cover || "") : ""
    readonly property bool softBackdrop: !!c && !c.hero && !!c.cover
    // (Beside the cover.)
    readonly property real reach: (96 + 300 + 64 + bigTitle.contentWidth) / 1920
    backLabel: qsTr("Back")

    readonly property bool watched: History.items[root.movie?.id ?? ""]?.watched === true
    readonly property var watchedAction: root.watched ? { id: "watched", label: qsTr("Not watched"), icon: "visibility_off" } : { id: "watched", label: qsTr("Watched"), icon: "check" }
    readonly property var actions: {
        const a = [{ id: "play", label: card?.cta ?? qsTr("Play"), primary: true, button: "accept" }];
        // On your wishlist: just its store page (its trailers and news are below).
        if (card?.type === "wish")
            return a;
        // Its trailer and intro, if it has them (from its source, or yours in Edit).
        const videos = root.isMedia ? [{ id: "trailer", label: qsTr("Trailer"), icon: "smart_display" }, { id: "intro", label: qsTr("Intro"), icon: "music_video" }].filter(b => Media.videoPlaylist(root.full, b.id, "")) : [];
        for (const v of videos)
            a.push(v);
        if (root.isMedia && root.movie?.source === "plugin") {
            // A movie from an online source.
            if ((card?.progress ?? 0) > 0)
                a.push({ id: "restart", label: qsTr("Start over"), icon: "restart_alt" });
            for (const o of SourcePlugins.optionButtons(root.movie.id, root.titleOptions))
                a.push(o);
            if (!root.inLibrary)
                a.push({ id: "addLib", label: qsTr("Add to library"), icon: "library_add" });
            if (!root.movie.path)
                a.push(SourcePlugins.downloads[root.movie.id] ? { id: "stop", label: qsTr("Stop download"), icon: "stop_circle" } : { id: "download", label: qsTr("Download"), icon: "download" });
            if (root.inLibrary) {
                a.push(root.watchedAction);
                a.push({ id: "edit", label: qsTr("Edit"), icon: "edit" });
            }
            return a;
        }
        if (root.isMedia) {
            if ((card?.progress ?? 0) > 0)
                a.push({ id: "restart", label: qsTr("Start over"), icon: "restart_alt" });
            // On another device: it's only played from here.
            if (root.movie?.source === "device")
                return a;
            a.push({ id: "favorite", label: root.favorite ? qsTr("Remove from favorites") : qsTr("Add to favorites"), icon: root.favorite ? "favorite" : "favorite_border" });
            a.push(root.watchedAction);
            a.push({ id: "edit", label: qsTr("Edit"), icon: "edit" });
            return a;
        }
        const upd = root.c?.update ?? null;
        if (upd && root.game?.source === "steam")
            a.push({ id: "update", label: upd.state === "required" ? qsTr("Update") : Library.updateLabel(root.c.item ?? root.c), icon: upd.state === "required" ? "download" : "downloading" });
        if (card?.secondary)
            a.push({ id: "secondary", label: card.secondary.label, button: "details" });
        a.push({ id: "favorite", label: root.favorite ? qsTr("Remove from favorites") : qsTr("Add to favorites"), icon: root.favorite ? "favorite" : "favorite_border" });
        if (game?.source === "steam")
            a.push({ id: "store", label: qsTr("Store page"), icon: "storefront" });
        a.push({ id: "edit", label: qsTr("Edit"), icon: "edit" });
        return a;
    }
    property int index: 0
    // A button that went away (added to your library, say) doesn't leave the focus nowhere.
    onActionsChanged: if (root.index >= root.actions.length) root.index = root.actions.length - 1

    // Steam games: below the buttons, their achievements, trailers, screenshots, news.
    readonly property int appid: (!root.isMedia && !root.isApp && root.game?.source === "steam") ? (root.game.appid ?? root.card?.appid ?? 0) : (root.card?.type === "wish" ? root.card.appid : 0)
    readonly property var steam: extras.info
    // "actions" (the buttons) or "extras" (the Steam rows below).
    property string zone: "actions"
    // Screenshots shown full screen, and a news post being read.
    property var images: []
    property int imageIndex: 0
    property var news: null
    // Where the Steam rows start (unscrolled): under the details, their first title
    // peeking in at the bottom.
    readonly property real extrasTop: Math.max(236 + top.height + 70, 1080 - 210)
    readonly property real scroll: root.zone === "extras" ? -(root.extrasTop + extras.focusY - 150) : 0

    readonly property var deckNames: ["", qsTr("Deck: unsupported"), qsTr("Deck: playable"), qsTr("Deck: verified")]
    readonly property string facts: {
        const s = root.steam, bits = [];
        if (!s)
            return "";
        if (s.store?.release)
            bits.push(qsTr("Released %1").arg(s.store.release));
        if ((s.store?.developers ?? []).length)
            bits.push(s.store.developers.join(", "));
        if (s.proton)
            bits.push(qsTr("Runs with %1").arg(s.proton.replace(/_/g, " ").replace(/^proton/i, "Proton")));
        return bits.join(" · ");
    }

    hints: root.images.length ? [
        { button: "left", label: qsTr("Previous") },
        { button: "right", label: qsTr("Next") },
        { button: "back", label: qsTr("Close") }
    ] : root.news ? [
        { button: "back", label: qsTr("Close") }
    ] : [
        { button: "accept", label: qsTr("Select") },
        { button: "back", label: qsTr("Back") }
    ]

    function run(id: string): void {
        if (id === "edit" && root.isMedia)
            root.openMenu("action:edit", {
                items: [
                    { id: "details", icon: "edit", label: qsTr("Edit details"), sub: qsTr("Name, pictures and skips") },
                    { id: "match", icon: "travel_explore", label: qsTr("Fix match"), sub: qsTr("Wrong movie? Pick the right one") },
                    { id: "remove", icon: "delete", label: qsTr("Remove from library"), confirm: qsTr("Press again to remove"), danger: true }
                ],
                choose: pick => {
                    if (pick === "details")
                        root.edit(root.card);
                    else if (pick === "match")
                        root.fixMatch(root.card);
                    else if (pick === "remove") {
                        Media.remove(root.card.id);
                        root.closed();
                    }
                }
            });
        else if (id === "edit")
            root.edit(root.card);
        else if (id === "watched")
            History.mark([root.movie.id], !root.watched);
        else if (id === "restart")
            root.playFromStart(root.card);
        else if (id === "trailer" || id === "intro")
            Player.play(Media.videoPlaylist(root.full, id, ""));
        else if (id === "play")
            root.play(root.card);
        else if (id.startsWith("opt:"))
            root.openMenu("action:" + id, SourcePlugins.optionMenu(root.movie.id, root.titleOptions, id, () => root.refreshMovie())); else if (id === "addLib")
            SourcePlugins.add(root.fetched ?? root.movie, null);
        else if (id === "download")
            root.openDownload(root.movie);
        else if (id === "stop")
            SourcePlugins.cancel(root.movie.id);
        else if (id === "secondary")
            root.secondary(root.card);
        else if (id === "favorite") {
            const f = (TvConfig.data.favorites ?? []).slice();
            const i = f.indexOf(root.card.id);
            if (i >= 0)
                f.splice(i, 1);
            else
                f.push(root.card.id);
            TvConfig.data.favorites = f;
            TvConfig.save();
        } else if (id === "update" && root.game)
            Launcher.openSteam(root.game, (root.c?.update?.state ?? "required") === "required" ? "game" : "downloads");
        else if (id === "store" && root.game)
            Launcher.launch(Object.assign({}, root.game, { id: root.game.id + ":store", title: "Steam", launch: ["xdg-open", "steam://store/" + root.game.appid] }), { loose: true });
    }

    function nav(a: string): bool {
        // Full-screen screenshots: left / right, B closes.
        if (root.images.length) {
            if (a === "left" || a === "right")
                root.imageIndex = (root.imageIndex + (a === "right" ? 1 : -1) + root.images.length) % root.images.length;
            else if (a === "back" || a === "accept")
                root.images = [];
            return true;
        }
        // A news post: up / down scroll it, B closes.
        if (root.news) {
            if (a === "up" || a === "down")
                reader.scrollBy(a === "down" ? 160 : -160);
            else if (a === "back")
                root.news = null;
            return true;
        }
        if (root.zone === "extras") {
            if (a === "back" || (!extras.nav(a) && a === "up"))
                root.zone = "actions";
            return true;
        }
        switch (a) {
        case "left":
            root.index = Math.max(0, root.index - 1);
            return true;
        case "right":
            root.index = Math.min(root.actions.length - 1, root.index + 1);
            return true;
        case "accept":
            root.run(root.actions[root.index].id);
            return true;
        case "details":
            if (root.card?.secondary)
                root.secondary(root.card);
            return true;
        case "down":
            if (extras.sections.length)
                root.zone = "extras";
            return true;
        case "up":
            return true;
        }
        return false;
    }

    // The page moves up to show the Steam row you're on.
    property real scrolled: scroll

    Behavior on scrolled {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    Row {
        id: top

        x: 96
        y: 236 + root.scrolled
        spacing: 64
        // Scrolled up for the Steam rows: it goes, rather than being cut at the top.
        opacity: root.zone === "extras" ? 0 : 1

        Behavior on opacity {
            NumberAnimation {
                duration: 220
            }
        }

        Tile {
            width: 300
            height: 450
            radius: 28
            title: root.c?.title ?? ""
            cover: root.c?.cover ?? ""
            icon: root.c?.icon ?? ""
            from: root.c?.from ?? null
            pixelScale: root.pixelScale
            anchors.top: parent.top
        }

        Column {
            width: 1000
            spacing: 18

            Row {
                spacing: 10

                Chip {
                    text: root.c?.kind ?? ""
                    accent: true
                }

                Chip {
                    text: root.c?.sourceLabel ?? ""
                }

                Chip {
                    visible: root.favorite
                    text: qsTr("Favorite")
                }

                Chip {
                    visible: (root.steam?.deck ?? 0) > 0
                    text: root.deckNames[root.steam?.deck ?? 0] ?? ""
                }

                Chip {
                    visible: (root.steam?.protondb ?? "") !== ""
                    text: qsTr("ProtonDB %1").arg(root.steam?.protondb ?? "")
                }

                Chip {
                    visible: (root.steam?.store?.metacritic ?? 0) > 0
                    text: qsTr("Metacritic %1").arg(root.steam?.store?.metacritic ?? 0)
                }
            }

            TText {
                id: bigTitle

                width: parent.width
                text: root.c?.title ?? ""
                font.pixelSize: 80
                font.weight: 700
                font.letterSpacing: -2.4
                wrapMode: Text.Wrap
                maximumLineCount: 2
                lineHeight: 1
            }

            TText {
                width: parent.width
                text: root.c?.meta ?? ""
                font.pixelSize: 22
                color: Qt.alpha(Colours.palette.m3onSurface, 0.78)
            }

            TText {
                width: parent.width
                visible: text !== ""
                text: root.facts
                font.pixelSize: 19
                elide: Text.ElideRight
                color: Qt.alpha(Colours.palette.m3onSurface, 0.62)
            }

            TText {
                width: 820
                visible: text !== ""
                text: root.c?.description ?? ""
                font.pixelSize: 22
                lineHeight: 1.45
                wrapMode: Text.Wrap
                // Gives up lines when the buttons take a second line.
                maximumLineCount: Math.max(2, 6 - Math.ceil(Math.max(0, actionFlow.height - 22 * 2.9 - 1) / 32))
                color: Qt.alpha(Colours.palette.m3onSurface, 0.86)
            }

            Item {
                width: 1
                height: 14
            }

            // One line; a second when they don't all fit (the column starts past the cover).
            Flow {
                id: actionFlow

                width: 1920 - 96 - (96 + 300 + 64)
                spacing: 16

                Repeater {
                    model: root.actions

                    PillButton {
                        id: actionBtn

                        required property var modelData
                        required property int index

                        text: modelData.label
                        primary: modelData.primary ?? false
                        button: modelData.button ?? ""
                        icon: modelData.icon ?? ""
                        focused: root.index === index
                        // Its menu grows out of it.
                        Component.onCompleted: Morph.mark(modelData.id === "download" ? "download" : "action:" + modelData.id, actionBtn)
                        onClicked: {
                            root.index = index;
                            root.run(modelData.id);
                        }
                    }
                }
            }

            TText {
                width: 820
                visible: text !== ""
                text: root.status
                wrapMode: Text.Wrap
                maximumLineCount: 2
                font.pixelSize: 19
                color: Qt.alpha(Colours.palette.m3onSurface, 0.78)
            }
        }
    }

    SteamExtras {
        id: extras

        y: root.extrasTop + root.scrolled
        width: parent.width
        appid: root.appid
        game: root.game
        fallbackArt: root.c?.hero || root.c?.cover || ""
        active: root.zone === "extras" && !root.images.length && !root.news
        pixelScale: root.pixelScale
        opacity: root.zone === "extras" ? 1 : 0.55
        onOpenAchievements: if (root.card?.secondary) root.secondary(root.card)
        onPlayTrailers: (list, i) => Player.play({
                trailer: true,
                items: list.map((m, k) => ({ id: "trailer:" + root.appid + ":" + k, title: m.title, subtitle: root.c?.title ?? "", source: m.url, subs: [], start: 0 })),
                index: i,
                art: root.c?.hero || ""
            })
        onViewImages: (list, i) => {
            root.images = list;
            root.imageIndex = i;
        }
        onReadNews: item => {
            root.news = item;
            reader.contentY = 0;
        }

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }
    }

    // A screenshot, full screen.
    Rectangle {
        anchors.fill: parent
        z: 20
        color: "#000000"
        opacity: root.images.length ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 220
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton)
                    root.images = [];
                else
                    root.nav(mouse.x < width / 2 ? "left" : "right");
            }
        }

        Image {
            anchors.fill: parent
            source: {
                const p = root.images[root.imageIndex] ?? "";
                return p.startsWith("/") ? "file://" + p : p;
            }
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            sourceSize.width: Math.ceil(1920 * root.pixelScale)
        }

        TText {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 40
            text: root.images.length > 1 ? (root.imageIndex + 1) + " / " + root.images.length : ""
            font.pixelSize: 20
            color: Qt.alpha("white", 0.8)
        }
    }

    // A news post or patch notes, to read.
    Rectangle {
        anchors.fill: parent
        z: 20
        color: Qt.alpha(Colours.palette.m3surface, 0.92)
        opacity: root.news ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 220
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: root.news = null
        }

        Flickable {
            id: reader

            function scrollBy(d: real): void {
                readerAnim.to = Math.max(0, Math.min(reader.contentHeight - reader.height, reader.contentY + d));
                readerAnim.restart();
            }

            x: (1920 - 1100) / 2 - 20
            y: 90
            width: 1100 + 40
            height: 1080 - 90 - 110
            clip: true
            contentHeight: readerCol.implicitHeight + 60
            boundsBehavior: Flickable.StopAtBounds

            NumberAnimation {
                id: readerAnim

                target: reader
                property: "contentY"
                duration: 260
                easing.type: Easing.OutCubic
            }

            Column {
                id: readerCol

                x: 20
                y: 20
                width: 1100
                spacing: 18

                ClippingRectangle {
                    visible: (root.news?.image ?? "") !== "" && newsImg.status === Image.Ready
                    width: parent.width
                    height: Math.min(460, width * (newsImg.implicitHeight / Math.max(1, newsImg.implicitWidth)))
                    radius: 28
                    color: "transparent"

                    Image {
                        id: newsImg

                        anchors.fill: parent
                        source: root.news?.image ?? ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: Math.ceil(1100 * root.pixelScale)
                    }
                }

                TText {
                    text: [root.news?.label ?? "", root.news ? extras.date(root.news.date) : ""].filter(x => x).join(" · ").toUpperCase()
                    font.pixelSize: 15
                    font.weight: 700
                    font.letterSpacing: 1.4
                    color: Colours.palette.m3primary
                }

                TText {
                    width: parent.width
                    text: root.news?.title ?? ""
                    font.pixelSize: 44
                    font.weight: 700
                    wrapMode: Text.Wrap
                }

                TText {
                    width: parent.width
                    text: root.news?.text ?? ""
                    font.pixelSize: 22
                    lineHeight: 1.45
                    wrapMode: Text.Wrap
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.88)
                }
            }
        }

        // More above or below: the text fades out at that edge instead of being cut.
        Rectangle {
            x: reader.x
            y: reader.y
            width: reader.width
            height: 70
            opacity: reader.contentY > 4 ? 1 : 0
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: Qt.alpha(Colours.palette.m3surface, 0.92)
                }
                GradientStop {
                    position: 1
                    color: Qt.alpha(Colours.palette.m3surface, 0)
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: 160
                }
            }
        }

        Rectangle {
            x: reader.x
            y: reader.y + reader.height - height
            width: reader.width
            height: 90
            opacity: reader.contentY + reader.height < reader.contentHeight - 4 ? 1 : 0
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: Qt.alpha(Colours.palette.m3surface, 0)
                }
                GradientStop {
                    position: 1
                    color: Qt.alpha(Colours.palette.m3surface, 0.92)
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: 160
                }
            }
        }
    }
}
