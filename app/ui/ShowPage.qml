import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.services
import qs.components

// A show (Show.dc.html): backdrop, hero (chips, title, details, description, Resume /
// + Add episodes / Remove), season tabs, and a row of 16:9 episode cards with their
// source, length and progress.
TvPage {
    id: root

    property var card: null
    readonly property var show: Media.shown(card) ?? root.fetched ?? card?.item ?? null
    // From an online source (SourcePlugins): the full show as it sent it, while it isn't
    // in your library; how that went.
    property var fetched: null
    property bool fetching: false
    property var fetchError: null
    property real staleAt: 0
    // Its entries: one, unless it's several shows combined.
    readonly property var sources: Media.sources(root.show)
    readonly property bool remote: root.sources.some(p => p.source === "plugin")
    // The one whose options (a language, say) are its buttons.
    readonly property var optioned: root.sources.find(p => p.options?.length) ?? root.show
    readonly property bool inLibrary: Media.viewOwn(root.show?.id ?? "") !== null
    readonly property var downloads: {
        const out = {};
        for (const [k, v] of Object.entries(SourcePlugins.downloads))
            if (root.sources.some(p => p.id === v.show))
                out[k] = v;
        return out;
    }
    readonly property var live: {
        const _ = History.items;
        return root.show ? Media.card(root.show) : root.card;
    }
    readonly property var seasons: show?.seasons ?? []
    // Each season's own portrait poster before its episodes (Settings → Season posters);
    // a season without one (a plugin's show, say) gets the show's, blurred, with its number.
    readonly property bool posterCol: TvConfig.data.seasonPosters && root.seasons.length > 0
    readonly property real posterW: Math.round(root.thumbH * 2 / 3)

    // How far you are through a season: watched episodes count whole, a started one
    // by how far in it is.
    function seasonDone(s: var): var {
        const _ = History.items;
        const eps = s?.episodes ?? [];
        let sum = 0, watched = 0;
        for (const e of eps) {
            if (History.get(e.id)?.watched === true) {
                sum += 1;
                watched++;
            } else {
                sum += History.progress(e.id);
            }
        }
        return { frac: eps.length ? sum / eps.length : 0, watched: watched, total: eps.length };
    }

    function art(p: string): string {
        return p ? (p.startsWith("/") ? "file://" + p : p) : "";
    }

    // A season's own name, unless it only repeats the show's.
    function seasonLabel(s: var): string {
        const n = (s?.name ?? "").trim();
        return n && n.toLowerCase() !== (root.show?.title ?? "").trim().toLowerCase() ? n : qsTr("Season %1").arg(s?.number ?? 1);
    }
    property int season: 0
    property int episode: 0
    // 0 buttons, 1 season tabs, 2 episodes
    property int zone: 2
    property int button: 0
    onButtonsChanged: if (root.button >= root.buttons.length) root.button = Math.max(0, root.buttons.length - 1)

    signal play(var playlist)
    signal addEpisodes(var show)
    signal edit(var show)
    // Edit, at its Match tab.
    signal fixMatch(var show)
    // Edit, at combining and separating.
    signal combine(var show)
    // The whole show, a season or picked episodes (DownloadPopup).
    signal openDownload(var show)
    // A menu out of one of the buttons (ButtonMenu): mark, { title, items, choose }.
    signal openMenu(string mark, var props)

    readonly property var eps: seasons[season]?.episodes ?? []
    // Settings: one season at a time behind tabs, or every season's row under the last.
    readonly property bool stacked: TvConfig.data.seasonLayout === "stacked" && seasons.length > 1
    // Episode cards; beside season posters they grow to the poster's height.
    readonly property real thumbW: root.posterCol ? 400 : 340
    readonly property real thumbH: root.posterCol ? 225 : 191
    readonly property real rowH: root.posterCol ? 400 : 350
    // Stacked: the page moves up to keep the focused season's row in view.
    // (Never past the last row sitting at the bottom.)
    property real scrollY: root.stacked && root.zone === 2 && root.season > 0 ? Math.max(0, Math.min(616 + root.season * root.rowH - 330, 616 + root.seasons.length * root.rowH - 1010)) : 0

    Behavior on scrollY {
        NumberAnimation {
            duration: 460
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }
    readonly property var buttons: {
        if (root.remote && !root.seasons.length)
            return root.fetchError ? [{ id: "retry", label: qsTr("Try again"), icon: "refresh", primary: true }] : [];
        const play = { id: "resume", label: live?.cta ?? qsTr("Play"), primary: true };
        // On another device: it's only played from here.
        if (root.show?.source === "device")
            return [play];
        if (root.remote) {
            // Nothing left to download: no button for it.
            const dl = Object.keys(root.downloads).length ? [{ id: "stop", label: qsTr("Stop downloads"), icon: "stop_circle" }] : Media.episodes(root.show).some(e => e.remote && !e.path) ? [{ id: "download", label: qsTr("Download"), icon: "download" }] : [];
            const opts = SourcePlugins.optionButtons(root.optioned.id, root.optioned.options);
            if (!root.inLibrary)
                return [play].concat(root.videoButtons, opts, [{ id: "addLib", label: qsTr("Add to library"), icon: "library_add" }], dl);
            return [play].concat(root.videoButtons, opts, dl, root.show.source === "plugin" ? [] : [{ id: "add", label: qsTr("Add episodes"), icon: "add" }], [{ id: "edit", label: qsTr("Edit"), icon: "edit" }]);
        }
        return [play].concat(root.videoButtons, [{ id: "add", label: qsTr("Add episodes"), icon: "add" }, { id: "edit", label: qsTr("Edit"), icon: "edit" }]);
    }
    // Its trailer and intro, if it has them (from its source, or yours in Edit).
    readonly property var videoButtons: [{ id: "trailer", label: qsTr("Trailer"), icon: "smart_display" }, { id: "intro", label: qsTr("Intro"), icon: "music_video" }].filter(b => Media.videoPlaylist(root.show, b.id, ""))
    // Under the buttons: what's going on with the source (loading, failures).
    readonly property string status: {
        const why = Link.why(root.live?.upNext?.on);
        if (why)
            return why;
        if (!root.remote)
            return "";
        if (root.fetching && !root.seasons.length)
            return qsTr("Getting the episodes from %1…").arg(SourcePlugins.name(root.show.plugin));
        if (root.fetchError)
            return root.fetchError.title + (root.fetchError.message ? " " + root.fetchError.message : "") + (root.staleAt ? " " + qsTr("Showing what was saved %1.").arg(Qt.formatDateTime(new Date(root.staleAt * 1000), "d MMM, hh:mm")) : "");
        if (SourcePlugins.lastError)
            return SourcePlugins.lastError;
        const d = Object.values(root.downloads);
        const failed = d.filter(x => x.error);
        if (failed.length)
            return (failed.length === 1 ? qsTr("A download failed: %1") : qsTr("%2 downloads failed: %1").arg(failed.length)).arg(failed[0].error.title + (failed[0].error.message ? " " + failed[0].error.message : ""));
        if (root.show?.suggest)
            return qsTr("This looks like season %1, “%2”. Open Edit to use its names and pictures.").arg(root.show.suggest.season).arg(root.show.suggest.name || root.show.suggest.title);
        // Downloads going show by the clock (top right), not here.
        return "";
    }

    function fetch(): void {
        root.fetching = true;
        root.fetchError = null;
        SourcePlugins.fetchItem(root.show.plugin, "show", root.show.remote, (entry, error, stale) => {
            root.fetching = false;
            root.fetchError = error;
            root.staleAt = stale;
            if (entry) {
                root.fetched = entry;
                SourcePlugins.probe(entry);
            }
        });
    }

    function sync(): void {
        for (const p of root.sources)
            SourcePlugins.sync(p.id);
    }

    function download(list: var): void {
        const todo = (list ?? []).filter(e => e.remote && !e.path);
        if (todo.length)
            SourcePlugins.download(root.show, todo);
    }

    // The season you're at has its own (a show combined into this one, say): that one.
    readonly property string seasonArt: seasons[season]?.backdrop || show?.backdrop || ""
    backdrop: seasonArt || show?.cover || ""
    readonly property bool softBackdrop: !seasonArt && !!show?.cover
    readonly property real reach: (96 + bigTitle.contentWidth) / 1920
    backLabel: qsTr("Back to Watch")
    hints: [
        { button: "accept", label: zone === 2 ? qsTr("Play") : qsTr("Select") }
    ].concat(root.remote && root.seasons.length && zone === 2 ? [{ button: "details", label: qsTr("Download episode") }] : root.remote && zone === 1 ? [{ button: "details", label: qsTr("Download season") }] : []).concat([{ button: "back", label: qsTr("Back") }])

    Component.onCompleted: {
        // From a source: in your library, brought up to date; otherwise fetched in full.
        if (root.remote && root.inLibrary)
            syncSoon.start();
        else if (root.remote)
            root.fetch();
        root.pickStart();
        root.zone = root.live?.lastPlayed > 0 ? 0 : 2;
    }

    // Once the page has finished growing: new episodes rebuild the rows, which would
    // make the opening skip.
    Timer {
        id: syncSoon

        interval: 700
        onTriggered: root.sync()
    }

    // Start on the episode that is up next: now, or once your history has loaded (a
    // fresh start), unless you've moved since.
    property bool startPicked: false
    function pickStart(): void {
        const up = root.live?.upNext;
        if (root.startPicked || !up)
            return;
        const si = root.seasons.findIndex(s => s.number === up.season);
        if (si < 0)
            return;
        root.startPicked = true;
        // On the buttons first: the row only jumps to a new place while it isn't focused.
        if (root.live?.lastPlayed > 0 && root.zone === 2)
            root.zone = 0;
        root.season = si;
        root.episode = Math.max(0, root.seasons[si].episodes.findIndex(e => e.id === up.id));
    }
    onLiveChanged: root.pickStart()

    function playEpisode(e: var, fromStart: bool): void {
        if (!root.show || !e)
            return;
        root.play(Media.playlistFor(root.show, Object.assign({ season: root.seasons[root.season].number }, e), fromStart));
    }

    // Everything you can do with the episode you're on: a menu out of its Options button.
    function episodeMenu(): void {
        const s = root.seasons[root.season], e = root.eps[root.episode];
        if (!e || e.on || root.show?.source === "device")
            return;
        const seen = id => History.get(id)?.watched === true, h = History.get(e.id);
        const flat = Media.episodes(root.show), before = flat.slice(0, flat.findIndex(x => x.id === e.id)).filter(x => !seen(x.id));
        const all = root.eps.every(x => seen(x.id)), of = x => Object.assign({ season: s.number }, x);
        const items = [];
        if (h && !h.watched && (h.position ?? 0) > 0)
            items.push({ id: "restart", icon: "restart_alt", label: qsTr("Play from the start") });
        items.push(seen(e.id) ? { id: "unseen", icon: "visibility_off", label: qsTr("Mark as not watched") } : { id: "seen", icon: "check", label: qsTr("Mark as watched") });
        if (before.length)
            items.push({ id: "upto", icon: "done_all", label: qsTr("Watched up to here"), sub: before.length === 1 ? qsTr("With the 1 episode before it") : qsTr("With the %1 episodes before it").arg(before.length) });
        items.push(all ? { id: "seasonUnseen", icon: "visibility_off", label: qsTr("Season not watched") } : { id: "seasonSeen", icon: "playlist_add_check", label: qsTr("Season watched") });
        if (e.remote && !e.path)
            items.push({ id: "get", icon: "download", label: qsTr("Download episode") });
        if (root.eps.some(x => x.remote && !x.path))
            items.push({ id: "getAll", icon: "download", label: qsTr("Download season") });
        root.openMenu("episode", {
            title: qsTr("EPISODE %1").arg(e.number),
            items: items,
            choose: pick => {
                if (pick === "restart")
                    root.playEpisode(e, true);
                else if (pick === "seen" || pick === "unseen")
                    History.mark([e.id], pick === "seen");
                else if (pick === "upto")
                    History.mark(before.map(x => x.id).concat([e.id]), true);
                else if (pick === "seasonSeen" || pick === "seasonUnseen")
                    History.mark(root.eps.map(x => x.id), pick === "seasonSeen");
                else if (pick === "get")
                    root.download([of(e)]);
                else if (pick === "getAll")
                    root.download(root.eps.map(of));
            }
        });
    }

    function run(id: string): void {
        if (id === "resume") {
            const up = root.live?.upNext ?? Media.episodes(root.show)[0];
            if (up)
                root.play(Media.playlistFor(root.show, up, !root.live?.upNext));
        } else if (id === "trailer" || id === "intro") {
            root.play(Media.videoPlaylist(root.show, id, root.seasons[root.season]?.part ?? ""));
        } else if (id === "add") {
            root.addEpisodes(root.show);
        } else if (id === "retry") {
            root.fetch();
        } else if (id === "addLib") {
            SourcePlugins.add(root.show, null);
        } else if (id === "download") {
            root.openDownload(root.show);
        } else if (id === "stop") {
            for (const p of root.sources)
                SourcePlugins.cancel(p.id);
        } else if (id.startsWith("opt:")) {
            // A language, a version ...: its episodes may differ, so they're asked for again.
            root.openMenu("action:" + id, SourcePlugins.optionMenu(root.optioned.id, root.optioned.options, id, () => {
                // The same choice for the shows combined with it.
                const o = id.slice(4), to = SourcePlugins.optionsFor(root.optioned.plugin, root.optioned.id)[o];
                for (const p of root.sources)
                    if (p.id !== root.optioned.id && p.options?.some(x => x.id === o && x.choices.some(c => c.id === to)))
                        SourcePlugins.setOption(p.id, o, to);
                if (root.inLibrary)
                    root.sync();
                else
                    root.fetch();
            }));
        } else if (id === "edit") {
            root.openMenu("action:edit", {
                items: (root.show.suggest ? [{ id: "suggest", icon: "lightbulb", label: qsTr("Use season %1's details").arg(root.show.suggest.season), sub: root.show.suggest.name || root.show.suggest.title }] : []).concat([
                    { id: "details", icon: "edit", label: qsTr("Edit details"), sub: qsTr("Name, pictures, episodes and skips") },
                    { id: "match", icon: "travel_explore", label: qsTr("Fix match"), sub: qsTr("Wrong show or season? Pick the right one") },
                    { id: "combine", icon: "merge", label: qsTr("Combine or separate"), sub: qsTr("Two shows as one, or a season on its own") },
                    { id: "remove", icon: "delete", label: root.remote ? qsTr("Remove from library") : qsTr("Remove show"), confirm: qsTr("Press again to remove"), danger: true }
                ]),
                choose: pick => {
                    if (pick === "details")
                        root.edit(root.show);
                    else if (pick === "match")
                        root.fixMatch(root.show);
                    else if (pick === "combine")
                        root.combine(root.show);
                    else if (pick === "suggest")
                        SourcePlugins.takeSuggestion(root.show.id, true);
                    else if (pick === "remove") {
                        Media.remove(root.show.id);
                        root.closed();
                    }
                }
            });
        }
    }

    function nav(a: string): bool {
        // You've moved: your place loading late no longer moves you.
        root.startPicked = true;
        switch (a) {
        case "up":
            if (root.stacked && root.zone === 2 && root.season > 0) {
                root.season--;
                root.episode = Math.min(root.episode, Math.max(0, root.eps.length - 1));
            } else
                root.zone = root.stacked && root.zone === 2 ? 0 : Math.max(0, root.zone - 1);
            return true;
        case "down":
            if (root.stacked && root.zone === 2) {
                if (root.season >= root.seasons.length - 1)
                    return true;
                root.season++;
                root.episode = Math.min(root.episode, Math.max(0, root.eps.length - 1));
            } else
                root.zone = root.stacked ? 2 : Math.min(2, root.zone + 1);
            return true;
        case "left":
            if (root.zone === 0)
                root.button = Math.max(0, root.button - 1);
            else if (root.zone === 1 && root.season > 0) {
                root.season--;
                root.episode = 0;
            } else if (root.zone === 2)
                root.episode = Math.max(0, root.episode - 1);
            return true;
        case "right":
            if (root.zone === 0)
                root.button = Math.min(root.buttons.length - 1, root.button + 1);
            else if (root.zone === 1 && root.season < root.seasons.length - 1) {
                root.season++;
                root.episode = 0;
            } else if (root.zone === 2)
                root.episode = Math.min(root.eps.length - 1, root.episode + 1);
            return true;
        case "accept":
            if (root.zone === 0)
                root.run(root.buttons[root.button].id);
            else if (root.zone === 1)
                root.zone = 2;
            else
                root.playEpisode(root.eps[root.episode], false);
            return true;
        case "x":
            if (root.zone === 2)
                root.playEpisode(root.eps[root.episode], true);
            return true;
        case "details":
            if (root.remote && root.zone === 2)
                root.download([Object.assign({ season: root.seasons[root.season].number }, root.eps[root.episode])]);
            else if (root.remote && root.zone === 1)
                root.download(root.eps.map(e => Object.assign({ season: root.seasons[root.season].number }, e)));
            return root.remote;
        case "options":
            if (root.zone === 2)
                root.episodeMenu();
            return true;
        case "prevTab":
            if (root.season > 0) {
                root.season--;
                root.episode = 0;
            }
            return true;
        case "nextTab":
            if (root.season < root.seasons.length - 1) {
                root.season++;
                root.episode = 0;
            }
            return true;
        }
        return false;
    }

    Column {
        x: 96
        y: 150 - root.scrollY
        width: 900
        spacing: 18
        opacity: 1 - Math.min(1, root.scrollY / 180)

        Row {
            spacing: 10

            Chip {
                text: qsTr("TV show")
                accent: true
                fontSize: 15
            }

            Chip {
                text: root.show ? root.live.sourceLabel : ""
                fontSize: 15
            }

            // Beside the badges: below the buttons it ran into the season tabs.
            Row {
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 6
                visible: root.status !== ""
                spacing: 12

                LoadingDots {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.fetching
                    scale: 0.6
                }

                TText {
                    anchors.verticalCenter: parent.verticalCenter
                    // shortcut: one line, a long error is cut off; the Downloads page has the full text of download failures.
                    width: 760
                    elide: Text.ElideRight
                    text: root.status
                    font.pixelSize: 19
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.78)
                }
            }
        }

        TText {
            id: bigTitle

            width: parent.width
            text: root.show?.title ?? ""
            font.pixelSize: 96
            font.weight: 700
            font.letterSpacing: -2.9
            lineHeight: 1
            wrapMode: Text.NoWrap
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 56
        }

        TText {
            text: root.live?.meta ?? ""
            font.pixelSize: 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
        }

        TText {
            width: 760
            visible: text !== ""
            text: root.show?.description ?? ""
            font.pixelSize: 22
            lineHeight: 1.45
            wrapMode: Text.Wrap
            // Gives up lines when the buttons take a second line, so the seasons stay put.
            maximumLineCount: Math.max(1, 3 - Math.ceil(Math.max(0, actionFlow.height - actionFlow.topPadding - 21 * 2.9 - 1) / 32))
            elide: Text.ElideRight
            color: Qt.alpha(Colours.palette.m3onSurface, 0.86)
        }

        // One line; a second when they don't all fit.
        Flow {
            id: actionFlow

            width: 1920 - 2 * 96
            spacing: 14
            topPadding: 6

            Repeater {
                model: root.buttons

                PillButton {
                    id: actionBtn

                    required property var modelData
                    required property int index

                    text: modelData.label
                    primary: modelData.primary ?? false
                    button: modelData.primary ? "accept" : ""
                    icon: modelData.icon ?? ""
                    fontSize: 21
                    focused: root.zone === 0 && root.button === index
                    // Its menu grows out of it.
                    Component.onCompleted: Morph.mark(modelData.id === "download" ? "download" : "action:" + modelData.id, actionBtn)
                    onClicked: {
                        root.zone = 0;
                        root.button = index;
                        root.run(modelData.id);
                    }
                }
            }
        }
    }

    // Season tabs
    Row {
        x: 96
        y: 616
        spacing: 10
        visible: !root.stacked
        // Under the Download menu: steps back so the menu reads.
        opacity: 1 - TvState.buttonMenu

        Repeater {
            model: root.seasons

            Rectangle {
                id: tab

                required property var modelData
                required property int index
                readonly property bool chosen: root.season === index

                width: tabText.implicitWidth + 52
                height: 50
                radius: 25
                color: chosen ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.1)

                Behavior on color {
                    CAnim {}
                }

                FocusRing {
                    anchors.fill: parent
                    radius: height / 2
                    shown: root.zone === 1 && tab.chosen
                }

                TText {
                    id: tabText

                    anchors.centerIn: parent
                    // The season's own name when it has one.
                    text: root.seasonLabel(tab.modelData)
                    font.pixelSize: 20
                    font.weight: 600
                    color: tab.chosen ? Colours.palette.m3surface : Colours.palette.m3onSurface
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.season = tab.index;
                        root.episode = 0;
                    }
                }
            }
        }
    }

    // Episodes: the chosen season's row, or (stacked) every season's row under its name.
    Repeater {
        model: root.stacked ? root.seasons.length : 1

        Item {
            id: block

            required property int index
            readonly property int si: root.stacked ? index : root.season
            readonly property var list: root.seasons[si]?.episodes ?? []

            y: (root.stacked ? 616 + index * root.rowH : 616 + 50 + 24) - root.scrollY
            width: 1920
            height: epList.y + epList.height
            // Rows that pass the top (under "Back") fade away.
            opacity: (1 - TvState.buttonMenu) * (y < 110 ? 0 : 1)
            // Rows you're not on step back: pictures go darker (see-through ones mixed with
            // the backdrop), words fainter.
            property real dim: root.stacked && root.zone === 2 && root.season !== index ? 1 : 0
            readonly property real wordDim: 1 - 0.4 * dim

            Behavior on dim {
                NumberAnimation {
                    duration: 240
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: 240
                }
            }

            TText {
                x: 96
                visible: root.stacked
                text: root.seasonLabel(root.seasons[block.si] ?? { number: block.si + 1 })
                font.pixelSize: 24
                font.weight: 700
                opacity: block.wordDim
            }

            // The season's poster, as tall as an episode's picture: a little stack of
            // cards (it's the whole season, not one more video) with how far you are.
            Item {
                id: seasonCard

                readonly property var season: root.seasons[block.si] ?? null
                readonly property var done: root.posterCol ? root.seasonDone(seasonCard.season) : ({ frac: 0, watched: 0, total: 0 })

                visible: root.posterCol
                x: 96
                // Level with the episode pictures.
                y: epList.y + epList.headroom
                width: root.posterW
                height: root.thumbH

                // (Same top and bottom as the poster: everything in the row lines up.)
                Rectangle {
                    x: 16
                    width: parent.width
                    height: parent.height
                    radius: 20
                    color: Qt.alpha(Colours.palette.m3primary, 0.22)
                }

                Rectangle {
                    x: 8
                    width: parent.width
                    height: parent.height
                    radius: 20
                    color: Qt.alpha(Colours.palette.m3primary, 0.42)
                }

                RectangularShadow {
                    anchors.fill: parent
                    radius: 20
                    offset.y: 8
                    blur: 24
                    color: Qt.rgba(0, 0, 0, 0.4)
                }

                ClippingRectangle {
                    anchors.fill: parent
                    radius: 20
                    color: "#1a1418"

                    // No poster of its own: the show's, soft and dark, with the season's number
                    // (as an episode without a picture).
                    Image {
                        anchors.fill: parent
                        visible: !seasonCard.season?.poster && status === Image.Ready
                        source: root.posterCol && !seasonCard.season?.poster ? root.art(root.show?.cover || root.show?.backdrop || "") : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 240
                        asynchronous: true
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            blurEnabled: true
                            blur: 1
                            blurMax: 40
                            brightness: -0.35
                        }
                    }

                    Column {
                        anchors.centerIn: parent
                        visible: !seasonCard.season?.poster
                        spacing: -6

                        TText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: qsTr("SEASON")
                            font.pixelSize: 15
                            font.weight: 700
                            font.letterSpacing: 2
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.55)
                        }

                        TText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: seasonCard.season?.number ?? ""
                            font.pixelSize: 96
                            font.weight: 700
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.45)
                        }
                    }

                    Image {
                        anchors.fill: parent
                        source: root.posterCol && seasonCard.season?.poster ? root.art(seasonCard.season.poster) : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: Math.ceil(root.posterW * root.pixelScale)
                        asynchronous: true
                        opacity: status === Image.Ready ? 1 : 0

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 220
                            }
                        }
                    }

                    // How much of the season you've watched (as on the library's tiles).
                    Rectangle {
                        anchors.fill: parent
                        visible: seasonCard.done.frac > 0
                        gradient: Gradient {
                            GradientStop {
                                position: 0.6
                                color: "transparent"
                            }
                            GradientStop {
                                position: 1
                                color: Qt.rgba(0, 0, 0, 0.4)
                            }
                        }
                    }

                    Rectangle {
                        visible: seasonCard.done.frac > 0
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 14
                        anchors.bottomMargin: 12
                        height: 5
                        radius: 3
                        color: Qt.rgba(1, 1, 1, 0.3)

                        Rectangle {
                            width: Math.max(parent.height, parent.width * Math.min(1, seasonCard.done.frac))
                            height: parent.height
                            radius: 3
                            color: "white"
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: Qt.rgba(0, 0, 0, 0.45 * block.dim)
                    }
                }

                // A fine edge, so a dark poster still shows where it starts and ends.
                Rectangle {
                    anchors.fill: parent
                    radius: 20
                    color: "transparent"
                    border.width: 1.5
                    border.color: Qt.alpha(Colours.palette.m3onSurface, 0.18)
                }

                Column {
                    y: root.thumbH + 14
                    width: root.posterW + 40
                    opacity: block.wordDim
                    spacing: 4

                    TText {
                        text: qsTr("SEASON %1").arg(seasonCard.season?.number ?? block.si + 1)
                        font.pixelSize: 15
                        font.weight: 600
                        font.letterSpacing: 1.2
                        color: Colours.palette.m3primary
                    }

                    TText {
                        text: seasonCard.done.watched >= seasonCard.done.total && seasonCard.done.total > 0 ? qsTr("All watched") : seasonCard.done.watched > 0 ? qsTr("%1 of %2 watched").arg(seasonCard.done.watched).arg(seasonCard.done.total) : seasonCard.done.total === 1 ? qsTr("1 episode") : qsTr("%1 episodes").arg(seasonCard.done.total)
                        font.pixelSize: 17
                        font.weight: 500
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
                    }

                    TText {
                        visible: epList.earlier > 0
                        text: epList.earlier === 1 ? qsTr("‹ 1 earlier episode") : qsTr("‹ %1 earlier episodes").arg(epList.earlier)
                        font.pixelSize: 15
                        font.weight: 600
                        color: Colours.palette.m3primary
                    }
                }

                // Earlier episodes are hidden under here: an arrow on the poster's edge.
                Rectangle {
                    x: parent.width + 16 - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 44
                    height: 44
                    radius: 22
                    color: Colours.palette.m3surfaceContainerHigh
                    border.width: 1.5
                    border.color: Qt.alpha(Colours.palette.m3onSurface, 0.18)
                    opacity: epList.earlier > 0 ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 200
                        }
                    }

                    Symbol {
                        anchors.centerIn: parent
                        text: "chevron_left"
                        size: 30
                        color: Colours.palette.m3onSurface
                        opacity: block.wordDim
                    }
                }
            }

            ListView {
                id: epList

                // Episodes scrolled away under the poster.
                readonly property int earlier: root.posterCol ? Math.max(0, Math.round((contentX - originX + leftMargin) / per)) : 0

                // Beside a poster the row starts after it (and scrolls under its edge).
                x: root.posterCol ? 96 + root.posterW + 16 + 28 - 40 : 0
                y: (root.stacked ? 48 : 0) - (root.posterCol ? 20 : 0)
                width: 1920 - x
                height: root.thumbH + 80 + 40 + (root.posterCol ? 20 : 0)
                orientation: ListView.Horizontal
                spacing: 28
                leftMargin: root.posterCol ? 40 : 96
                // Beside a poster the row moves a whole episode at a time, so the one next to
                // the poster is always whole. The margin takes up what's left over: with a plain
                // one the end of a season stopped between two episodes, leaving a hole there.
                readonly property real per: root.thumbW + 28
                readonly property int fit: Math.max(1, Math.floor((width - leftMargin - 96 + 28) / per))
                rightMargin: root.posterCol ? width - leftMargin - fit * per + 28 : 96
                // Beside a poster the row is clipped: room above for the focused one to grow.
                readonly property real headroom: root.posterCol ? 20 : 0
                clip: root.posterCol
                interactive: false
                currentIndex: 0
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: leftMargin
                preferredHighlightEnd: width - rightMargin
                highlightMoveDuration: 380
                model: block.list

                // Each row keeps its own place; it follows the focus only while focused.
                Connections {
                    target: root

                    // Set from outside the row (your place, once history has loaded on a
                    // fresh start): the row jumps there; moving along it glides instead.
                    function onEpisodeChanged(): void {
                        if (root.season !== block.si)
                            return;
                        epList.currentIndex = root.episode;
                        if (root.zone !== 2)
                            Qt.callLater(epList.place);
                    }

                    function onSeasonChanged(): void {
                        if (root.season !== block.si)
                            return;
                        epList.currentIndex = root.episode;
                        if (root.zone !== 2)
                            Qt.callLater(epList.place);
                    }
                }

                function place(): void {
                    if (currentIndex <= 0) {
                        contentX = originX - leftMargin; // (positionViewAtBeginning() ignores the margin)
                    } else if (root.posterCol) {
                        // Your episode first, right next to the poster (whole episodes from
                        // its edge: a part-hidden one there would leave a gap), unless the
                        // season ends before the row is full.
                        contentX = originX - leftMargin + Math.max(0, Math.min(currentIndex, count - fit)) * per;
                    } else {
                        positionViewAtIndex(currentIndex, ListView.Contain);
                    }
                }

                Component.onCompleted: {
                    if (root.season === block.si)
                        currentIndex = root.episode;
                    Qt.callLater(place);
                }
                // The poster turned on or off: the row starts in its new place.
                onLeftMarginChanged: Qt.callLater(place)
                // The episodes came in again (a source brought the show up to date as it
                // opened): a new list starts the row at the beginning, so back to your place.
                onModelChanged: {
                    if (root.season === block.si)
                        currentIndex = root.episode;
                    Qt.callLater(place);
                }

                delegate: Item {
                    id: ep

                    required property var modelData
                    required property int index
                    readonly property bool on: root.zone === 2 && root.season === block.si && root.episode === index
                    readonly property real progress: {
                        const _ = History.items;
                        return History.progress(modelData.id);
                    }
                    readonly property bool watched: {
                        const _ = History.items;
                        return History.get(modelData.id)?.watched === true;
                    }

                    width: root.thumbW
                    height: root.thumbH + 80 + epList.headroom
                    // Beside a poster: an episode slid partly under its edge fades away
                    // rather than leaving a sliver next to it.
                    opacity: root.posterCol && ep.x - epList.contentX < epList.leftMargin - 8 ? 0 : 1

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 200
                        }
                    }
                    z: on ? 2 : 0

                    Item {
                        id: thumbBox

                        y: epList.headroom
                        width: root.thumbW
                        height: root.thumbH
                        scale: ep.on ? 1.06 : 1
                        transformOrigin: Item.Bottom

                        Behavior on scale {
                            Anim {
                                type: Anim.FastSpatial
                            }
                        }

                        RectangularShadow {
                            anchors.fill: parent
                            radius: 20
                            offset.y: ep.on ? 20 : 8
                            blur: ep.on ? 44 : 24
                            color: Qt.rgba(0, 0, 0, ep.on ? 0.6 : 0.4)
                        }

                        ClippingRectangle {
                            anchors.fill: parent
                            radius: 20
                            color: "#1a1418"

                            // No picture of its own: the show's, soft and dark, with its number.
                            Image {
                                anchors.fill: parent
                                visible: !ep.modelData.thumb && status === Image.Ready
                                source: ep.modelData.thumb ? "" : (u => u ? (u.startsWith("/") ? "file://" + u : u) : "")(root.seasons[block.si]?.backdrop || root.show?.backdrop || root.show?.cover || "")
                                fillMode: Image.PreserveAspectCrop
                                sourceSize.width: 320
                                asynchronous: true
                                layer.enabled: visible
                                layer.effect: MultiEffect {
                                    blurEnabled: true
                                    blur: 1
                                    blurMax: 40
                                    brightness: -0.35
                                }
                            }

                            TText {
                                anchors.centerIn: parent
                                visible: !ep.modelData.thumb
                                text: ep.modelData.number
                                font.pixelSize: 72
                                font.weight: 700
                                color: Qt.alpha(Colours.palette.m3onSurface, 0.35)
                            }

                            Image {
                                anchors.fill: parent
                                source: ep.modelData.thumb ? (ep.modelData.thumb.startsWith("/") ? "file://" + ep.modelData.thumb : ep.modelData.thumb) : ""
                                fillMode: Image.PreserveAspectCrop
                                sourceSize.width: Math.ceil(root.thumbW * 1.06 * root.pixelScale)
                                asynchronous: true
                            }

                            Rectangle {
                                x: 12
                                y: 12
                                width: srcText.implicitWidth + 18
                                height: srcText.implicitHeight + 10
                                radius: height / 2
                                color: Qt.rgba(0, 0, 0, 0.5)

                                TText {
                                    id: srcText

                                    anchors.centerIn: parent
                                    text: {
                                        const d = root.downloads[ep.modelData.id];
                                        if (d)
                                            return d.error ? qsTr("FAILED") : d.paused ? qsTr("PAUSED") : d.waiting ? qsTr("WAITING") : d.progress > 0 ? "↓ " + Math.round(d.progress * 100) + "%" : qsTr("DOWNLOADING");
                                        if (ep.modelData.source === "device")
                                            return Link.where(ep.modelData.on).name.toUpperCase();
                                        if (ep.modelData.source === "plugin")
                                            return ep.modelData.path ? qsTr("DOWNLOADED") : qsTr("STREAM");
                                        return ep.modelData.source === "link" ? qsTr("STREAM") : qsTr("LOCAL");
                                    }
                                    font.pixelSize: 11
                                    font.weight: 700
                                    font.letterSpacing: 1.3
                                }
                            }

                            Rectangle {
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: 12
                                anchors.bottomMargin: 14
                                visible: lenText.text !== ""
                                width: lenText.implicitWidth + 18
                                height: lenText.implicitHeight + 8
                                radius: 8
                                color: Qt.rgba(0, 0, 0, 0.55)

                                TText {
                                    id: lenText

                                    anchors.centerIn: parent
                                    text: ep.watched ? "✓ " + Media.len(SourcePlugins.runtimeOf(ep.modelData)) : Media.len(SourcePlugins.runtimeOf(ep.modelData))
                                    font.pixelSize: 14
                                    font.weight: 600
                                }
                            }

                            // Watched so far: a flat, still line with round ends.
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: 14
                                height: 6
                                radius: 3
                                visible: ep.progress > 0
                                color: Qt.rgba(1, 1, 1, 0.3)

                                Rectangle {
                                    width: Math.max(parent.height, parent.width * ep.progress)
                                    height: parent.height
                                    radius: 3
                                    color: Colours.palette.m3primary
                                }
                            }

                            // (On a device that's away: dimmed too.)
                            Rectangle {
                                anchors.fill: parent
                                color: Qt.rgba(0, 0, 0, Math.max(0.45 * block.dim, ep.modelData.on && Link.where(ep.modelData.on).away ? 0.55 : 0))
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: -4
                            radius: 24
                            color: "transparent"
                            border.width: 4
                            border.color: Colours.palette.m3primary
                            opacity: ep.on ? 1 : 0

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: 160
                                }
                            }
                        }
                    }

                    Column {
                        y: epList.headroom + root.thumbH + 14
                        width: root.thumbW - (more.opacity > 0 ? more.width + 14 : 0)
                        opacity: block.wordDim
                        spacing: 4

                        TText {
                            text: qsTr("EPISODE %1").arg(ep.modelData.number)
                            font.pixelSize: 15
                            font.weight: 600
                            font.letterSpacing: 1.2
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                        }

                        TText {
                            width: parent.width
                            elide: Text.ElideRight
                            visible: TvConfig.data.episodeNames
                            text: ep.modelData.title
                            font.pixelSize: 21
                            font.weight: 600
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: if (TvConfig.data.hoverFocus) {
                            root.zone = 2;
                            root.season = block.si;
                            root.episode = ep.index;
                        }
                        onClicked: {
                            root.season = block.si;
                            root.playEpisode(ep.modelData, false);
                        }
                    }

                    // What else you can do with it (only by the one you're on).
                    PillButton {
                        id: more

                        // (The menu keeps the one it came out of.)
                        readonly property bool here: ep.on && !ep.modelData.on && root.show?.source !== "device"

                        anchors.right: parent.right
                        y: epList.headroom + root.thumbH + 18
                        text: qsTr("Options")
                        button: "options"
                        fontSize: 16
                        opacity: more.here ? 1 : 0
                        visible: opacity > 0
                        onHereChanged: if (more.here) Morph.mark("episode", more)
                        Component.onCompleted: if (more.here) Morph.mark("episode", more)
                        onClicked: root.episodeMenu()

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 160
                            }
                        }
                    }
                }
            }
        }
    }
}
