import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components

// Edit anything in TV mode, a tab for each part of it: details (every one says where it
// came from, and yours is kept when the source's change), artwork, which show or movie and
// season it's matched to, episodes, and its intro and credits skips. For a Steam /
// ATLauncher game or an app: its details and artwork, which only change TV mode (Steam,
// ATLauncher and the app itself are never touched). Also edits a find in the import
// review before it's added ("candidate").
TvPage {
    id: root

    // "media" | "game" | "app" | "candidate"
    property string mode: "media"
    // The library id (media / game / app), or the candidate itself.
    property string itemId: ""
    property var candidate: null
    property var done: null
    property string tab: "details"
    property int index: 0
    property bool tabsFocused: false
    property string editing: ""
    property string draft: ""
    property string confirm: ""
    property bool rebuilding: false
    // The row to start on.
    property string startAt: ""
    Component.onCompleted: if (startAt) index = Math.max(0, rows.findIndex(r => r.id === startAt))

    signal browseImage(var done)
    // A trailer or intro of your own.
    signal browseVideo(var done)
    // A show's or movie's cover / backdrop: online ones, the current one, or your own (ArtPage).
    signal pickArt(string field, var item, var done)
    // props for MatchPage
    signal changeMatch(var props, var done)
    signal openEpisodes(string showId)
    // The item was removed from the library: everything about it closes.
    signal removed

    readonly property bool typing: editing !== ""
    readonly property var media: mode === "media" ? Media.viewOwn(itemId) : null
    // What's edited: the show it's combined into, if it is.
    readonly property string mediaId: media?.id ?? itemId
    // Its entries: one, unless it's several shows combined.
    readonly property var sources: Media.sources(media)
    readonly property bool whole: sources.length === 1 && !media?.parts && sources[0].id === mediaId
    readonly property var game: mode === "game" ? Library.find(itemId) : null
    readonly property var app: null
    property var cand: candidate ? JSON.parse(JSON.stringify(candidate)) : null
    readonly property bool isShow: shown.kind === "show"
    readonly property bool online: media?.source === "plugin"
    readonly property bool busy: rebuilding || sources.some(p => SourcePlugins.looking.includes(p.id))

    // What's shown now (edits included).
    readonly property var shown: {
        if (mode === "media")
            return media ?? {};
        if (mode === "candidate")
            return cand ? Object.assign({}, cand, { cover: cand.coverFile || cand.cover, backdrop: cand.backdropFile || cand.backdrop || cand.frame, src: Object.assign({}, cand.src ?? {}, cand.coverFile ? { cover: cand.coverFrom || "you" } : {}, cand.backdropFile ? { backdrop: cand.backdropFrom || "you" } : {}) }) : {};
        const x = mode === "game" ? game : app;
        return x ? { title: x.title, description: x.description, cover: x.cover, backdrop: x.hero || x.header || "" } : {};
    }
    readonly property bool external: mode === "game" || mode === "app"
    readonly property string sourceName: mode === "app" ? qsTr("the app") : (game?.source === "steam" ? "Steam" : game?.source === "atlauncher" ? "ATLauncher" : qsTr("its launcher"))

    readonly property var tabs: {
        const t = [{ id: "details", label: qsTr("Details"), icon: "edit_note" }, { id: "artwork", label: qsTr("Artwork"), icon: "image" }];
        if (root.mode !== "media" || root.media?.source === "link")
            return t;
        t.push({ id: "match", label: qsTr("Match"), icon: "travel_explore" });
        if (root.isShow)
            t.push({ id: "episodes", label: qsTr("Episodes"), icon: "format_list_numbered" });
        return t.concat([{ id: "videos", label: qsTr("Videos"), icon: "smart_display" }, { id: "skips", label: qsTr("Skips"), icon: "fast_forward" }]);
    }
    readonly property int tabIndex: Math.max(0, tabs.findIndex(t => t.id === tab))
    function setTab(i: int): void {
        const n = root.tabs.length;
        root.tab = root.tabs[(i + n) % n].id;
        root.index = 0;
        root.confirm = "";
        Qt.callLater(() => list.contentY = list.originY - list.topMargin);
    }

    // ------------------------------------------------------------------ where it's from

    function mine(k: string): bool {
        return root.mode === "media" ? Media.isMine(root.media, k) : root.external ? Overrides.has(root.itemId) && Overrides.get(root.itemId)?.[k === "backdrop" ? "hero" : k] !== undefined : false;
    }
    // "TMDB", "WCO", "You" ... for a detail or a picture.
    function from(k: string): string {
        if (root.external)
            return root.mine(k) ? qsTr("You") : root.shown[k] ? root.sourceName : "";
        if (!root.shown[k] || k === "genres" && !root.shown[k].length)
            return "";
        const art = k === "cover" || k === "backdrop";
        const code = root.shown.src?.[k] || (root.mine(k) ? "you" : Sources.of(root.shown, art ? k : "details"));
        const n = Sources.name(code);
        return n.charAt(0).toUpperCase() + n.slice(1);
    }

    // ------------------------------------------------------------------ the rows of a tab

    readonly property var rows: {
        const r = [], m = root.media;
        const text = (id, label, value) => r.push({ id: id, kind: "text", label: label, value: value, from: root.from(id), mine: root.mine(id) });
        switch (root.tabs[root.tabIndex].id) {
        case "details":
            text("title", qsTr("Title"), root.shown.title ?? "");
            if (!root.external)
                text("year", qsTr("Year"), root.shown.year ? String(root.shown.year) : "");
            text("description", qsTr("Description"), root.shown.description ?? "");
            if (root.mode === "media")
                text("genres", qsTr("Genres"), (root.shown.genres ?? []).join(", "));
            if (root.external)
                r.push({ id: "reset", kind: "action", icon: "restart_alt", label: qsTr("Reset to %1's").arg(root.sourceName), sub: Overrides.has(root.itemId) ? qsTr("Undo every edit made here") : qsTr("Nothing edited yet") });
            if (root.mode === "media")
                r.push({ id: "remove", kind: "action", icon: "delete", danger: true, label: root.confirm === "remove" ? qsTr("Press again to remove") : root.isShow ? qsTr("Remove show from library") : qsTr("Remove movie from library"), sub: root.online ? qsTr("Still on %1; downloaded files stay where they are").arg(SourcePlugins.name(m.plugin)) : qsTr("The files stay where they are") });
            break;
        case "match": {
            // Combined: each of them has its own match.
            if (!root.whole) {
                for (const p of root.sources)
                    r.push({ id: "match", kind: "action", icon: "search", part: p.id, label: SourcePlugins.looking.includes(p.id) ? qsTr("Looking it up…") : qsTr("Fix match: %1").arg(p.title), sub: [p.year ? String(p.year) : "", p.seasons.length === 1 ? qsTr("1 season") : qsTr("%1 seasons").arg(p.seasons.length), p.source === "plugin" ? SourcePlugins.name(p.plugin) : qsTr("Local files")].filter(x => x).join(" · ") });
                break;
            }
            const on = root.matchedOn, one = m?.seasons?.length === 1 ? m.seasons[0] : null;
            if (m?.suggest)
                r.push({ id: "suggest", kind: "action", icon: "lightbulb", accent: true, label: root.busy ? qsTr("Getting season %1…").arg(m.suggest.season) : qsTr("This looks like season %1: “%2”%3").arg(m.suggest.season).arg(m.suggest.name || m.suggest.title).arg(m.suggest.year ? " (" + m.suggest.year + ")" : ""), sub: qsTr("Select to use that season's names, pictures and skip times") });
            r.push({ id: "match", kind: "action", icon: "search", label: root.busy && !m?.suggest ? qsTr("Looking it up…") : qsTr("Fix match"), sub: qsTr("Wrong show or movie? Write its name and pick the right one") });
            if (root.isShow && one && m.tmdb)
                r.push({ id: "season", kind: "action", icon: "layers", label: qsTr("Which season is it?"), sub: qsTr("Now season %1. Pick another if the names are from the wrong one").arg(one.tmdbSeason || one.number) });
            if (on)
                r.push({ id: "again", kind: "action", icon: "refresh", label: qsTr("Get the details again"), sub: qsTr("From the same match. What you edited stays") });
            if (root.online)
                r.push({ id: "info", kind: "action", icon: "swap_horiz", label: m.info === "lookup" ? qsTr("Use %1's own details").arg(SourcePlugins.name(m.plugin)) : qsTr("Look it up online"), sub: m.info === "lookup" ? qsTr("Instead of the match above") : qsTr("TMDB, AniList and TVmaze, like the shows and movies you add from folders") });
            break;
        }
        case "episodes":
            for (const s of m?.seasons ?? [])
                r.push({ id: "season:" + s.number, kind: "text", label: qsTr("Season %1").arg(s.number), value: s.name ?? "", empty: qsTr("No name of its own"), from: qsTr("%1 episodes").arg(s.episodes.length) + (s.name ? " · " + (s.named ? qsTr("You") : Sources.name(s.src?.name || Sources.of(m, "details"))) : ""), mine: !!s.named });
            // (A source's own episodes come back as it lists them, so they aren't moved here.)
            if (root.sources.some(p => p.source !== "plugin"))
                r.push({ id: "episodes", kind: "action", icon: "reorder", label: qsTr("Move, renumber, rename or remove episodes"), sub: qsTr("Episode by episode") });
            if (Media.shows.length > 1)
                r.push({ id: "combine", kind: "action", icon: "merge", label: qsTr("Combine with another show"), sub: qsTr("They become one, a season after another. You can separate them again") });
            if (Media.separable(m).length)
                r.push({ id: "separate", kind: "action", icon: "call_split", label: qsTr("Separate"), sub: m.parts ? qsTr("Make one of the shows combined here its own again") : qsTr("Make one of its seasons a show of its own") });
            break;
        case "videos":
            // Combined shows keep theirs apart (each season's own).
            for (const p of root.sources)
                for (const [k, label] of [["trailer", qsTr("Trailer")], ["intro", qsTr("Intro")]]) {
                    const own = Media.isMine(p, k), of = root.whole ? "" : ": " + p.title;
                    r.push({ id: k, part: p.id, kind: "text", label: label + of, value: p[k] ?? "", empty: qsTr("None. Type a link, or choose a file below"), from: own ? qsTr("You") : p[k] ? SourcePlugins.name(p.plugin) : "", mine: own });
                    r.push({ id: "file:" + k, part: p.id, kind: "action", icon: "video_file", label: k === "intro" ? qsTr("Choose an intro file") : qsTr("Choose a trailer file"), sub: qsTr("A video on this PC") + (of ? " · " + p.title : "") });
                }
            break;
        case "skips": {
            const p = PlayerPrefs.data.shows?.[root.mediaId] ?? {};
            const what = root.isShow ? qsTr("for this show") : qsTr("for this movie");
            const value = (mode, own) => mode === "off" ? qsTr("Off") : mode === "custom" ? qsTr("Your own: %1").arg(Music.time(own)) : qsTr("Synced");
            const sub = mode => mode === "off" ? qsTr("No skip button") : mode === "custom" ? qsTr("Measured by you, in the player's Settings") : qsTr("Where TV mode finds it");
            const im = p.introMode ?? (p.introSkip > 0 ? "custom" : "auto"), om = p.outroMode ?? (p.outroAt > 0 ? "custom" : "auto");
            r.push({ id: "introMode", kind: "choice", label: qsTr("Intro skip %1").arg(what), value: value(im, p.introSkip ?? 0), sub: sub(im), now: im, own: p.introSkip > 0 });
            r.push({ id: "outroMode", kind: "choice", label: qsTr("Credits skip %1").arg(what), value: value(om, p.outroLen ?? 0), sub: sub(om), now: om, own: p.outroAt > 0 });
            const left = Skips.left(root.mediaId), left0 = root.note?.none;
            r.push({ id: "findSkips", kind: "action", icon: "radar", label: left ? qsTr("Looking… %1 to go").arg(left) : left0 ? root.isShow ? qsTr("Look for all of them now") : qsTr("Look for them now") : qsTr("Look for them again"), sub: root.isShow ? qsTr("Asks IntroDB, TheIntroDB, SkipDB and AniSkip about every episode") : qsTr("Asks IntroDB, TheIntroDB and SkipDB") });
            break;
        }
        }
        return r;
    }
    readonly property var current: rows[index] ?? null

    readonly property string matchedOn: media?.tmdb ? "TMDB" : media?.ids?.anilist ? "AniList" : media?.ids?.tvmaze ? "TVmaze" : ""

    // What's said over the rows: what it's matched to, what was found.
    readonly property var note: {
        const m = root.media;
        switch (root.tabs[root.tabIndex].id) {
        case "videos":
            return { title: qsTr("A trailer and an intro, if you like"), sub: qsTr("They get their own buttons beside Play. A link can be a video, or a page like YouTube's (that needs yt-dlp installed).") + (root.online ? " " + qsTr("%1 can send its own too.").arg(SourcePlugins.name(m.plugin)) : "") };
        case "match": {
            if (SourcePlugins.lastError)
                return { title: SourcePlugins.lastError, sub: "" };
            const one = m?.seasons?.length === 1 ? m.seasons[0] : null;
            const lines = root.isShow ? Sources.showLines(m).map(l => l.label + ": " + l.value) : [];
            return { title: root.matchedOn ? (one?.tmdbSeason ? qsTr("Matched on %1, season %2").arg(root.matchedOn).arg(one.tmdbSeason) : qsTr("Matched on %1").arg(root.matchedOn)) : root.online ? qsTr("Not matched: details from %1").arg(SourcePlugins.name(m.plugin)) : qsTr("Not matched: from the file names"), sub: lines.join("\n") };
        }
        case "skips": {
            const vids = root.isShow ? Media.episodes(m) : [m];
            const by = {};
            const count = kind => vids.filter(v => {
                const c = Skips.best(v?.id ?? "", kind);
                for (const b of c?.by ?? [])
                    by[b] = (by[b] ?? 0) + 1;
                return !!c;
            }).length;
            const i = count("intro"), o = count("outro");
            return { none: !i && !o, title: !i && !o ? qsTr("Nothing found yet") : root.isShow ? qsTr("Found so far: intros for %1 and credits for %2 of %3 episodes").arg(i).arg(o).arg(vids.length) : qsTr("Found so far: %1").arg([i ? qsTr("intro") : "", o ? qsTr("credits") : ""].filter(x => x).join(", ")), sub: Object.keys(by).length ? qsTr("From %1").arg(Object.keys(by).sort((a, b) => by[b] - by[a]).map(k => Sources.name(k)).join(", ")) : root.isShow ? qsTr("Each episode is looked up when you play it, or all of them now") : qsTr("Looked up when you play it, or now") };
        }
        }
        return null;
    }

    // The pictures of the Artwork tab: cover, backdrop, then each season's poster and backdrop.
    readonly property var arts: {
        const a = [{ id: "cover", label: qsTr("Cover"), value: root.shown.cover ?? "" }, { id: "backdrop", label: qsTr("Backdrop"), value: root.shown.backdrop ?? "" }];
        if (root.mode === "media" && root.isShow)
            for (const s of root.media?.seasons ?? []) {
                const part = s.part ? Media.find(s.part) : root.media, from = k => s.src?.[k] || Sources.of(part, k === "poster" ? "details" : k);
                a.push({ id: "poster:" + s.number, field: "poster", season: s, value: s.poster ?? "", mine: !!s.postered, from: s.poster ? from("poster") : "" });
                a.push({ id: "backdrop:" + s.number, field: "backdrop", season: s, value: s.backdrop ?? "", mine: !!s.backdropped, from: s.backdrop ? from("backdrop") : "" });
            }
        return a;
    }
    readonly property bool artTab: tabs[tabIndex].id === "artwork"
    readonly property var art: artTab ? arts[index] ?? null : null
    readonly property bool canUndo: art ? (art.season ? art.mine : mine(art.id)) : !!current?.mine

    backdrop: root.shown.backdrop ?? ""
    backLabel: qsTr("Done")
    hints: root.editing ? [
        { button: "accept", label: qsTr("Type") },
        { button: "x", label: qsTr("Delete") },
        { button: "options", label: qsTr("Save") },
        { button: "back", label: qsTr("Cancel") }
    ] : [
        { button: "accept", label: root.art ? qsTr("Choose picture") : root.current?.kind === "text" ? qsTr("Edit") : qsTr("Select") },
        { button: "x", label: root.tabsFocused ? "" : root.current?.id === "suggest" ? qsTr("No, it's right") : root.canUndo ? qsTr("Undo my edit") : "" },
        { button: "back", label: qsTr("Done") }
    ].filter(h => h.label)

    function img(p: string): string {
        return p ? (p.startsWith("/") ? "file://" + p : p) : "";
    }

    // Your edit of one detail or picture (null: back to the source's).
    // part: the one of the combined shows it's for.
    function set(k: string, value: var, from: string, part: var): void {
        if (root.mode === "media") {
            Media.edit(part ?? root.mediaId, k, value, from ?? "");
        } else if (root.mode === "candidate") {
            const c = Object.assign({}, root.cand, { edited: true });
            if (k === "cover" || k === "backdrop") {
                c[k + "File"] = value;
                c[k + "From"] = from;
                if (!value)
                    delete c[k + "File"];
            } else if (value !== null) {
                c[k] = value;
            }
            root.cand = c;
        } else {
            Overrides.set(root.itemId, { [k === "backdrop" ? "hero" : k]: value ?? "" });
        }
    }

    function undo(): void {
        const a = root.art, n = (a?.season?.number ?? Number(root.current?.id.split(":")[1]));
        if (!root.canUndo)
            return;
        if (a?.season || root.current?.id?.startsWith("season:") && !a) {
            const s = root.media.seasons.find(x => x.number === n);
            if (a)
                Media.seasonArt(root.mediaId, n, a.field, null, "");
            else
                Media.editSeason(root.mediaId, n, { name: s.origName ?? "", named: false });
        } else {
            root.set(a ? a.id : root.current.id, null, "", root.current?.part);
        }
    }

    function startEdit(id: string): void {
        root.draft = root.current?.value ?? "";
        keyboard.text = root.draft;
        keyboard.row = id === "year" ? 0 : 1;
        keyboard.col = 0;
        root.editing = id;
    }

    function finishEdit(save: bool): void {
        const id = root.editing, v = root.draft.trim();
        if (save && v !== (root.current?.value ?? "")) {
            if (id === "year")
                root.set("year", parseInt(v) || 0);
            else if (id === "genres")
                root.set("genres", v.split(",").map(x => x.trim()).filter(x => x));
            else if (id.startsWith("season:")) {
                const n = Number(id.split(":")[1]), s = root.media.seasons.find(x => x.number === n);
                Media.editSeason(root.mediaId, n, Object.assign({ name: v, named: true }, s.named ? {} : { origName: s.name ?? "" }));
            } else if (id === "trailer" || id === "intro")
                // ("youtube.com/..." typed without its https://)
                root.set(id, !v || /^(\/|\w+:\/\/)/.test(v) ? v : "https://" + v, "you", root.current.part);
            else if (id !== "title" || v !== "")
                root.set(id, v);
        }
        root.editing = "";
    }

    function typeText(t: string): void {
        keyboard.type(t);
    }

    function pick(a: var): void {
        if (!a)
            return;
        if (a.season) {
            const s = a.season;
            const poster = a.field === "poster";
            const like = Object.assign({}, s.part ? Media.find(s.part) : root.media, { artSeason: s.tmdbSeason || s.number }, poster ? { cover: a.value } : { backdrop: a.value }, { src: poster ? { cover: a.from } : { backdrop: a.from } });
            root.pickArt(poster ? "cover" : "backdrop", like, (p, from) => {
                if (p)
                    Media.seasonArt(root.mediaId, s.number, a.field, p, from);
            });
        } else if (root.external) {
            root.browseImage(p => {
                if (p)
                    root.set(a.id, p, "you");
            });
        } else {
            root.pickArt(a.id, root.shown, (p, from) => {
                if (p)
                    root.set(a.id, p, from);
            });
        }
    }

    // A new match, from MatchPage or a suggestion (null: the file names / the source's own).
    function rematch(pick: var, m: var): void {
        if (m.source === "plugin") {
            SourcePlugins.setInfo(m.id, pick ? "lookup" : "source", false, pick, null);
            return;
        }
        root.rebuilding = true;
        Importer.rebuild(m, pick, () => {
            if (root)
                root.rebuilding = false;
        });
    }

    function focusRow(id: string): void {
        Qt.callLater(() => root.index = Math.max(0, root.rows.findIndex(r => r.id === id)));
    }

    // The likeliest ones first: the same show on TMDB, then names that start alike.
    function combine(): void {
        const m = root.media, word = t => (t ?? "").toLowerCase().split(/[^\p{L}\p{N}]+/u).filter(x => x && !["the", "a", "an"].includes(x))[0] ?? "";
        const near = x => m.tmdb && x.tmdb === m.tmdb ? 0 : word(x.title) === word(m.title) ? 1 : 2;
        const list = Media.shows.filter(x => x.id !== m.id && x.source !== "device").sort((a, b) => near(a) - near(b) || a.title.localeCompare(b.title));
        root.changeMatch({ choices: list.map(x => ({ id: x.id, title: x.title, sub: [x.year ? String(x.year) : "", x.seasons.length === 1 ? qsTr("1 season") : qsTr("%1 seasons").arg(x.seasons.length)].filter(t => t).join(" · "), poster: x.cover, overview: x.description ?? "" })), heading: qsTr("Combine %1 with…").arg(m.title), explain: qsTr("They become one show in Watch, a season after another. Where you stopped stays, and you can separate them again.") }, x => {
            const id = Media.combine(m.id, x.id);
            // Seasons known by the wrong one's names (two of the same show, both "season 1") are looked up.
            root.focusRow("combine");
            const all = Media.sources(Media.view(id));
            for (const p of all)
                if (all.some(q => q !== p && q.tmdb && q.tmdb === p.tmdb) && p.source === "plugin" && p.info === "lookup" && p.seasons.length === 1 && !p.seasons[0].tmdbSeason && !p.pick)
                    SourcePlugins.setInfo(p.id, "lookup", false, p.suggest?.pick ?? null, null);
        });
    }

    function cycleSkip(r: var, d: int): void {
        const modes = ["off", "auto"].concat(r.own ? ["custom"] : []);
        PlayerPrefs.setShow(root.mediaId, { [r.id]: modes[(modes.indexOf(r.now) + d + modes.length) % modes.length] });
    }

    function run(r: var): void {
        if (!r)
            return;
        const was = root.confirm, m = r.part ? Media.find(r.part) : root.media;
        root.confirm = "";
        if (r.kind === "text") {
            root.startEdit(r.id);
        } else if (r.kind === "choice") {
            root.cycleSkip(r, 1);
        } else if (r.id === "suggest") {
            SourcePlugins.takeSuggestion(root.mediaId, true);
        } else if ((r.id === "match" || r.id === "season") && !root.busy) {
            const one = m.seasons?.length === 1 ? m.seasons[0] : null;
            const online = m.source === "plugin" ? { keepLabel: qsTr("Use %1's own").arg(SourcePlugins.name(m.plugin)), keepSub: qsTr("The details it came with") } : {};
            root.changeMatch(Object.assign({ kind: m.kind, query: m.title, year: r.id === "match" ? 0 : m.year ?? 0, currentId: m.tmdb ?? 0, askSeason: !!one, currentSeason: one ? one.tmdbSeason || one.number : 0, seasonsOf: r.id === "season" ? m.tmdb : 0 }, online), pick => root.rematch(pick, m));
        } else if (r.id === "again" && !root.busy) {
            const ids = m.ids ?? {};
            const one = m.seasons?.length === 1 ? m.seasons[0] : null;
            root.rematch(m.pick ?? (m.tmdb ? { source: "tmdb", id: m.tmdb, season: one ? one.tmdbSeason || one.number : 0 } : ids.anilist ? { source: "anilist", id: ids.anilist } : { source: "tvmaze", id: ids.tvmaze }), m);
        } else if (r.id === "info" && !root.busy) {
            SourcePlugins.setInfo(m.id, m.info === "lookup" ? "source" : "lookup", false, null, null);
        } else if (r.id.startsWith("file:")) {
            root.browseVideo(p => {
                if (p)
                    root.set(r.id.slice(5), p, "you", r.part);
            });
        } else if (r.id === "episodes") {
            root.openEpisodes(root.mediaId);
        } else if (r.id === "combine") {
            root.combine();
        } else if (r.id === "separate") {
            root.changeMatch({ choices: Media.separable(m), heading: qsTr("What should stand on its own?"), explain: qsTr("It becomes its own show in Watch. Where you stopped stays, and you can combine it again.") }, what => {
                Media.separate(m.id, what);
                root.focusRow("combine");
            });
        } else if (r.id === "findSkips") {
            Skips.findAll(m);
        } else if (r.id === "reset") {
            Overrides.reset(root.itemId);
        } else if (r.id === "remove") {
            if (was === "remove") {
                Media.remove(root.mediaId);
                root.removed();
            } else {
                root.confirm = "remove";
            }
        }
    }

    function nav(a: string): bool {
        if (root.editing) {
            if (a === "back") {
                root.finishEdit(false);
                return true;
            }
            if (a === "options") {
                root.finishEdit(true);
                return true;
            }
            keyboard.nav(a);
            return true;
        }
        const d = a === "right" || a === "down" || a === "nextTab" || a === "nextPage" ? 1 : -1;
        switch (a) {
        case "prevPage":
        case "nextPage":
        case "prevTab":
        case "nextTab":
            root.setTab(root.tabIndex + d);
            return true;
        }
        if (root.tabsFocused) {
            if (a === "left" || a === "right")
                root.setTab(root.tabIndex + d);
            else if (a === "down" || a === "accept")
                root.tabsFocused = false;
            return a !== "back";
        }
        root.confirm = a === "accept" ? root.confirm : "";
        switch (a) {
        case "up":
        case "down":
            if (root.artTab) {
                // Cover and backdrop on top, the season posters under them.
                if (d > 0 && root.index < 2 && root.arts.length > 2)
                    root.index = 2;
                else if (d < 0 && root.index >= 2)
                    root.index = 0;
                else if (d < 0)
                    root.tabsFocused = true;
            } else if (d < 0 && root.index === 0) {
                root.tabsFocused = true;
            } else {
                root.index = Math.max(0, Math.min(root.rows.length - 1, root.index + d));
            }
            return true;
        case "left":
        case "right":
            if (root.artTab) {
                const [lo, hi] = root.index < 2 ? [0, 1] : [2, root.arts.length - 1];
                root.index = Math.max(lo, Math.min(hi, root.index + d));
            } else if (root.current?.kind === "choice") {
                root.cycleSkip(root.current, d);
            }
            return true;
        case "accept":
            if (root.artTab)
                root.pick(root.art);
            else
                root.run(root.current);
            return true;
        case "x":
            if (root.current?.id === "suggest" && !root.artTab)
                SourcePlugins.takeSuggestion(root.mediaId, false);
            else
                root.undo();
            return true;
        }
        return false;
    }

    // Rows come and go (a suggestion taken, a season merged): stay on one that's there.
    onRowsChanged: if (!artTab && index >= rows.length) index = Math.max(0, rows.length - 1)

    // A find being checked before import: hand the edits back when leaving.
    Component.onDestruction: if (root.mode === "candidate" && root.done) root.done(root.cand?.edited ? root.cand : null)

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.6)
    }

    // How it looks now.
    Column {
        x: 96
        y: 128
        width: 560
        spacing: 26

        TText {
            width: parent.width
            text: qsTr("Edit")
            font.pixelSize: 56
            font.weight: 700
            font.letterSpacing: -1.2
        }

        Item {
            width: parent.width
            height: 420

            ClippingRectangle {
                width: 560
                height: 315
                radius: 26
                color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                Image {
                    anchors.fill: parent
                    source: root.img(root.shown.backdrop ?? "")
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: Math.ceil(560 * root.pixelScale)
                    asynchronous: true
                }
            }

            ClippingRectangle {
                x: 24
                y: 194
                width: 150
                height: 225
                radius: 18
                color: Colours.palette.m3surfaceContainerHigh

                Image {
                    anchors.fill: parent
                    source: root.img(root.shown.cover ?? "")
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.height: Math.ceil(225 * root.pixelScale)
                    asynchronous: true
                }

                Symbol {
                    anchors.centerIn: parent
                    visible: !root.shown.cover
                    text: "image_not_supported"
                    size: 40
                    opacity: 0.6
                }
            }

            TText {
                x: 196
                y: 331
                width: 364
                text: root.shown.title ?? ""
                font.pixelSize: 26
                font.weight: 700
                lineHeight: 1.1
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }

        TText {
            width: parent.width
            visible: text !== ""
            text: root.external ? "" : [root.shown.year ? String(root.shown.year) : "", root.isShow ? ((root.shown.seasons ?? []).length === 1 ? qsTr("1 season") : qsTr("%1 seasons").arg((root.shown.seasons ?? []).length)) : ""].concat(root.shown.genres ?? []).filter(x => x).join(" · ")
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            font.pixelSize: 19
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
        }

        TText {
            width: parent.width
            visible: text !== ""
            text: root.shown.description ?? ""
            wrapMode: Text.Wrap
            maximumLineCount: root.external ? 4 : 6
            elide: Text.ElideRight
            font.pixelSize: 18
            lineHeight: 1.35
            color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
        }

        // Only TV mode changes
        TText {
            visible: root.external
            width: parent.width
            wrapMode: Text.Wrap
            text: qsTr("These edits only change how TV mode shows it. %1 isn't changed.").arg(root.sourceName.charAt(0).toUpperCase() + root.sourceName.slice(1))
            font.pixelSize: 18
            lineHeight: 1.3
        }
    }

    PageTabs {
        x: panel.x + (panel.width - width) / 2
        y: 132
        tabs: root.tabs
        current: root.tabIndex
        focused: root.tabsFocused
        onStep: d => root.setTab(root.tabIndex + d)
        onPicked: i => {
            root.tabsFocused = false;
            root.setTab(i);
        }
    }

    Item {
        id: panel

        x: 760
        y: 216
        width: 1064
        height: 1080 - y - 100

        // A tab's rows, or its pictures: a quick fade between tabs.
        Connections {
            target: root

            function onTabChanged(): void {
                swap.restart();
            }
        }

        NumberAnimation {
            id: swap

            target: panel
            property: "opacity"
            from: 0
            to: 1
            duration: 220
            easing.type: Easing.OutCubic
        }

        Column {
            id: noteCol

            width: parent.width
            visible: root.note !== null && !root.artTab
            spacing: 8

            TText {
                x: 26
                width: parent.width - 52
                text: root.note?.title ?? ""
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: 24
                font.weight: 600
            }

            TText {
                x: 26
                width: parent.width - 52
                visible: text !== ""
                text: root.note?.sub ?? ""
                wrapMode: Text.Wrap
                maximumLineCount: 6
                elide: Text.ElideRight
                font.pixelSize: 17
                lineHeight: 1.3
                color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
            }
        }

        ListView {
            id: list

            readonly property real rowH: 94
            // Whole rows only: none is ever cut at the bottom.
            readonly property int fit: Math.floor((panel.height - y - 16) / rowH)

            x: -12
            y: noteCol.visible ? noteCol.height + 16 : 0
            width: parent.width + 24
            height: fit * rowH + 8
            visible: !root.artTab
            clip: true
            interactive: false
            leftMargin: 12
            topMargin: 8
            bottomMargin: 8
            spacing: 8
            // A count, not the rows: a change updates them in place instead of rebuilding
            // the list, which jumped back to the top.
            model: root.artTab ? 0 : root.rows.length
            currentIndex: root.index
            highlight: Item {}
            highlightFollowsCurrentItem: true
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: 8
            preferredHighlightEnd: height - 8
            highlightMoveDuration: 260

            delegate: Item {
                id: row

                readonly property var modelData: root.rows[index] ?? ({})
                required property int index
                readonly property bool on: root.index === index && !root.editing && !root.tabsFocused
                readonly property bool action: modelData.kind === "action"

                width: 1064
                height: list.rowH - 8

                Rectangle {
                    anchors.fill: parent
                    radius: 24
                    color: row.modelData.accent ? Colours.palette.m3primaryContainer : row.on ? Colours.palette.m3surfaceContainerHigh : Qt.alpha(Colours.palette.m3surfaceContainer, 0.75)

                    Behavior on color {
                        CAnim {}
                    }
                }

                FocusRing {
                    anchors.fill: parent
                    radius: 28
                    shown: row.on
                }

                Symbol {
                    id: icon

                    visible: row.action
                    x: 26
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.icon ?? ""
                    size: 28
                    color: row.modelData.danger ? Colours.palette.m3error : row.modelData.accent ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                    opacity: row.on || row.modelData.accent ? 1 : 0.7
                }

                Column {
                    x: row.action ? 74 : 26
                    anchors.verticalCenter: parent.verticalCenter
                    width: side.x - x - 24
                    spacing: 4

                    TText {
                        width: parent.width
                        text: row.modelData.label ?? ""
                        elide: Text.ElideRight
                        font.pixelSize: row.modelData.kind === "text" ? 16 : 20
                        font.weight: row.modelData.kind === "text" ? 500 : 600
                        color: row.modelData.danger ? Colours.palette.m3error : row.modelData.accent ? Colours.palette.m3onPrimaryContainer : Qt.alpha(Colours.palette.m3onSurface, row.modelData.kind === "text" ? 0.65 : 1)
                    }

                    TText {
                        width: parent.width
                        text: row.modelData.kind === "text" ? (row.modelData.value || row.modelData.empty || qsTr("Not set")).replace(/\s+/g, " ") : row.modelData.sub ?? ""
                        elide: Text.ElideRight
                        font.pixelSize: row.modelData.kind === "text" ? 21 : 16
                        color: row.modelData.accent ? Qt.alpha(Colours.palette.m3onPrimaryContainer, 0.8) : Qt.alpha(Colours.palette.m3onSurface, row.modelData.kind === "text" && row.modelData.value ? 1 : 0.6)
                    }
                }

                // Where it's from (yours: with a lock, it stays when the source's changes),
                // or a choice's value.
                Row {
                    id: side

                    anchors.right: parent.right
                    anchors.rightMargin: 26
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !!row.modelData.mine
                        text: "lock"
                        fill: 1
                        size: 20
                        color: Colours.palette.m3primary
                    }

                    TText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.modelData.kind === "text"
                        text: row.modelData.from ?? ""
                        font.pixelSize: 16
                        color: row.modelData.mine ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.6)
                    }

                    Repeater {
                        model: row.modelData.kind === "choice" ? 3 : 0

                        Item {
                            required property int index

                            anchors.verticalCenter: parent.verticalCenter
                            width: index === 1 ? value.implicitWidth : 26
                            height: 40

                            Symbol {
                                anchors.centerIn: parent
                                visible: parent.index !== 1
                                text: parent.index ? "chevron_right" : "chevron_left"
                                size: 24
                                opacity: row.on ? 1 : 0.4
                            }

                            TText {
                                id: value

                                anchors.centerIn: parent
                                visible: parent.index === 1
                                text: row.modelData.value ?? ""
                                font.pixelSize: 19
                                font.weight: 600
                                color: Colours.palette.m3primary
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !root.editing
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: if (TvConfig.data.hoverFocus) root.index = row.index
                    onClicked: {
                        root.tabsFocused = false;
                        root.index = row.index;
                        root.run(row.modelData);
                    }
                }
            }
        }

        // Artwork: the pictures as they are, each with where it's from.
        Item {
            anchors.fill: parent
            visible: root.artTab

            Repeater {
                model: 2

                ArtTile {
                    required property int index

                    at: index
                    x: index ? 280 + 24 : 0
                    y: 8
                    picW: index ? 746 : 280
                    picH: 420
                }
            }

            TText {
                y: 518
                visible: root.arts.length > 2
                text: qsTr("Seasons")
                font.pixelSize: 20
                font.weight: 600
            }

            ListView {
                id: posters

                // A season's poster and backdrop, side by side; whole ones only.
                readonly property real cell: 331 + 24
                readonly property int fit: Math.floor((parent.width + 24) / cell)

                x: -12
                y: 554
                width: fit * cell
                height: 208
                orientation: ListView.Horizontal
                interactive: false
                clip: true
                leftMargin: 12
                rightMargin: 12
                topMargin: 6
                model: Math.max(0, (root.arts.length - 2) / 2)
                currentIndex: Math.max(0, Math.floor((root.index - 2) / 2))
                highlight: Item {}
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: 12
                preferredHighlightEnd: width - 12
                highlightMoveDuration: 260

                delegate: Item {
                    id: seasonCell

                    required property int index
                    readonly property var season: root.arts[2 + index * 2]?.season

                    width: posters.cell
                    height: 196

                    TText {
                        width: 331
                        text: seasonCell.season?.name || qsTr("Season %1").arg(seasonCell.season?.number ?? 1)
                        elide: Text.ElideRight
                        font.pixelSize: 15
                        font.weight: 600
                    }

                    Repeater {
                        model: 2

                        ArtTile {
                            required property int index

                            at: 2 + seasonCell.index * 2 + index
                            x: index ? 96 : 0
                            y: 30
                            picW: index ? 235 : 88
                            picH: 132
                            small: true
                        }
                    }
                }
            }
        }
    }

    // One picture you can change.
    component ArtTile: Item {
        id: tile

        property int at: 0
        property real picW: 100
        property real picH: 150
        property bool small: false
        readonly property var a: root.arts[at] ?? ({})
        readonly property bool on: root.artTab && root.index === at && !root.tabsFocused
        readonly property bool mine: a.season ? a.mine : root.mine(a.id ?? "")
        readonly property string from: a.season ? Sources.name(a.from) : root.from(a.id ?? "")

        width: picW
        height: picH + 60

        ClippingRectangle {
            id: pic

            width: tile.picW
            height: tile.picH
            radius: tile.small ? 14 : 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.08)

            Image {
                anchors.fill: parent
                source: root.img(tile.a.value ?? "")
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: Math.ceil(tile.picW * root.pixelScale)
                asynchronous: true
            }

            Symbol {
                anchors.centerIn: parent
                visible: !tile.a.value
                text: "add_photo_alternate"
                size: tile.small ? 32 : 48
                opacity: 0.7
            }
        }

        FocusRing {
            anchors.fill: pic
            radius: pic.radius + 4
            shown: tile.on
        }

        TText {
            y: tile.picH + 12
            visible: !tile.small
            width: tile.width
            text: tile.a.label ?? ""
            elide: Text.ElideRight
            font.pixelSize: 20
            font.weight: 600
        }

        Row {
            y: tile.picH + (tile.small ? 9 : 40)
            spacing: 6

            Symbol {
                anchors.verticalCenter: parent.verticalCenter
                visible: tile.mine
                text: "lock"
                fill: 1
                size: tile.small ? 14 : 18
                color: Colours.palette.m3primary
            }

            TText {
                anchors.verticalCenter: parent.verticalCenter
                text: !tile.a.value ? (tile.a.field === "backdrop" ? qsTr("None yet: the show's is used") : qsTr("None yet")) : tile.small ? tile.from : [tile.from.replace(/^./, c => c.toUpperCase()), tile.mine && tile.from !== qsTr("You") ? qsTr("picked by you") : ""].filter(x => x).join(" · ")
                font.pixelSize: tile.small ? 13 : 16
                color: tile.mine ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.65)
            }
        }

        MouseArea {
            anchors.fill: pic
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: if (TvConfig.data.hoverFocus) root.index = tile.at
            onClicked: {
                root.tabsFocused = false;
                root.index = tile.at;
                root.pick(tile.a);
            }
        }
    }

    // While typing: the page dims a little, the entry sits bottom centre.
    Rectangle {
        anchors.fill: parent
        z: 9
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.55)
        opacity: root.editing ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }
    }

    // Typing a value, over the rows.
    Rectangle {
        anchors.horizontalCenter: panel.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 96
        z: 10
        width: 1064
        height: editCol.implicitHeight + 64
        radius: 32
        color: Colours.palette.m3surfaceContainerHigh
        opacity: root.editing ? 1 : 0
        visible: opacity > 0

        transform: Translate {
            y: root.editing ? 0 : 20

            Behavior on y {
                Anim {
                    type: Anim.FastSpatial
                }
            }
        }

        Behavior on opacity {
            Anim {
                type: Anim.FastEffects
            }
        }

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: editCol

            x: 32
            y: 32
            width: parent.width - 64
            spacing: 22

            TText {
                text: root.rows.find(r => r.id === root.editing)?.label ?? ""
                font.pixelSize: 24
                font.weight: 600
            }

            Rectangle {
                width: parent.width
                height: root.editing === "description" ? 150 : 64
                radius: 24
                color: Colours.palette.m3surfaceContainer
                border.width: 3
                border.color: Colours.palette.m3primary

                TText {
                    x: 24
                    y: root.editing === "description" ? 16 : (parent.height - height) / 2
                    width: parent.width - 48
                    wrapMode: root.editing === "description" ? Text.Wrap : Text.NoWrap
                    maximumLineCount: 4
                    elide: root.editing === "description" ? Text.ElideLeft : Text.ElideLeft
                    text: root.draft || qsTr("Type, or paste with Ctrl+V")
                    font.pixelSize: 21
                    color: root.draft ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.5)
                }
            }

            Keyboard {
                id: keyboard

                anchors.horizontalCenter: parent.horizontalCenter
                onEdited: t => root.draft = t
                onDone: root.finishEdit(true)
            }
        }
    }
}
