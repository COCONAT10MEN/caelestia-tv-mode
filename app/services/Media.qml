pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The Watch library (movies and shows): ~/.local/share/caelestia-tv-mode/media.json
//   { "items": [{ id, kind: "movie" | "show", title, year, description, genres, cover,
//                 backdrop, runtime, source: "local" | "link" | "plugin", path | url,
//                 seasons: [{ number, episodes: [{ id, number, title, path | url,
//                                                  source, thumb, runtime }] }] }] }
// Entries are built by helpers/scan.py (folders), helpers/media.py (links) and
// SourcePlugins (online sources: plugin, remote ids, a path once downloaded); where you
// stopped lives in History.
Singleton {
    id: root

    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""
    readonly property string dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/caelestia-tv-mode"

    property var items: []
    // Found in the Movies / TV shows folders but not sure enough to add by themselves:
    // scan candidates waiting for you to check them (Watch → "Check new videos").
    property var review: []
    // Files you skipped or removed: never offered again.
    property var ignored: []
    property bool loaded: false
    // Adds still being built: [{ title, kind }]
    property var pending: []
    property string lastError: ""

    signal added(var entry)

    readonly property var movies: library.filter(m => m.kind === "movie")
    readonly property var shows: library.filter(m => m.kind === "show")

    // An entry as it's stored (or a season that stands on its own, by its "~s" id).
    function find(id: string): var {
        return root.items.find(m => m.id === id) ?? (root.apartOf(id) ? root.pieces.find(p => p.id === id) ?? null : null);
    }

    // ------------------------------------------------------------------ combined and separate shows

    // What you see in Watch: `items`, with the shows you combined as one and the seasons
    // you separated as shows of their own. Only the view changes: every entry stays whole
    // in `items` (its files or its source, its updates and episode ids), so nothing is
    // lost either way. On an entry:
    //   into: the id of the show it's combined with (which gives the name and pictures)
    //   apart: { "<season>": the separated season's own details, and its `into` }
    //   gone: seasons removed from the library while others of the entry stay
    // A season of a combined or separated show says whose it is: part (the entry's id)
    // and own (its number there).
    readonly property var mine: root.items.some(m => m.into || m.apart || m.gone) ? root.combined(root.pieces) : root.items
    // With what's only on your other devices (Home Link).
    readonly property var library: Link.entries.length ? root.withShared(root.mine, Link.entries) : root.mine

    // A title that's here too stays one card, with the episodes only they have added to it.
    function withShared(mine: var, shared: var): var {
        const out = mine.slice();
        for (const x of shared) {
            const i = out.findIndex(m => m.id === x.id || (m.parts ?? []).some(p => p.id === x.id));
            if (i < 0) {
                out.push(x);
                continue;
            }
            const m = out[i];
            if (m.kind !== "show" || x.kind !== "show")
                continue;
            const seasons = m.seasons.slice(), have = new Set(root.episodes(m).map(e => e.id));
            for (const s of x.seasons) {
                const add = s.episodes.filter(e => !have.has(e.id));
                if (!add.length)
                    continue;
                const k = seasons.findIndex(o => (o.own ?? o.number) === s.number && (o.part ?? x.id) === x.id);
                if (k >= 0)
                    seasons[k] = Object.assign({}, seasons[k], { episodes: seasons[k].episodes.concat(add).sort((a, b) => a.number - b.number) });
                else
                    seasons.push(Object.assign({}, s, { episodes: add, number: seasons.some(o => o.number === s.number) ? Math.max(...seasons.map(o => o.number)) + 1 : s.number }));
            }
            out[i] = Object.assign({}, m, { seasons: seasons.sort((a, b) => a.number - b.number) });
        }
        return out;
    }

    readonly property var pieces: {
        const out = [];
        for (const m of root.items) {
            if (m.kind !== "show" || !(m.into || m.apart || m.gone || root.items.some(x => x.into === m.id || Object.values(x.apart ?? {}).some(a => a.into === m.id)))) {
                out.push(m);
                continue;
            }
            const all = (m.seasons ?? []).filter(s => !(m.gone ?? []).includes(s.number)).map(s => Object.assign({}, s, { part: m.id, own: s.number }));
            const rest = all.filter(s => !m.apart?.[s.number]);
            if (rest.length)
                out.push(Object.assign({}, m, { seasons: rest }));
            for (const s of all.filter(s => m.apart?.[s.number])) {
                const name = (s.name ?? "").trim() || qsTr("Season %1").arg(s.number);
                out.push(Object.assign({}, m, { title: root.normTitle(name).includes(root.normTitle(m.title)) ? name : m.title + " " + name, cover: s.poster || m.cover, backdrop: s.backdrop || m.backdrop, suggest: null, mine: null, artSet: null, orig: null, into: "", runtime: 0 }, m.apart[s.number], { id: m.id + "~s" + s.number, seasons: [s] }));
            }
        }
        return out;
    }

    // "<entry>~s2" is that entry's season 2 on its own: { id, season }.
    function apartOf(id: string): var {
        const x = /^(.+)~s(\d+)$/.exec(id);
        return x && root.items.some(m => m.id === x[1]) ? { id: x[1], season: x[2] } : null;
    }

    function combined(list: var): var {
        const byId = {};
        for (const p of list)
            byId[p.id] = p;
        const groups = new Map();
        for (const p of list) {
            let top = p;
            for (let i = 0; i < 9 && byId[top.into ?? ""]; i++)
                top = byId[top.into];
            groups.set(top.id, (groups.get(top.id) ?? []).concat(p === top ? [] : [p]));
        }
        return list.filter(p => groups.has(p.id) && !byId[p.into ?? ""]).map(p => groups.get(p.id).length ? root.joined(p, groups.get(p.id)) : p);
    }

    // Seasons of the same show (on TMDB) keep their numbers; another show's follow on.
    function joined(top: var, others: var): var {
        const rows = [], used = new Set();
        for (const p of [top].concat(others))
            for (const s of p.seasons) {
                const same = p === top || s.part === top.seasons[0]?.part || p.tmdb && p.tmdb === top.tmdb;
                const n = same ? s.tmdbSeason || s.own : -1;
                const free = n >= 0 && !used.has(n);
                if (free)
                    used.add(n);
                rows.push(Object.assign({}, s, { number: free ? n : -1 }, p === top ? {} : { name: s.name || (p.seasons.length === 1 ? p.title : p.title + " " + s.own), poster: s.poster || p.cover, backdrop: !s.backdropped && root.isMine(p, "backdrop") ? p.backdrop : s.backdrop || p.backdrop }));
            }
        let next = Math.max(0, ...used);
        for (const s of rows)
            if (s.number < 0)
                s.number = ++next;
        rows.sort((a, b) => a.number - b.number);
        return Object.assign({}, top, { seasons: rows, suggest: null, parts: [top].concat(others) });
    }

    // The show (or movie) an id belongs to in Watch: a combined one for any of its parts.
    function view(id: string): var {
        return root.pickFrom(root.library, id);
    }

    // The same, only if it's on this PC (what can be edited and removed).
    function viewOwn(id: string): var {
        return root.pickFrom(root.mine, id);
    }

    function pickFrom(list: var, id: string): var {
        return list.find(m => m.id === id) ?? list.find(m => (m.parts ?? []).some(p => p.id === id)) ?? null;
    }

    // What a card's page shows: a source's own page of a title stays that, even when
    // another device has it too.
    function shown(card: var): var {
        const m = root.view(card?.id ?? "");
        return m?.source === "device" && card.item?.source === "plugin" ? null : m;
    }

    // A source's titles as cards: one already in your library shows as it is there, and
    // two that are one combined show there come once.
    function cardsOf(list: var): var {
        const seen = new Set();
        return list.map(e => root.card((root.viewOwn(e.id) ? root.view(e.id) : null) ?? e)).filter(c => !seen.has(c.id) && seen.add(c.id));
    }

    // The entries a show's episodes come from: itself, unless it's combined or separated.
    function sources(m: var): var {
        const ids = new Set((m?.seasons ?? []).map(s => s.part).filter(x => x));
        return ids.size ? [...ids].map(id => root.find(id)).filter(x => x) : m ? [m] : [];
    }

    // Two shows become one. The earlier one (by season of the same show, else by year)
    // gives its name and pictures.
    function combine(a: string, b: string): string {
        const x = root.view(a), y = root.view(b);
        if (!x || !y || x.id === y.id)
            return x?.id ?? "";
        const first = m => m.suggest?.season || m.seasons[0]?.tmdbSeason || (m.seasons[0]?.own ?? m.seasons[0]?.number ?? 0);
        const same = x.tmdb && x.tmdb === y.tmdb && first(x) !== first(y);
        const yFirst = same ? first(y) < first(x) : (y.year || 9999) !== (x.year || 9999) ? (y.year || 9999) < (x.year || 9999) : root.normTitle(x.title).startsWith(root.normTitle(y.title));
        const all = (yFirst ? [y, x] : [x, y]).reduce((l, m) => l.concat(m.parts ?? [m]), []).map(p => p.id);
        // A season back with the show it was separated from is simply part of it again.
        const back = all.map(id => root.apartOf(id)).filter(p => p && all.includes(p.id));
        for (const p of back) {
            const apart = Object.assign({}, root.find(p.id).apart);
            delete apart[p.season];
            root.update(p.id, { apart: Object.keys(apart).length ? apart : undefined });
        }
        const ids = all.filter(id => !back.some(p => p.id + "~s" + p.season === id));
        ids.forEach((id, i) => root.update(id, { into: i ? ids[0] : "" }));
        return ids[0];
    }

    // What can be separated from a show: the ones combined into it, and its own seasons
    // if it has several. [{ id | season, title, sub, poster }]
    function separable(m: var): var {
        const count = p => [p.year ? String(p.year) : "", p.seasons.length === 1 ? qsTr("1 season") : qsTr("%1 seasons").arg(p.seasons.length)].filter(x => x).join(" · ");
        const joined = (m?.parts ?? []).slice(1).map(p => ({ id: p.id, title: p.title, sub: count(p), poster: p.cover, overview: p.description ?? "" }));
        const own = m?.parts?.[0].seasons ?? m?.seasons ?? [];
        return joined.concat(own.length < 2 ? [] : own.map(s => ({ season: s.own ?? s.number, title: qsTr("Season %1").arg(s.own ?? s.number), sub: [s.name ?? "", qsTr("%1 eps").arg(s.episodes.length)].filter(x => x).join(" · "), poster: s.poster || m.cover, overview: "" })));
    }

    function separate(id: string, what: var): void {
        const m = root.view(id);
        if (!m)
            return;
        if (what.id) {
            root.update(what.id, { into: "" });
            return;
        }
        const raw = root.find(m.seasons[0].part ? (m.parts?.[0] ?? m).seasons[0].part : m.id);
        root.update(raw.id, { apart: Object.assign({}, raw.apart ?? {}, { [what.season]: { into: "" } }) });
    }

    // Leaves the library: the whole show, or only its own seasons when others of the
    // same entry stand on their own.
    function drop(p: var): void {
        const own = p.seasons?.[0]?.part ?? p.id, raw = root.items.find(m => m.id === own);
        const gone = [...new Set((raw?.gone ?? []).concat((p.seasons ?? []).map(s => s.own ?? s.number)))];
        if (!raw || raw.kind !== "show" || !p.seasons?.[0]?.part || raw.seasons.every(s => gone.includes(s.number)))
            root.items = root.items.filter(m => m.id !== own);
        else
            root.update(own, { gone: gone });
    }

    function episodes(show: var): var {
        const out = [];
        for (const s of show?.seasons ?? [])
            for (const e of s.episodes)
                out.push(Object.assign({ season: s.number }, s.part ? { part: s.part, own: s.own } : {}, e));
        return out;
    }

    function epLabel(e: var): string {
        return qsTr("S%1 · E%2").arg(e.season).arg(e.number);
    }

    // Every file already in the library (so a folder scan only offers what's new).
    function knownPaths(): var {
        const out = [];
        for (const m of root.items) {
            if (m.path)
                out.push(m.path);
            for (const e of root.episodes(m))
                if (e.path)
                    out.push(e.path);
        }
        for (const c of root.review) {
            if (c.path)
                out.push(c.path);
            for (const s of c.seasons ?? [])
                for (const e of s.episodes)
                    out.push(e.path);
        }
        return out;
    }

    function normTitle(t: string): string {
        return (t || "").toLowerCase().replace(/&/g, "and").replace(/\b(the|a|an)\b/g, "").replace(/[^a-z0-9]+/g, "");
    }

    // The show in the library a new entry belongs to: same TMDB show, or same name.
    function sameShow(entry: var): var {
        if (entry.kind !== "show")
            return root.find(entry.id);
        return root.items.find(m => m.kind === "show" && (m.id === entry.id || (entry.tmdb && m.tmdb === entry.tmdb) || root.normTitle(m.title) === root.normTitle(entry.title))) ?? null;
    }

    function sourceOf(x: var): string {
        return x.path || x.url || "";
    }

    // The episode to play next: the one in progress, or the one after the last finished.
    function nextUp(show: var): var {
        const eps = root.episodes(show);
        if (!eps.length)
            return null;
        let latest = -1, at = 0;
        eps.forEach((e, i) => {
            const t = History.lastPlayed(e.id);
            if (t > at) {
                at = t;
                latest = i;
            }
        });
        if (latest < 0)
            return eps[0];
        const h = History.get(eps[latest].id);
        if (h && !h.watched && History.progress(eps[latest].id) < 0.95)
            return eps[latest];
        return latest + 1 < eps.length ? eps[latest + 1] : null;
    }

    function showLastPlayed(show: var): real {
        let at = 0;
        for (const e of root.episodes(show))
            at = Math.max(at, History.lastPlayed(e.id));
        return at;
    }

    function isLink(x: var): bool {
        return x?.source === "link";
    }

    function mixedLabel(show: var): string {
        const all = root.episodes(show), eps = all.filter(e => e.source !== "device");
        if (eps.length < all.length) {
            const names = [...new Set(all.filter(e => e.source === "device").map(e => Link.where(e.on).name))];
            return (eps.length ? [root.mixedLabel(Object.assign({}, show, { seasons: show.seasons.filter(s => s.part || s.episodes.some(e => e.source !== "device")).map(s => Object.assign({}, s, { episodes: s.episodes.filter(e => e.source !== "device") })) }))] : []).concat(names).join(" + ");
        }
        const from = root.sources(show);
        if (from.some(p => p.source !== show.source || p.plugin !== show.plugin))
            return [...new Set(from.map(p => p.source === "plugin" ? SourcePlugins.name(p.plugin) : p.source === "link" ? qsTr("Stream links") : qsTr("Local files")))].join(" + ");
        if (show?.source === "plugin") {
            const saved = eps.filter(e => e.path).length;
            return SourcePlugins.name(show.plugin) + (saved === 0 ? "" : saved === eps.length ? qsTr(" · downloaded") : qsTr(" · %1 downloaded").arg(saved));
        }
        const links = eps.filter(e => e.source === "link").length;
        if (links === 0)
            return qsTr("Local files");
        if (links === eps.length)
            return qsTr("Stream links");
        return qsTr("Mixed · local files + links");
    }

    function len(sec: real): string {
        if (!sec)
            return "";
        const m = Math.round(sec / 60);
        return m >= 60 ? qsTr("%1h %2m").arg(Math.floor(m / 60)).arg(m % 60) : qsTr("%1m").arg(m);
    }

    function card(m: var): var {
        const isShow = m.kind === "show";
        const from = m.source === "device" ? Link.where(m.on) : null;
        const seasons = m.seasons?.length ?? 0;
        const eps = isShow ? root.episodes(m) : [];
        const up = isShow ? root.nextUp(m) : null;
        const prog = isShow ? (up ? History.progress(up.id) : 0) : History.progress(m.id);
        let cta = qsTr("Play");
        if (isShow && up && root.showLastPlayed(m) > 0)
            cta = (prog > 0 ? qsTr("Resume %1") : qsTr("Play %1")).arg(root.epLabel(up));
        else if (isShow && !up && eps.length)
            cta = qsTr("Watch again");
        else if (!isShow && prog > 0)
            cta = qsTr("Resume");
        const meta = [];
        if (isShow && m.partial) {
            if (m.year)
                meta.push(String(m.year));
        } else if (isShow) {
            meta.push(seasons === 1 ? qsTr("1 season") : qsTr("%1 seasons").arg(seasons));
            meta.push(eps.length === 1 ? qsTr("1 episode") : qsTr("%1 episodes").arg(eps.length));
        } else {
            if (m.year)
                meta.push(String(m.year));
            if (m.runtime)
                meta.push(root.len(m.runtime));
        }
        for (const g of m.genres ?? [])
            meta.push(g);
        // (A plugin's show from its list: its seasons aren't known yet.)
        const sub = isShow && m.partial ? [qsTr("Show")].concat(m.year ? [String(m.year)] : []).concat([SourcePlugins.name(m.plugin)]) : isShow ? [qsTr("Show"), seasons === 1 ? qsTr("1 season") : qsTr("%1 seasons").arg(seasons)] : [qsTr("Movie")].concat(m.year ? [String(m.year)] : []).concat([m.source === "plugin" ? SourcePlugins.name(m.plugin) : m.source === "link" ? qsTr("stream") : from ? from.name : qsTr("local")]);
        return {
            id: m.id,
            type: "media",
            mediaKind: m.kind,
            kind: isShow ? qsTr("TV show") : qsTr("Movie"),
            badge: isShow ? qsTr("Show") : qsTr("Movie"),
            title: m.title,
            // Covers are online art only (TMDB's poster, or its backdrop for landscape
            // covers), never a frame from the video; without one the tile shows an icon.
            cover: m.cover || "",
            wideCover: m.source === "plugin" || from ? (m.backdrop || "") : root.onlineBackdrop(m),
            hero: m.backdrop || "",
            // On another device only: which, and whether it's away.
            from: from,
            sourceLabel: from ? (from.away ? qsTr("On %1 · away") : qsTr("On %1")).arg(from.name) : isShow ? root.mixedLabel(m) : m.source === "plugin" ? SourcePlugins.name(m.plugin) + (m.path ? qsTr(" · downloaded") : "") : (m.source === "link" ? qsTr("Stream link") : qsTr("Local file")),
            meta: meta.join(" · "),
            sub: sub.join(" · "),
            description: m.description || "",
            cta: cta,
            // A show: how far into the whole show you are.
            progress: isShow ? root.showProgress(m) : prog,
            lastPlayed: isShow ? root.showLastPlayed(m) : History.lastPlayed(m.id),
            upNext: up,
            item: m
        };
    }

    // How far into the whole show you are, by time: each episode's length (the average of
    // the known ones where it isn't known yet), and how much of it you've watched.
    function showProgress(m: var): real {
        const eps = root.episodes(m);
        const lens = eps.map(e => SourcePlugins.runtimeOf(e) || History.get(e.id)?.duration || 0);
        const known = lens.filter(x => x > 0);
        const avg = known.length ? known.reduce((a, b) => a + b, 0) / known.length : 1;
        let total = 0, seen = 0;
        eps.forEach((e, i) => {
            const l = lens[i] || avg;
            const h = History.get(e.id);
            total += l;
            if (h?.watched)
                seen += l;
            else if (h?.position > 0 && h?.duration > 0)
                seen += Math.min(1, h.position / h.duration) * l;
        });
        return total > 0 ? Math.min(1, seen / total) : 0;
    }

    // The backdrop when it is TMDB's (not a frame taken from the video).
    function onlineBackdrop(m: var): string {
        const b = m?.backdrop ?? "";
        return m?.tmdb && /\/(movie|tv)-\d+-(w780|backdrop)\.jpg$/.test(b) ? b : "";
    }

    // Movies and shows with something to pick up, most recent first.
    readonly property var continueItems: {
        const _ = History.items;
        const out = [];
        for (const m of root.library) {
            if (m.kind === "movie") {
                const p = History.progress(m.id);
                if (p > 0.02 && p < 0.95)
                    out.push(root.card(m));
            } else if (root.showLastPlayed(m) > 0 && root.nextUp(m)) {
                out.push(root.card(m));
            }
        }
        return out.sort((a, b) => b.lastPlayed - a.lastPlayed);
    }

    // ------------------------------------------------------------------ playing

    // A movie, or a show from a given episode on (the rest of the show follows).
    function playlistFor(m: var, episode: var, fromStart: bool): var {
        if (m.kind === "movie") {
            const h = History.get(m.id);
            return {
                items: [{
                        id: m.id,
                        title: m.title,
                        subtitle: [qsTr("Movie")].concat(m.year ? [String(m.year)] : []).join(" · "),
                        source: root.sourceOf(m),
                        on: m.source === "device" ? m.on : undefined,
                        // From an online source and not downloaded: asked for when played.
                        plugin: m.path ? "" : (m.plugin ?? ""),
                        // Its file is gone: played from its source instead.
                        backup: m.path ? (m.plugin ?? "") : "",
                        ask: Skips.ask(m, null),
                        remoteKind: "movie",
                        remote: m.remote ?? "",
                        subs: m.subs ?? [],
                        start: fromStart || !h || h.watched ? 0 : (h.position ?? 0)
                    }],
                showId: m.id,
                index: 0,
                art: m.backdrop || m.cover || ""
            };
        }
        const eps = root.episodes(m);
        const start = episode ?? root.nextUp(m) ?? eps[0];
        const i = Math.max(0, eps.findIndex(e => e.id === start?.id));
        return {
            items: eps.map((e, k) => {
                const h = History.get(e.id);
                const plugin = (e.part ? root.find(e.part) : m)?.plugin ?? "";
                return {
                    id: e.id,
                    title: e.title,
                    subtitle: qsTr("%1 · Season %2 · Episode %3").arg(m.title).arg(e.season).arg(e.number),
                    badge: qsTr("E%1").arg(e.number),
                    season: e.season,
                    number: e.number,
                    show: m.title,
                    source: root.sourceOf(e),
                    on: e.on,
                    plugin: e.path ? "" : plugin,
                    // Its file is gone: played from its source instead.
                    backup: e.path ? plugin : "",
                    ask: Skips.ask(m, e),
                    remoteKind: "episode",
                    remote: e.remote ?? "",
                    subs: e.subs ?? [],
                    art: m.seasons.find(s => s.number === e.season)?.backdrop ?? "",
                    thumb: e.thumb ? (e.thumb.startsWith("/") ? "file://" + e.thumb : e.thumb) : "",
                    start: (k === i && fromStart) || !h || h.watched ? 0 : (h.position ?? 0)
                };
            }),
            showId: m.id,
            index: i,
            art: m.backdrop || m.cover || ""
        };
    }

    // Its trailer or intro ("trailer" | "intro"), as a playlist (null: it has none). Combined
    // shows bring theirs along: it starts with the one of the season you're at.
    function videoPlaylist(m: var, what: string, part: string): var {
        const from = root.sources(m).concat(m?.seasons?.[0]?.part ? [] : [m]).filter((p, i, l) => p?.[what] && l.findIndex(x => x.id === p.id) === i);
        if (!from.length)
            return null;
        return {
            trailer: true,
            items: from.map(p => ({ id: "trailer:" + what + ":" + p.id, title: what === "intro" ? qsTr("Intro") : qsTr("Trailer"), subtitle: p.title, source: p[what], subs: [], start: 0 })),
            index: Math.max(0, from.findIndex(p => p.id === part)),
            art: m.backdrop || m.cover || ""
        };
    }

    // ------------------------------------------------------------------ editing

    function add(req: var): void {
        root.lastError = "";
        root.pending = root.pending.concat([{ title: req.title || qsTr("Adding…"), kind: req.kind }]);
        const p = builder.createObject(root, { request: req });
        p.running = true;
    }

    // Files moved with their folder ([[old, new]] from a scan): the entries take the new
    // place, keeping their ids (and watch history); a copy already added from the new place
    // goes. Show folders and subtitles under a moved folder follow it.
    function relocate(moves: var): void {
        const to = new Map(moves);
        const fresh = new Set(moves.map(m => m[1]));
        // Each file's own folder moved with it (and what's inside, like subtitles).
        const dirs = moves.map(([a, b]) => [a.slice(0, a.lastIndexOf("/") + 1), b.slice(0, b.lastIndexOf("/") + 1)]);
        const move = p => {
            if (typeof p !== "string")
                return p;
            if (to.has(p))
                return to.get(p);
            const d = dirs.find(([a]) => (p + "/").startsWith(a));
            if (d)
                return (d[1] + p.slice(d[0].length)).replace(/\/$/, "") || p;
            // A folder above a moved file (a show's, over its season folders).
            const up = moves.find(([a, b]) => a.startsWith(p + "/") && b.endsWith(a.slice(p.length)));
            return up ? up[1].slice(0, up[1].length - (up[0].length - p.length)) : p;
        };
        const fix = e => Object.assign({}, e, { path: move(e.path) }, e.subs ? { subs: e.subs.map(x => typeof x === "string" ? move(x) : Object.assign({}, x, { path: move(x.path) })) } : {});
        root.items = root.items.filter(m => !(m.path && fresh.has(m.path))).map(m => {
            const n = fix(m);
            if (m.root)
                n.root = move(m.root);
            if (m.seasons?.length) {
                n.seasons = m.seasons.map(se => Object.assign({}, se, { episodes: se.episodes.filter(e => !(e.path && fresh.has(e.path))).map(fix) })).filter(se => se.episodes.length);
                // Every episode was a copy of one elsewhere: the show was one too.
                if (!n.seasons.length)
                    return null;
            }
            return n;
        }).filter(m => m);
        save.restart();
    }

    // New episodes into an existing show: same season numbers join, files and links
    // already there are skipped.
    function merge(showId: string, entry: var): void {
        root.unignore(entry);
        const show = root.find(showId);
        if (!show) {
            root.put(entry);
            return;
        }
        const next = JSON.parse(JSON.stringify(show));
        const src = e => e.path || e.url;
        const incoming = new Set();
        for (const s of entry.seasons ?? [])
            for (const e of s.episodes)
                incoming.add(src(e));
        // Episodes found again are placed where the new scan puts them (an older import
        // may have numbered them wrong), keeping their ids so watch history stays. Ones
        // you moved or renamed by hand stay as you left them.
        const kept = {};
        const handEdited = new Set();
        for (const s of next.seasons) {
            s.episodes = s.episodes.filter(e => {
                if (!incoming.has(src(e)))
                    return true;
                if (e.edited) {
                    handEdited.add(src(e));
                    return true;
                }
                kept[src(e)] = e;
                return false;
            });
        }
        const ids = new Set(root.episodes(next).map(e => e.id));
        for (const s of entry.seasons ?? []) {
            for (const e of s.episodes) {
                if (handEdited.has(src(e)))
                    continue;
                let target = next.seasons.find(x => x.number === s.number);
                if (!target) {
                    target = { number: s.number, episodes: [] };
                    next.seasons.push(target);
                }
                if (s.name)
                    target.name = s.name;
                if (s.poster)
                    target.poster = s.poster;
                let id = kept[src(e)]?.id;
                if (!id) {
                    id = `${showId}:${s.number}:${e.number}`;
                    for (let k = 2; ids.has(id); k++)
                        id = `${showId}:${s.number}:${e.number}:${k}`;
                }
                ids.add(id);
                target.episodes.push(Object.assign({}, e, { id: id }));
            }
        }
        for (const s of next.seasons)
            s.episodes.sort((a, b) => a.number - b.number);
        next.seasons = next.seasons.filter(s => s.episodes.length);
        // (Added again: no longer removed.)
        if (next.gone)
            next.gone = next.gone.filter(n => !(entry.seasons ?? []).some(s => s.number === n));
        // Fill in what the show was missing (an older entry made without TMDB).
        for (const k of ["cover", "backdrop", "description", "tmdb", "year"])
            if (!next[k] && entry[k])
                next[k] = entry[k];
        if (!(next.genres ?? []).length && (entry.genres ?? []).length)
            next.genres = entry.genres;
        next.seasons.sort((a, b) => a.number - b.number);
        const list = root.items.map(m => m.id === showId ? next : m);
        root.items = list;
        save.restart();
    }

    // Adds a finished entry, or folds a show's new episodes into the one already there
    // (episodes you already have keep their ids, so where you stopped is kept).
    function addEntry(entry: var): void {
        root.unignore(entry);
        // A movie file that's already in the library (maybe from an older version, under
        // another id) is updated in place, keeping where you stopped.
        if (entry.kind === "movie" && entry.path) {
            const same = root.items.find(m => m.kind === "movie" && m.path === entry.path);
            if (same) {
                entry = Object.assign({}, entry, { id: same.id, added: same.added ?? entry.added });
                root.claim(entry, same.id);
                root.put(entry);
                root.added(entry);
                return;
            }
        }
        const old = root.sameShow(entry);
        root.claim(entry, old?.id ?? entry.id);
        if (!old || entry.kind !== "show") {
            root.put(entry);
            root.added(entry);
            return;
        }
        root.merge(old.id, entry);
        root.added(root.find(old.id));
    }

    // A file now added as this entry leaves any other show it was filed under before
    // (an older import may have put a movie in with a show's episodes).
    function claim(entry: var, keepId: string): void {
        const paths = new Set([entry.path].concat(root.episodes(entry).map(e => e.path)).filter(p => p));
        if (!paths.size)
            return;
        let changed = false;
        const list = root.items.map(m => {
            if (m.kind !== "show" || m.id === keepId || !root.episodes(m).some(e => paths.has(e.path) && !e.edited))
                return m;
            changed = true;
            const next = JSON.parse(JSON.stringify(m));
            for (const s of next.seasons)
                s.episodes = s.episodes.filter(e => !paths.has(e.path) || e.edited);
            next.seasons = next.seasons.filter(s => s.episodes.length);
            return next;
        }).filter(m => m.kind !== "show" || m.seasons.length);
        if (changed) {
            root.items = list;
            save.restart();
        }
    }

    function remove(id: string): void {
        const m = root.view(id);
        if (!m)
            return;
        // Files in a Movies / TV shows folder would come straight back: remember them.
        root.ignore([m.path].concat(root.episodes(m).map(e => e.path)).filter(p => p && root.inAutoFolder(p)));
        for (const p of m.parts ?? [m])
            root.drop(p);
        save.restart();
    }

    function inAutoFolder(p: string): bool {
        const dirs = [TvConfig.data.moviesFolder, TvConfig.data.showsFolder].filter(d => d);
        return dirs.some(d => p === d || p.startsWith(d.replace(/\/$/, "") + "/"));
    }

    // Added again by hand: the folders may pick these files up again too.
    function unignore(entry: var): void {
        if (!root.ignored.length)
            return;
        const paths = new Set([entry.path].concat(root.episodes(entry).map(e => e.path)).filter(p => p));
        const left = root.ignored.filter(p => !paths.has(p));
        if (left.length !== root.ignored.length) {
            root.ignored = left;
            save.restart();
        }
    }

    function ignore(paths: var): void {
        if (!paths.length)
            return;
        root.ignored = Array.from(new Set(root.ignored.concat(paths)));
        save.restart();
    }

    // Edits from the Edit page: { title, year, description, cover, backdrop, ... }.
    function update(id: string, fields: var): void {
        const own = root.items.some(m => m.id === id) ? null : root.apartOf(id);
        if (own) {
            const m = root.items.find(x => x.id === own.id);
            root.update(m.id, { apart: Object.assign({}, m.apart, { [own.season]: Object.assign({}, m.apart?.[own.season], fields) }) });
            return;
        }
        root.items = root.items.map(m => m.id === id ? Object.assign({}, m, fields) : m);
        save.restart();
    }

    // Details from a source or a new match: what you changed yourself stays ("mine", and
    // "artSet" for pictures), and "orig" keeps what it would be, for undoing your edit.
    readonly property var own: ["title", "year", "description", "genres", "cover", "backdrop", "trailer", "intro"]
    function refresh(id: string, fields: var): void {
        const m = root.find(id);
        if (!m)
            return;
        // Only what really changed: the same details again would rebuild every open list.
        const next = root.keepYours(m, fields);
        for (const k in next)
            if (JSON.stringify(next[k]) === JSON.stringify(m[k]) || (k === "orig" && !m.orig && !Object.keys(next.orig).length))
                delete next[k];
        if (Object.keys(next).length)
            root.update(id, next);
    }
    function isMine(m: var, k: string): bool {
        return !!(m?.mine?.[k] ?? m?.artSet?.[k]);
    }
    function keepYours(m: var, fields: var): var {
        const next = Object.assign({}, fields), orig = Object.assign({}, m.orig ?? {});
        for (const k of root.own)
            if (k in next && root.isMine(m, k)) {
                orig[k] = next[k];
                next[k] = m[k];
                if (m.src?.[k] || next.src)
                    next.src = Object.assign({}, next.src ?? m.src, { [k]: m.src?.[k] ?? "you", ["orig_" + k]: next.src?.[k] ?? "" });
            }
        next.orig = orig;
        return next;
    }

    // Your own edit of a detail (from: where a picked picture is from), or back to the
    // source's (value null).
    function edit(id: string, k: string, value: var, from: string): void {
        const m = root.find(id);
        if (!m)
            return;
        const back = value === null;
        const orig = Object.assign({}, m.orig ?? {});
        if (!back && !root.isMine(m, k))
            orig[k] = m[k] ?? null;
        const src = Object.assign({}, m.src ?? {});
        if (back) {
            src[k] = src["orig_" + k] ?? "";
            delete src["orig_" + k];
        } else {
            if (!root.isMine(m, k))
                src["orig_" + k] = src[k] ?? "";
            src[k] = from || "you";
        }
        const now = back ? orig[k] ?? (k === "year" ? 0 : k === "genres" ? [] : "") : value;
        if (back)
            delete orig[k];
        root.update(id, { [k]: now, orig: orig, src: src, mine: Object.assign({}, m.mine ?? {}, { [k]: !back }), artSet: Object.assign({}, m.artSet ?? {}, k === "cover" || k === "backdrop" ? { [k]: !back } : {}) });
    }

    // A season's own name or poster, from you.
    function editSeason(id: string, number: int, fields: var): void {
        const s0 = root.view(id)?.seasons.find(s => s.number === number);
        const m = root.find(s0?.part ?? id);
        number = s0?.own ?? number;
        if (m)
            root.update(m.id, { seasons: m.seasons.map(s => s.number === number ? Object.assign({}, s, fields) : s) });
    }

    // A season as it's stored (a combined show gives it another number, and pictures).
    function rawSeason(id: string, number: int): var {
        const s = root.view(id)?.seasons.find(x => x.number === number);
        return root.find(s?.part ?? id)?.seasons?.find(x => x.number === (s?.own ?? number)) ?? null;
    }

    // Your own "poster" or "backdrop" for a season (from: where it's from), or back to the
    // source's (path null).
    function seasonArt(id: string, number: int, field: string, path: var, from: string): void {
        const s = root.rawSeason(id, number), flag = field === "poster" ? "postered" : "backdropped", orig = field === "poster" ? "origPoster" : "origBackdrop";
        if (!s)
            return;
        if (path === null)
            root.editSeason(id, number, { [field]: s[orig] ?? "", [flag]: false, src: Object.assign({}, s.src ?? {}, { [field]: s.src?.["orig_" + field] ?? "" }) });
        else
            root.editSeason(id, number, Object.assign({ [field]: path, [flag]: true, src: Object.assign({}, s.src ?? {}, { [field]: from }, s[flag] ? {} : { ["orig_" + field]: s.src?.[field] ?? "" }) }, s[flag] ? {} : { [orig]: s[field] ?? "" }));
    }

    // Replaces an entry with a rebuilt one (a new TMDB match), keeping its id and the
    // ids of episodes it already had, so the watch history stays.
    function replace(id: string, entry: var): void {
        const old = root.find(id);
        if (!old)
            return;
        const next = Object.assign(JSON.parse(JSON.stringify(entry)), root.keepYours(old, JSON.parse(JSON.stringify(entry))), { mine: old.mine, artSet: old.artSet, into: old.into, apart: old.apart, gone: old.gone, trailer: old.trailer, intro: old.intro });
        next.id = old.id;
        next.added = old.added ?? next.added;
        if (next.kind === "show") {
            const byPath = {};
            for (const e of root.episodes(old))
                byPath[e.path || e.url] = e.id;
            for (const s of next.seasons) {
                // Pictures you picked for a season stay.
                const was = old.seasons?.find(x => x.number === s.number) ?? {};
                for (const k of ["poster", "backdrop"])
                    if (was[k + (k === "poster" ? "ed" : "ped")])
                        Object.assign(s, { [k]: was[k], [k + (k === "poster" ? "ed" : "ped")]: true, [k === "poster" ? "origPoster" : "origBackdrop"]: s[k] ?? "", src: Object.assign({}, s.src ?? {}, { [k]: was.src?.[k] ?? "you", ["orig_" + k]: s.src?.[k] ?? "" }) });
                for (const e of s.episodes)
                    e.id = byPath[e.path || e.url] ?? `${old.id}:${s.number}:${e.number}`;
            }
        }
        root.items = root.items.map(m => m.id === id ? next : m);
        save.restart();
    }

    // Moves / renumbers / renames one episode. fields: { season, number, title }.
    // shortcut: an episode can't move into a season that comes from another combined show;
    // it would need a new id there, and its history moved along.
    function editEpisode(showId: string, episodeId: string, fields: var): void {
        const v = root.view(showId), at = v?.seasons.find(s => s.episodes.some(e => e.id === episodeId));
        const show = root.find(at?.part ?? showId);
        if (!show)
            return;
        if (at?.part) {
            showId = show.id;
            const to = v.seasons.find(s => s.number === fields.season);
            if (to && to.part !== at.part)
                return;
            if (fields.season !== undefined)
                fields = Object.assign({}, fields, { season: to?.own ?? fields.season });
        }
        const next = JSON.parse(JSON.stringify(show));
        let ep = null;
        for (const s of next.seasons) {
            const i = s.episodes.findIndex(e => e.id === episodeId);
            if (i >= 0) {
                ep = s.episodes.splice(i, 1)[0];
                if (fields.season === undefined)
                    fields.season = s.number;
                break;
            }
        }
        if (!ep)
            return;
        if (fields.number !== undefined || fields.season !== undefined)
            Skips.forget(showId);
        if (fields.number !== undefined)
            ep.number = Math.max(0, fields.number);
        if (fields.title !== undefined)
            ep.title = fields.title;
        // A later scan of the folder leaves it where you put it.
        ep.edited = true;
        let target = next.seasons.find(s => s.number === fields.season);
        if (!target) {
            target = { number: Math.max(0, fields.season), episodes: [] };
            next.seasons.push(target);
        }
        target.episodes.push(ep);
        target.episodes.sort((a, b) => a.number - b.number);
        next.seasons = next.seasons.filter(s => s.episodes.length).sort((a, b) => a.number - b.number);
        root.items = root.items.map(m => m.id === showId ? next : m);
        save.restart();
    }

    function removeEpisode(showId: string, episodeId: string): void {
        const show = root.find(root.view(showId)?.seasons.find(s => s.episodes.some(e => e.id === episodeId))?.part ?? showId);
        if (!show)
            return;
        const next = JSON.parse(JSON.stringify(show));
        for (const s of next.seasons) {
            const e = s.episodes.find(e => e.id === episodeId);
            if (e && e.path && root.inAutoFolder(e.path))
                root.ignore([e.path]);
            s.episodes = s.episodes.filter(e => e.id !== episodeId);
        }
        next.seasons = next.seasons.filter(s => s.episodes.length);
        root.items = next.seasons.length ? root.items.map(m => m.id === show.id ? next : m) : root.items.filter(m => m.id !== show.id);
        save.restart();
    }

    function setReview(list: var): void {
        root.review = list;
        save.restart();
    }

    function put(entry: var): void {
        const list = root.items.filter(m => m.id !== entry.id);
        list.unshift(entry);
        root.items = list;
        save.restart();
    }

    Component {
        id: builder

        Process {
            id: proc

            property var request

            command: ["python3", "-I", root.pluginDir + "/helpers/media.py", "build"]
            stdinEnabled: true
            onStarted: {
                write(JSON.stringify(proc.request) + "\n");
                stdinEnabled = false;
            }
            stdout: StdioCollector {
                onStreamFinished: {
                    root.pending = root.pending.slice(1);
                    let entry = null;
                    try {
                        entry = JSON.parse(text);
                    } catch (e) {}
                    if (!entry || entry.error) {
                        root.lastError = entry?.error ?? qsTr("That couldn't be added.");
                    } else if (proc.request.mergeInto) {
                        root.merge(proc.request.mergeInto, entry);
                    } else {
                        root.put(entry);
                        root.added(entry);
                    }
                    proc.destroy();
                }
            }
        }
    }

    Timer {
        id: save

        interval: 300
        onTriggered: {
            Quickshell.execDetached(["mkdir", "-p", root.dir]);
            file.setText(JSON.stringify({ items: root.items, review: root.review, ignored: root.ignored }, null, 1));
        }
    }

    // Episode pictures are frames from the episodes. Ones that came from online (TMDB
    // stills and the like) are swapped for a frame once, in the background. Pictures you
    // set yourself stay.
    readonly property var onlineStills: {
        const out = [];
        for (const m of root.items)
            for (const s of m.seasons ?? [])
                for (const e of s.episodes ?? [])
                    if (e.path && !(e.thumb && Sources.isFrame(e.thumb)) && (e.src?.thumb ?? "") !== "you" && !e.noFrame)
                        out.push({ key: m.id + "|" + e.id, path: e.path });
        return out;
    }

    // (Checks every 8 s: a one-shot timer bound to the list didn't start again once the
    // list changed. Not under a game or a video: ffmpeg would compete with them.)
    Timer {
        interval: 8000
        repeat: true
        running: root.loaded && TvState.onScreen && !Player.running
        onTriggered: {
            if (framer.running || !root.onlineStills.length)
                return;
            framer.jobs = root.onlineStills.slice(0, 40);
            framer.running = true;
        }
    }

    Process {
        id: framer

        property var jobs: []

        command: ["python3", "-I", root.pluginDir + "/helpers/scan.py", "frames"]
        stdinEnabled: true
        onStarted: {
            write(JSON.stringify(framer.jobs) + "\n");
            stdinEnabled = false;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                let got = {};
                try {
                    got = JSON.parse(text) ?? {};
                } catch (e) {}
                const tried = new Set(framer.jobs.map(j => j.key));
                root.items = root.items.map(m => !(m.seasons ?? []).some(s => (s.episodes ?? []).some(e => tried.has(m.id + "|" + e.id))) ? m : Object.assign({}, m, {
                    seasons: m.seasons.map(s => Object.assign({}, s, {
                        episodes: (s.episodes ?? []).map(e => {
                            const k = m.id + "|" + e.id;
                            if (!tried.has(k))
                                return e;
                            // (No frame to be had: keep the picture, but don't try again.)
                            return got[k] ? Object.assign({}, e, { thumb: got[k], src: Object.assign({}, e.src ?? {}, { thumb: "frame" }) }) : Object.assign({}, e, { noFrame: true });
                        })
                    }))
                }));
                save.restart();
            }
        }
    }

    FileView {
        id: file

        path: root.dir + "/media.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const j = JSON.parse(text());
                root.items = Array.isArray(j?.items) ? j.items : [];
                root.review = Array.isArray(j?.review) ? j.review : [];
                root.ignored = Array.isArray(j?.ignored) ? j.ignored : [];
            } catch (e) {}
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }
}
