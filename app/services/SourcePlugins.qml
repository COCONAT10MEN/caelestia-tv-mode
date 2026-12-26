pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Source plugins (helpers/sources.py, docs/source-plugins.md): online libraries, each
// with its own tab in Watch. Their shows and movies look like library entries
// (Media.card works on them), with source: "plugin", plugin: <plugin id> and remote:
// <the plugin's own id>. Movies and shows stay apart: their own calls, and ids
// "src:<plugin>:movie:<id>" / "src:<plugin>:show:<id>", so the same id can be both. Adding one to the library keeps it with your local ones;
// downloading an episode gives it a path, and from then on it plays from the file.
Singleton {
    id: root

    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""
    readonly property var helper: ["python3", "-I", root.pluginDir + "/helpers/sources.py"]
    readonly property string downloadsDir: TvConfig.data.downloadsFolder || ((Quickshell.env("XDG_VIDEOS_DIR") || Quickshell.env("HOME") + "/Videos") + "/TV mode")
    // Where a download goes: your Movies / TV shows folder when set (as a folder you'd add,
    // and nothing new to look for: a file TV mode already has isn't picked up again),
    // otherwise the downloads folder, by source.
    function saveDir(kind: string, plugin: string): string {
        const d = (kind === "movie" ? TvConfig.data.moviesFolder : TvConfig.data.showsFolder) ?? "";
        return d ? d.replace(/\/$/, "") : root.downloadsDir + "/" + root.fileName(root.name(plugin));
    }

    // Installed: [{ id, name, icon, version, description, kinds: ["show", "movie"], dir }]
    property var list: []
    // Installed add-ons: the same, but they add to TV mode itself (no library, no tab).
    property var addons: []
    // Made for TV mode by its author, never installed until you add them (Settings →
    // Plugins). No git link yet: still being made, so it can't be added.
    property var official: [
        { id: "home-link", name: qsTr("Home Link"), icon: "devices", git: "", description: qsTr("Your phone, browsers and other PCs at home: watch, carry on where you stopped and control the TV") }
    ]

    // The official plugin as installed, or null. (By its link too: another plugin that
    // takes its id isn't it.)
    // (No link yet: a copy added from a folder counts.)
    function officialInstalled(o: var): var {
        return root.list.concat(root.addons).find(s => s.id === o.id && s.origin === o.git) ?? null;
    }

    // Folders that aren't sources: [{ dir, message }]
    property var problems: []
    // Each source's library as far as it's loaded:
    // { <id>: { items: [entry], next: { show: page, movie: page }, more, loading,
    //          error: { code, title, message } | null, stale: time } }
    property var catalogs: ({})
    // Downloads by video id (an episode's or a movie's): { progress: 0..1 | -1, error,
    // waiting, show, done / total (bytes; total 0 while unknown), speed (bytes/s), startedAt }
    property var downloads: ({})
    // One finished ("Sintel", "Blender Reels S1 E2"), for the notice.
    signal downloaded(string title, string show, string path, real size)
    property var queue: []
    // Entries being matched online right now (their ids).
    property var looking: []
    property string lastError: ""

    function source(id: string): var {
        return root.list.find(s => s.id === id) ?? null;
    }

    function name(id: string): string {
        return root.source(id)?.name ?? id;
    }

    function entryId(plugin: string, kind: string, remote: string): string {
        return "src:" + plugin + ":" + kind + ":" + remote;
    }

    function inLibrary(id: string): bool {
        return Media.viewOwn(id) !== null;
    }

    // What the source sent, as a library entry (episodes keep their ids for good: the
    // source's own, so history follows them whatever their numbers become).
    function toEntry(plugin: string, kind: string, it: var, full: bool): var {
        const id = root.entryId(plugin, kind, it.id);
        const e = {
            id: id, kind: kind, title: it.title, year: it.year, description: it.description,
            genres: it.genres, cover: it.cover, backdrop: it.backdrop, runtime: it.runtime,
            source: "plugin", plugin: plugin, remote: it.id, info: "source", seasonArt: 3
        };
        if (full)
            Object.assign(e, { options: it.options ?? [], trailer: it.trailer ?? "", intro: it.intro ?? "" });
        if (kind === "show") {
            e.seasons = (it.seasons ?? []).map(s => ({
                        number: s.number, name: s.name, poster: s.poster, backdrop: s.backdrop ?? "",
                        episodes: s.episodes.map(x => ({ id: id + "|" + x.id, remote: x.id, number: x.number, title: x.title || qsTr("Episode %1").arg(x.number), description: x.description, thumb: x.thumb, runtime: x.runtime, source: "plugin" }))
                    }));
            // From the library list: no seasons yet ("show" brings them).
            if (!full)
                e.partial = true;
        }
        return e;
    }

    // ------------------------------------------------------------------ settings and options

    // What the plugin is told: its settings, then the title's own options (by entry id;
    // an episode's is its show's).
    function optionsFor(plugin: string, titleId: string): var {
        return Object.assign({}, TvConfig.data.pluginSettings?.[plugin] ?? {}, titleId ? (TvConfig.data.pluginOptions?.[titleId.split("|")[0]] ?? {}) : {});
    }

    function chosen(o: var, value: string): string {
        return o.choices.find(c => c.id === value)?.label ?? o.choices.find(c => c.id === o.default)?.label ?? "";
    }

    // A plugin setting (Settings → Plugins): its library loads again with it.
    function setSetting(plugin: string, key: string, value: string): void {
        const all = Object.assign({}, TvConfig.data.pluginSettings ?? {});
        all[plugin] = Object.assign({}, all[plugin] ?? {}, { [key]: value });
        TvConfig.data.pluginSettings = all;
        TvConfig.save();
        if (root.catalogs[plugin])
            root.reload(plugin);
        root.searches = ({});
    }

    // One of a title's options (a language, a version ...).
    function setOption(titleId: string, key: string, value: string): void {
        const all = Object.assign({}, TvConfig.data.pluginOptions ?? {});
        all[titleId] = Object.assign({}, all[titleId] ?? {}, { [key]: value });
        TvConfig.data.pluginOptions = all;
        TvConfig.save();
    }

    // A title's options as page buttons ("Language: Dubbed"), and pressing one: the next
    // choice. (Bindings read TvConfig.data.pluginOptions, so labels follow.)
    function optionButtons(titleId: string, options: var): var {
        const picked = TvConfig.data.pluginOptions?.[titleId] ?? {};
        return (options ?? []).map(o => ({ id: "opt:" + o.id, label: o.label + ": " + root.chosen(o, picked[o.id] ?? o.default), icon: "tune" }));
    }

    // An option's choices as a button menu (ButtonMenu); then(): after one is picked.
    function optionMenu(titleId: string, options: var, key: string, then: var): var {
        const o = (options ?? []).find(x => "opt:" + x.id === key);
        if (!o)
            return { items: [] };
        const cur = TvConfig.data.pluginOptions?.[titleId]?.[o.id] ?? o.default;
        return {
            title: o.label,
            items: o.choices.map(c => ({ id: c.id, icon: "radio_button_unchecked", label: c.label, on: c.id === cur })),
            choose: pick => {
                if (pick === cur)
                    return;
                root.setOption(titleId, o.id, pick);
                then?.();
            }
        };
    }

    function nextOption(titleId: string, options: var, key: string): void {
        const o = (options ?? []).find(x => "opt:" + x.id === key);
        if (!o)
            return;
        const i = Math.max(0, o.choices.findIndex(c => c.id === (TvConfig.data.pluginOptions?.[titleId]?.[o.id] ?? o.default)));
        root.setOption(titleId, o.id, o.choices[(i + 1) % o.choices.length].id);
    }

    // ------------------------------------------------------------------ filters

    // The library's own tabs keep their filter beside the plugins'.
    readonly property string mine: ":library"

    // What a plugin's tab is narrowed to: "kind" ("" | "movie" | "show") is TV mode's own,
    // the rest are the plugin's filters (source.json), told to it with lists and search.
    function filtersFor(plugin: string): var {
        return TvConfig.data.pluginFilters?.[plugin] ?? {};
    }

    // The rows of the tab's Filter menu: [{ id, label, choices: [{ id, label }], default }].
    function filterRows(plugin: string): var {
        // Your own library's tabs (All, TV shows, Movies).
        if (plugin === root.mine) {
            const n = {};
            for (const m of Media.library)
                for (const g of m.genres ?? [])
                    n[g] = (n[g] ?? 0) + 1;
            return [{ id: "genre", label: qsTr("Genre"), default: "", choices: [{ id: "", label: qsTr("All genres") }].concat(Object.keys(n).sort((a, b) => n[b] - n[a] || a.localeCompare(b)).map(g => ({ id: g, label: g }))) },
                { id: "sort", label: qsTr("Sort"), default: "", choices: [{ id: "", label: qsTr("A to Z") }, { id: "new", label: qsTr("Newest first") }] }];
        }
        const s = root.source(plugin);
        if (!s)
            return [];
        const kind = s.kinds.length > 1 ? [{ id: "kind", label: qsTr("Show"), default: "", choices: [{ id: "", label: qsTr("Movies and TV shows") }, { id: "movie", label: qsTr("Movies") }, { id: "show", label: qsTr("TV shows") }] }] : [];
        // A plugin without a sort of its own gets TV mode's (of what's loaded, in WatchScreen).
        const own = (s.filters ?? []).some(f => f.id === "sort" || f.id === "order");
        const sort = own ? [] : [{ id: "tvsort", label: qsTr("Sort"), default: "", choices: [{ id: "", label: qsTr("As the site lists them") }, { id: "az", label: qsTr("A to Z") }, { id: "new", label: qsTr("Newest first") }, { id: "old", label: qsTr("Oldest first") }] }];
        return kind.concat(s.filters ?? [], sort);
    }

    function filterValue(plugin: string, row: var): string {
        return root.filtersFor(plugin)[row.id] ?? row.default;
    }

    // How many filters are set to something else than their default.
    function filtersOn(plugin: string): int {
        return root.filterRows(plugin).filter(r => root.filterValue(plugin, r) !== r.default).length;
    }

    // What they're set to, for the Filter button ("Movies · Japanese").
    function filterSummary(plugin: string): string {
        return root.filterRows(plugin).filter(r => root.filterValue(plugin, r) !== r.default).map(r => r.choices.find(c => c.id === root.filterValue(plugin, r))?.label ?? "").join(" · ");
    }

    // One step through a filter's choices; the tab loads again with it.
    function stepFilter(plugin: string, key: string, d: int): void {
        const r = root.filterRows(plugin).find(x => x.id === key);
        if (!r)
            return;
        const i = Math.max(0, r.choices.findIndex(c => c.id === root.filterValue(plugin, r)));
        const all = Object.assign({}, TvConfig.data.pluginFilters ?? {});
        all[plugin] = Object.assign({}, all[plugin] ?? {}, { [key]: r.choices[(i + d + r.choices.length) % r.choices.length].id });
        TvConfig.data.pluginFilters = all;
        TvConfig.save();
        // Emptied first, so nothing from before the change shows while it loads.
        // (TV mode's own sort needs no new load.)
        if (root.catalogs[plugin] && key !== "tvsort") {
            root.setCatalog(plugin, { items: [], next: {}, more: false });
            root.reload(plugin);
        }
        root.searches = ({});
    }

    // The plugin's own filters as they're told to it (not "kind").
    function listOptions(plugin: string): var {
        const f = Object.assign({}, root.filtersFor(plugin));
        delete f.kind;
        delete f.tvsort;
        return f;
    }

    function args(plugin: string, titleId: string, rest: var): var {
        // Lists and search (no title) get the tab's filters too.
        const o = Object.assign({}, titleId ? {} : root.listOptions(plugin), root.optionsFor(plugin, titleId));
        return ["call", plugin].concat(Object.keys(o).length ? ["--options", JSON.stringify(o)] : []).concat(rest);
    }

    // ------------------------------------------------------------------ search

    // Results by plugin and words: { "<plugin>\n<words>": { items, error, loading } }.
    property var searches: ({})

    function searchKey(plugin: string, words: string): string {
        return plugin + "\n" + words.trim().toLowerCase();
    }

    // The plugin's own search, online (only plugins with "search": true).
    function search(plugin: string, words: string): void {
        const key = root.searchKey(plugin, words);
        if (!words.trim() || root.searches[key])
            return;
        const set = v => {
            const s = Object.assign({}, root.searches);
            s[key] = v;
            root.searches = s;
        };
        set({ items: [], error: null, loading: true });
        root.call(root.args(plugin, "", ["search", words.trim()]), j => set({
                items: (j?.data?.items ?? []).map(it => root.toEntry(plugin, it.kind, it, false)),
                error: j?.ok ? null : (j?.error ?? null),
                loading: false
            }));
    }

    // ------------------------------------------------------------------ calls

    // done(reply): { ok, data, error, stale }; never throws, always answers.
    function call(args: var, done: var): void {
        if (!root.pluginDir) {
            done({ ok: false, error: { code: "failed", title: qsTr("Plugins aren't available here."), message: "" } });
            return;
        }
        const p = oneShot.createObject(root, { command: root.helper.concat(args) });
        p.finished.connect(done);
        p.running = true;
    }

    function refresh(then: var): void {
        root.call(["list"], j => {
            root.list = j?.sources ?? [];
            root.addons = j?.addons ?? [];
            root.problems = j?.problems ?? [];
            // Gone ones lose their tab's data.
            const keep = {};
            for (const s of root.list)
                if (root.catalogs[s.id])
                    keep[s.id] = root.catalogs[s.id];
            root.catalogs = keep;
            then?.();
        });
    }

    function setCatalog(id: string, fields: var): void {
        const c = Object.assign({}, root.catalogs);
        c[id] = Object.assign({ items: [], next: {}, more: false, loading: false, error: null, stale: 0 }, c[id] ?? {}, fields);
        root.catalogs = c;
    }

    // The plugin's library: the first page of its shows and its movies (again, with
    // fresh: true), or the next page of each that has more. Each page joins the end
    // (shows and movies taking turns), so what's on screen never moves.
    function loadCatalog(id: string, more: bool): void {
        const cur = root.catalogs[id];
        const only = root.filtersFor(id).kind ?? "";
        const kinds = (root.source(id)?.kinds ?? []).filter(k => (!only || k === only) && (!more || cur?.next?.[k]));
        if (cur?.loading || !kinds.length)
            return;
        if (!more && cur && !cur.error && cur.items.length && !cur.fresh)
            return;
        root.setCatalog(id, { loading: true });
        // The filters this load is for: changed meanwhile, it starts over with the new ones.
        const stamp = JSON.stringify(root.filtersFor(id));
        const got = {};
        for (const k of kinds) {
            root.call(root.args(id, "", [k + "s"].concat(more ? [String(cur.next[k])] : [])), j => {
                got[k] = j;
                if (Object.keys(got).length < kinds.length)
                    return;
                if (JSON.stringify(root.filtersFor(id)) !== stamp) {
                    root.setCatalog(id, { loading: false, fresh: true, error: null });
                    root.loadCatalog(id, false);
                    return;
                }
                const before = more ? (root.catalogs[id]?.items ?? []) : [];
                const seen = new Set(before.map(e => e.id));
                const lists = kinds.map(x => (got[x]?.data?.items ?? []).map(it => root.toEntry(id, x, it, false)));
                const items = [];
                for (let i = 0; i < Math.max(0, ...lists.map(l => l.length)); i++)
                    for (const l of lists)
                        if (l[i] && !seen.has(l[i].id))
                            items.push(l[i]);
                const next = Object.assign({}, more ? cur.next : {});
                for (const x of kinds)
                    next[x] = got[x]?.data ? (got[x].data.next ?? "") : (more ? next[x] : "");
                const failed = kinds.map(x => got[x]).filter(r => !r?.ok);
                const saved = failed.map(r => r?.stale ?? 0).filter(t => t);
                root.setCatalog(id, {
                    loading: false,
                    fresh: false,
                    items: before.concat(items),
                    next: next,
                    more: Object.values(next).some(v => v),
                    error: failed.length ? (failed[0]?.error ?? null) : null,
                    // The oldest saved copy shown, if any.
                    stale: saved.length ? Math.min(...saved) : 0
                });
            });
        }
    }

    // A plugin's own rows for its tab ("rows": true): { "<plugin>": { rows: [{ title,
    // items: [entry] }], loading, error } }. Asked once, again with reload().
    property var rows: ({})

    function loadRows(id: string): void {
        if (!root.source(id)?.rows || root.rows[id]?.loading || (root.rows[id] && !root.rows[id].fresh))
            return;
        const set = f => {
            const r = Object.assign({}, root.rows);
            r[id] = Object.assign({ rows: [], loading: false, error: null }, r[id] ?? {}, f);
            root.rows = r;
        };
        set({ loading: true, fresh: false });
        root.call(root.args(id, "", ["rows"]), j => set({
                loading: false,
                error: j?.ok ? null : (j?.error ?? null),
                rows: (j?.data?.rows ?? []).map(r => ({ title: r.title, items: r.items.map(it => root.toEntry(id, it.kind, it, false)) }))
            }));
    }

    function reload(id: string): void {
        if (root.rows[id]) {
            const r = Object.assign({}, root.rows);
            r[id] = Object.assign({}, r[id], { fresh: true });
            root.rows = r;
            root.loadRows(id);
        }
        root.setCatalog(id, { fresh: true, error: null });
        root.loadCatalog(id, false);
    }

    // One show or movie in full. done(entry | null, error, stale)
    function fetchItem(plugin: string, kind: string, remote: string, done: var): void {
        root.call(root.args(plugin, root.entryId(plugin, kind, remote), [kind, remote]), j => done(j?.data ? root.toEntry(plugin, kind, j.data, true) : null, j?.ok ? null : (j?.error ?? null), j?.stale ?? 0));
    }

    // Where to play a video from right now (kind: "movie" or "episode").
    // titleId: the movie's or the episode's id (for the title's options).
    // done({ url, headers, subtitles, intro } | null, error)
    function stream(plugin: string, kind: string, remote: string, done: var, titleId: string): void {
        root.call(root.args(plugin, titleId ?? "", ["stream", kind, remote]), j => done(j?.ok ? j.data : null, j?.ok ? null : (j?.error ?? { code: "failed", title: qsTr("That couldn't be played."), message: "" })));
    }

    // ------------------------------------------------------------------ library

    // Into your library, beside your local shows and movies. A show from the list (no
    // seasons yet) is fetched in full first. done(ok)
    function add(entry: var, done: var): void {
        if (root.inLibrary(entry.id)) {
            done?.(true);
            return;
        }
        if (!entry.partial && (entry.kind === "movie" || (entry.seasons ?? []).length)) {
            Media.put(Object.assign({}, entry, { added: Math.floor(Date.now() / 1000) }));
            root.setInfo(entry.id, "lookup", true);
            done?.(true);
            return;
        }
        root.fetchItem(entry.plugin, entry.kind, entry.remote, (full, error) => {
            if (!full || error) {
                root.lastError = error?.title ?? qsTr("That couldn't be added.");
                done?.(false);
                return;
            }
            Media.put(Object.assign({}, full, { added: Math.floor(Date.now() / 1000) }));
            root.setInfo(full.id, "lookup", true);
            done?.(true);
        });
    }

    // A show in your library, brought up to date with its source: new episodes join,
    // ones already there keep their downloads, and details you chose to get online stay.
    function sync(id: string): void {
        const m = Media.find(id);
        if (!m || m.source !== "plugin")
            return;
        root.fetchItem(m.plugin, m.kind, m.remote, full => {
            const cur = Media.find(id);
            if (!full || !cur)
                return;
            const old = {};
            for (const e of Media.episodes(cur))
                old[e.id] = e;
            const own = cur.info === "lookup";
            const videos = { options: full.options, trailer: full.trailer, intro: full.intro };
            const fields = own ? videos : Object.assign(videos, { title: full.title, year: full.year, description: full.description, genres: full.genres, cover: full.cover || cur.cover, backdrop: full.backdrop || cur.backdrop, runtime: full.runtime || cur.runtime });
            if (cur.kind === "show") {
                fields.seasons = (full.seasons ?? []).map(s => {
                    const was = (cur.seasons ?? []).find(x => x.number === s.number) ?? {};
                    return Object.assign({}, s, { named: was.named, postered: was.postered, origPoster: was.origPoster, backdropped: was.backdropped, origBackdrop: was.origBackdrop, backdropFor: was.backdropFor, backdrop: was.backdropped || !s.backdrop ? was.backdrop ?? "" : s.backdrop }, was.src ? { src: was.src } : {}, own || was.named ? { name: was.name || s.name } : {}, own || was.postered ? { poster: was.poster || s.poster } : {}, own ? { tmdbSeason: was.tmdbSeason, tmdbOffset: was.tmdbOffset } : {}, {
                        episodes: s.episodes.map(e => {
                            const o = old[e.id];
                            if (!o)
                                return e;
                            // Kept from before: the file, and online names if chosen.
                            return Object.assign({}, e, { path: o.path, subs: o.subs, thumb: o.path ? o.thumb : e.thumb, src: o.src, runtime: e.runtime || o.runtime || 0, sizes: o.sizes }, own ? { title: o.title, description: o.description || e.description } : {});
                        })
                    });
                });
                // Downloaded episodes the source no longer lists stay (the file is yours).
                for (const o of Object.values(old)) {
                    if (!o.path || Media.episodes({ seasons: fields.seasons }).some(e => e.id === o.id))
                        continue;
                    let s = fields.seasons.find(x => x.number === o.season);
                    if (!s) {
                        s = { number: o.season, episodes: [] };
                        fields.seasons.push(s);
                    }
                    s.episodes.push(Object.assign({}, o));
                }
                fields.seasons.sort((a, b) => a.number - b.number);
            }
            Media.refresh(id, fields);
            // Lengths and sizes of episodes not known yet, in the background.
            root.probe(Media.find(id));
            // New episodes on a looked-up show get their names and pictures too.
            if (own && Media.episodes({ seasons: fields.seasons ?? [] }).some(e => !old[e.id]))
                root.setInfo(id, "lookup", true);
        });
    }

    // Details from the source ("source"), or matched on TMDB / AniList / TVmaze like a
    // folder you add ("lookup"), with the match you picked ({ source, id, season }) if you
    // did. Done shows the error, if any, in lastError. Quiet (the automatic lookup when a
    // title is added): no match just keeps the source's details.
    function setInfo(id: string, mode: string, quiet: bool, pick: var, done: var): void {
        const m = Media.find(id);
        if (!m || root.looking.includes(id)) {
            done?.();
            return;
        }
        if (!quiet)
            root.lastError = "";
        if (mode === "source") {
            Media.update(id, { info: "source", tmdb: 0, ids: null, src: null, pick: null, suggest: null, infoChosen: !quiet });
            Skips.forget(id);
            root.sync(id);
            done?.();
            return;
        }
        root.looking = root.looking.concat([id]);
        // Looked up again (new episodes): the match you picked stays.
        const known = pick ?? (m.info === "lookup" ? m.pick : null) ?? null;
        const p = oneShot.createObject(root, { command: root.helper.concat(["lookup"]), request: root.lookupOf(m, known) });
        p.finished.connect(j => {
            root.looking = root.looking.filter(x => x !== id);
            const cur = Media.find(id);
            if (cur && !j?.ok) {
                // Tried again a day later (offline, or nothing matched yet).
                if (quiet)
                    Media.update(id, { lookupTried: Date.now() });
                else
                    root.lastError = j?.error ? (j.error.title + (j.error.message ? " " + j.error.message : "")) : qsTr("Nothing came back. Try again.");
            } else if (cur) {
                // One already in your library under another match: asked first.
                if (quiet && cur.info === "lookup" && !root.sameMatch(cur, j.data))
                    root.suggest(cur, j.data);
                else
                    root.applyLookup(cur, j.data, pick, quiet);
            }
            done?.();
        });
        p.running = true;
    }

    function lookupOf(m: var, pick: var): var {
        return { kind: m.kind, title: pick ? m.title : m.orig?.title ?? m.title, year: pick ? (m.year ?? 0) : (m.orig?.year ?? m.year ?? 0), runtime: m.runtime ?? 0, key: TvConfig.data.metadataKey ?? "", pick: pick, seasons: (m.seasons ?? []).map(s => ({ number: s.number, episodes: s.episodes.map(e => ({ number: e.number, title: e.title })) })) };
    }

    function applyLookup(cur: var, d: var, pick: var, quiet: bool): void {
        const first = d.seasons?.[String(cur.seasons?.[0]?.number)] ?? {};
        const fields = { info: "lookup", infoChosen: !quiet || !!cur.infoChosen, suggest: null, placeChecked: true, title: d.title || cur.title, year: d.year || cur.year, description: d.description || cur.description, genres: d.genres?.length ? d.genres : cur.genres, cover: d.cover || cur.cover, backdrop: d.backdrop || cur.backdrop, tmdb: d.tmdb || 0, ids: d.ids ?? null,
            src: Object.assign({}, d.src ?? {}, d.cover ? {} : { cover: "plugin:" + cur.plugin }, d.backdrop ? {} : { backdrop: "plugin:" + cur.plugin }) };
        if (pick)
            fields.pick = pick;
        const moved = !root.sameMatch(cur, d);
        if (cur.kind === "show")
            fields.seasons = cur.seasons.map(s => {
                const f = d.seasons?.[String(s.number)] ?? {};
                return Object.assign({}, s, { name: s.named ? s.name : f.name || (moved ? "" : s.name), poster: s.postered ? s.poster : f.poster || (moved ? "" : s.poster), tmdbSeason: f.tmdbSeason || 0, tmdbOffset: f.tmdbOffset || 0, backdrop: moved && !s.backdropped && s.backdropFor ? "" : s.backdrop, src: Object.assign({}, f.src ?? s.src, s.src?.backdrop ? { backdrop: s.src.backdrop, orig_backdrop: s.src.orig_backdrop } : {}), episodes: s.episodes.map(e => {
                            const fe = f.episodes?.[String(e.number)] ?? {};
                            // (Names only: an episode's picture is always a frame from it.)
                            return e.edited ? e : Object.assign({}, e, { title: fe.title || (moved ? qsTr("Episode %1").arg(e.number) : e.title), description: fe.description || (moved ? "" : e.description), src: fe.src ?? e.src });
                        }) });
            });
        Media.refresh(cur.id, fields);
        if (moved)
            Skips.forget(cur.id);
    }

    // ------------------------------------------------------------------ is it the right match?

    // The same show, and the same season of it?
    function sameMatch(m: var, d: var): bool {
        return (m.tmdb ?? 0) === (d.tmdb ?? 0) && (m.seasons ?? []).every(s => (s.tmdbSeason ?? 0) === (d.seasons?.[String(s.number)]?.tmdbSeason ?? 0));
    }

    // A better match for something in your library: kept as a suggestion (Edit → Match,
    // and a button on its page) until you take it or leave it. With "Online changes" off,
    // nothing is suggested.
    function suggest(m: var, d: var): void {
        const season = d.seasons?.["1"]?.tmdbSeason ?? 0;
        const key = d.tmdb + ":" + season;
        if (!season || TvConfig.data.libraryUpdates === "off" || m.suggestNo === key)
            Media.update(m.id, { placeChecked: true });
        else
            Media.update(m.id, { placeChecked: true, suggest: { key: key, pick: { source: "tmdb", id: d.tmdb, season: season, accuracy: 0 }, season: season, title: d.title, year: d.year || 0, name: d.seasons["1"].name || "", poster: d.seasons["1"].poster || "" } });
    }

    // Titles already here from before seasons were matched: looked at once, one at a time.
    function checkPlace(m: var): void {
        root.looking = root.looking.concat([m.id]);
        const p = oneShot.createObject(root, { command: root.helper.concat(["lookup"]), request: root.lookupOf(m, null) });
        p.finished.connect(j => {
            root.looking = root.looking.filter(x => x !== m.id);
            const cur = Media.find(m.id);
            if (!cur)
                return;
            if (j?.ok && !root.sameMatch(cur, j.data))
                root.suggest(cur, j.data);
            else
                Media.update(m.id, j?.ok ? { placeChecked: true } : { lookupTried: Date.now() });
        });
        p.running = true;
    }

    function takeSuggestion(id: string, take: bool): void {
        const m = Media.find(id);
        if (!m?.suggest)
            return;
        if (take)
            root.setInfo(id, "lookup", false, m.suggest.pick);
        else
            Media.update(id, { suggest: null, suggestNo: m.suggest.key });
    }

    // ------------------------------------------------------------------ downloads

    function fileName(s: string): string {
        return (s || "").replace(/[\/\\:*?"<>|]/g, " ").replace(/\s+/g, " ").trim().slice(0, 120) || "Video";
    }

    // Episodes (or the movie itself, with no list) to download. The show or movie joins
    // your library first: that's where the files go. quality: one of the labels the
    // source's stream offers ("" its own pick); left out, the last one picked for it.
    function download(entry: var, episodes: var, quality: var): void {
        // Combined shows: each one's from its own source.
        const from = Media.sources(entry);
        if (from.length !== 1 || from[0].id !== entry.id) {
            for (const p of from)
                if (p.source === "plugin")
                    root.download(p, episodes, quality);
            return;
        }
        const q = typeof quality === "string" ? quality : String(PlayerPrefs.all()["dl:" + entry.plugin] ?? "");
        root.add(entry, ok => {
            const m = ok ? Media.find(entry.id) : null;
            if (!m)
                return;
            const base = root.saveDir(m.kind, m.plugin) + "/" + root.fileName(m.title + (m.year ? " (" + m.year + ")" : ""));
            const wanted = m.kind === "movie" ? [m] : Media.episodes(m).filter(e => (episodes ?? []).some(x => x.id === e.id));
            const jobs = wanted.filter(v => !v.path && !root.downloads[v.id]).map(v => ({
                        key: v.id, show: m.id, plugin: m.plugin, kind: m.kind === "movie" ? "movie" : "episode", remote: v.remote, options: root.optionsFor(m.plugin, m.id), quality: q,
                        file: m.kind === "movie" ? base + "/" + root.fileName(m.title) : base + "/" + qsTr("Season %1").arg(v.season) + "/" + root.fileName(m.title + " - S" + String(v.season).padStart(2, "0") + "E" + String(v.number).padStart(2, "0") + (v.title ? " - " + v.title : ""))
                    }));
            if (!jobs.length)
                return;
            const d = Object.assign({}, root.downloads);
            for (const j of jobs)
                d[j.key] = { progress: 0, waiting: true, error: null, show: m.id };
            root.downloads = d;
            root.queue = root.queue.concat(jobs);
            root.nextDownload();
        });
    }

    // ------------------------------------------------------------------ lengths and sizes

    // Each plugin episode's (or movie's) length and size at each resolution, found in the
    // background (sources.py probe) and kept on it in the library: runtime (seconds) and
    // sizes ({ label: bytes }, "" the source's own pick). Titles not in the library keep
    // them here only. shortcut: sizes are probed once; re-probe if sources change files.
    property var probed: ({})
    property var probing: ({})

    function runtimeOf(v: var): real {
        return v?.runtime || root.probed[v?.id]?.runtime || 0;
    }

    function sizesOf(v: var): var {
        return v?.sizes ?? root.probed[v?.id]?.sizes ?? null;
    }

    function probe(m: var): void {
        const from = Media.sources(m);
        if (m && (from.length !== 1 || from[0].id !== m.id)) {
            for (const p of from)
                root.probe(p);
            return;
        }
        if (!m || m.source !== "plugin" || m.partial || root.probing[m.id] || !root.pluginDir)
            return;
        const list = m.kind === "movie" ? [m] : Media.episodes(m);
        const jobs = list.filter(v => v.remote && !v.path && !root.sizesOf(v)).map(v => ({ key: v.id, plugin: m.plugin, kind: m.kind === "movie" ? "movie" : "episode", remote: v.remote, options: root.optionsFor(m.plugin, m.id) }));
        if (!jobs.length)
            return;
        root.probing = Object.assign({}, root.probing, { [m.id]: true });
        const proc = prober.createObject(root, { command: root.helper.concat(["probe"]), showId: m.id, jobs: jobs });
        proc.running = true;
    }

    // What came in so far, into the library a few at a time.
    function keepProbed(showId: string, got: var): void {
        const p = Object.assign({}, root.probed);
        for (const k of Object.keys(got))
            p[k] = got[k];
        root.probed = p;
        const m = Media.find(showId);
        if (!m)
            return;
        if (m.kind === "movie") {
            const g = got[m.id];
            if (g)
                Media.update(m.id, { runtime: m.runtime || g.runtime, sizes: g.sizes });
            return;
        }
        Media.update(m.id, {
            seasons: (m.seasons ?? []).map(s => Object.assign({}, s, {
                episodes: s.episodes.map(e => got[e.id] ? Object.assign({}, e, { runtime: e.runtime || got[e.id].runtime, sizes: got[e.id].sizes }) : e)
            }))
        });
    }

    Component {
        id: prober

        Process {
            id: pr

            property string showId
            property var jobs: []
            property var got: ({})

            stdinEnabled: true
            onStarted: {
                write(JSON.stringify({ jobs: pr.jobs }) + "\n");
                stdinEnabled = false;
            }
            stdout: SplitParser {
                onRead: line => {
                    let m;
                    try {
                        m = JSON.parse(line);
                    } catch (e) {
                        return;
                    }
                    if (!m.key)
                        return;
                    pr.got[m.key] = { runtime: m.runtime || 0, sizes: m.sizes ?? {} };
                    if (!pr.flush.running)
                        pr.flush.start();
                }
            }
            onExited: {
                pr.flush.stop();
                root.keepProbed(pr.showId, pr.got);
                const p = Object.assign({}, root.probing);
                delete p[pr.showId];
                root.probing = p;
                pr.destroy();
            }

            // (A Process holds no children.)
            property Timer flush: Timer {
                interval: 2000
                onTriggered: {
                    root.keepProbed(pr.showId, pr.got);
                    pr.got = {};
                }
            }
        }
    }

    function setDownload(key: string, fields: var): void {
        const d = Object.assign({}, root.downloads);
        if (fields === null)
            delete d[key];
        else
            d[key] = Object.assign({}, d[key] ?? {}, fields);
        root.downloads = d;
    }

    // One waiting download out of the queue, or the one going (stopped; the next starts).
    function cancelOne(key: string): void {
        if (dl.jobs.some(j => j.key === key)) {
            dl.signal(15);
            return;
        }
        root.queue = root.queue.filter(j => j.key !== key);
        root.dropPart(root.downloads[key]);
        root.setDownload(key, null);
        root.keepPaused();
    }

    // The one going stops where it is; what's there already stays, and the next one starts.
    function pause(key: string): void {
        if (!root.downloads[key]?.pausable || !dl.jobs.some(j => j.key === key))
            return;
        root.setDownload(key, { paused: true, speed: 0 });
        dl.signal(10);
    }

    // A paused one goes on, before anything waiting.
    function resume(key: string): void {
        if (!root.downloads[key]?.paused)
            return;
        root.setDownload(key, { paused: false, waiting: true, t: 0 });
        root.moveToTop(key);
        root.keepPaused();
        root.nextDownload();
    }

    function dropPart(d: var): void {
        if (d?.paused && d.part)
            Quickshell.execDetached(["sh", "-c", 'rm -f -- "$1"; rmdir -- "${1%/*}" 2>/dev/null', "sh", d.part]);
    }

    // Paused ones are still there the next time TV mode opens.
    function keepPaused(): void {
        TvConfig.data.pausedDownloads = root.queue.filter(j => root.downloads[j.key]?.paused).map(j => {
            const d = root.downloads[j.key];
            return { job: j, progress: d.progress, done: d.done, total: d.total, part: d.part };
        });
        TvConfig.save();
    }

    function findPaused(): void {
        const d = Object.assign({}, root.downloads), old = (TvConfig.data.pausedDownloads ?? []).filter(x => x?.job?.key && !d[x.job.key]);
        for (const x of old)
            d[x.job.key] = { progress: x.progress, done: x.done, total: x.total, part: x.part, show: x.job.show, paused: true, pausable: true, error: null };
        root.downloads = d;
        root.queue = root.queue.concat(old.map(x => x.job));
    }

    Connections {
        target: TvConfig

        function onLoadedChanged(): void {
            root.findPaused();
        }
    }

    // A waiting download to the front of the queue: it's the next to go.
    function moveToTop(key: string): void {
        const j = root.queue.find(x => x.key === key);
        if (j)
            root.queue = [j].concat(root.queue.filter(x => x !== j));
    }

    // A failed one back in the queue.
    function retry(key: string): void {
        const d = root.downloads[key];
        const m = d ? Media.find(d.show) : null;
        if (!d?.error || !m)
            return;
        root.setDownload(key, null);
        root.download(m, m.kind === "movie" ? null : Media.episodes(m).filter(e => e.id === key));
    }

    function downloading(showId: string): bool {
        return Object.values(root.downloads).some(d => d.show === showId && !d.error);
    }

    // Stops everything waiting or going for a show (or everything, with "").
    function cancel(showId: string): void {
        root.queue = root.queue.filter(j => showId !== "" && j.show !== showId);
        const d = {};
        for (const [k, v] of Object.entries(root.downloads))
            if (showId !== "" && v.show !== showId)
                d[k] = v;
            else
                root.dropPart(v);
        root.downloads = d;
        root.keepPaused();
        if (dl.running && (showId === "" || dl.jobs.some(j => j.show === showId)))
            dl.signal(15);
    }

    function nextDownload(): void {
        const next = root.queue.find(j => !root.downloads[j.key]?.paused);
        if (dl.running || !next)
            return;
        // One at a time, in order (so each waiting one can still be moved or stopped).
        dl.jobs = [next];
        root.queue = root.queue.filter(j => j !== next);
        for (const j of dl.jobs)
            root.setDownload(j.key, { waiting: false });
        dl.running = true;
    }

    // The file of one you downloaded goes; it's streamed again from then on.
    function deleteDownload(path: string): void {
        let subs = [];
        const without = v => {
            if (v.path !== path)
                return v;
            subs = subs.concat((v.subs ?? []).filter(x => typeof x === "string"));
            return Object.assign({}, v, { path: "", subs: [] });
        };
        for (const m of Media.items)
            if (m.source === "plugin" && (m.path === path || Media.episodes(m).some(e => e.path === path)))
                Media.update(m.id, m.kind === "movie" ? { path: "", subs: without(m).subs } : { seasons: m.seasons.map(s => Object.assign({}, s, { episodes: s.episodes.map(without) })) });
        Quickshell.execDetached(["rm", "-f", "--", path].concat(subs));
    }

    function finished(key: string, path: string, subs: var, size: real): void {
        const job = dl.jobs.find(j => j.key === key);
        root.setDownload(key, null);
        const m = job ? Media.find(job.show) : null;
        if (!m)
            return;
        const s = (subs ?? []).map(x => x.path);
        if (m.kind === "movie") {
            Media.update(m.id, { path: path, subs: s });
            root.downloaded(m.title, m.id, path, size);
            return;
        }
        const ep = Media.episodes(m).find(e => e.id === key);
        root.downloaded(ep ? qsTr("%1 S%2 E%3").arg(m.title).arg(ep.season).arg(ep.number) : m.title, m.id, path, size);
        Media.update(m.id, { seasons: m.seasons.map(se => Object.assign({}, se, { episodes: se.episodes.map(e => e.id === key ? Object.assign({}, e, { path: path, subs: s }) : e) })) });
    }

    Process {
        id: dl

        property var jobs: []

        command: root.helper.concat(["download"])
        stdinEnabled: true
        onStarted: {
            write(JSON.stringify({ jobs: dl.jobs.map(j => ({ key: j.key, plugin: j.plugin, kind: j.kind, remote: j.remote, file: j.file, options: j.options, quality: j.quality, resume: j.resume === true })) }) + "\n");
            stdinEnabled = false;
        }
        stdout: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (m.e === "progress" && root.downloads[m.key]) {
                    // Bytes a second, smoothed over reads at least half a second apart.
                    const was = root.downloads[m.key];
                    const now = Date.now();
                    const f = { progress: m.progress, done: m.done ?? 0, total: m.total ?? 0, startedAt: was.startedAt ?? now, part: m.part ?? "", pausable: m.pause === true };
                    const dt = (now - (was.t ?? now)) / 1000;
                    if (!was.t || dt >= 0.5) {
                        f.speed = was.t && f.done >= (was.sampled ?? 0) ? Math.round(((f.done - was.sampled) / dt) * 0.5 + (was.speed ?? 0) * 0.5) : 0;
                        f.t = now;
                        f.sampled = f.done;
                    }
                    root.setDownload(m.key, f);
                } else if (m.e === "done") {
                    root.finished(m.key, m.path, m.subs, m.size ?? 0);
                }
                else if (m.e === "error" && root.downloads[m.key])
                    root.setDownload(m.key, { error: m.error, progress: 0 });
            }
        }
        onExited: {
            // Cut short (stopped, or the helper died): what didn't finish goes.
            // (Paused: back in the queue, to go on with.)
            for (const j of dl.jobs) {
                const d = root.downloads[j.key];
                if (d?.paused) {
                    root.queue = [Object.assign({}, j, { resume: true })].concat(root.queue);
                    root.keepPaused();
                } else if (d && !d.error) {
                    root.setDownload(j.key, null);
                }
            }
            dl.jobs = [];
            dl.stdinEnabled = true;
            Qt.callLater(root.nextDownload);
        }
    }

    // ------------------------------------------------------------------ installing

    // A folder (or a git link) with a source.json. done(ok, message)
    function install(from: string, done: var): void {
        root.call(["install", from], j => {
            root.refresh(() => j?.id === "home-link" && Link.added());
            done?.(!!j?.ok, j?.ok ? qsTr("%1 added").arg(j.name) : (j?.error ? j.error.title + (j.error.message ? " " + j.error.message : "") : qsTr("That couldn't be added.")));
        });
    }

    // Again from the git link it was added from; its tab loads again.
    function update(id: string, done: var): void {
        root.call(["update", id], j => {
            root.refresh(() => j?.ok && id === "home-link" && Link.added());
            if (j?.ok && root.source(id)) {
                root.setCatalog(id, { items: [], next: {}, more: false });
                root.reload(id);
            }
            done?.(!!j?.ok, j?.ok ? (j.from === j.to ? qsTr("%1 is up to date (%2)").arg(j.name).arg(j.to || "?") : qsTr("%1 updated: %2 → %3").arg(j.name).arg(j.from || "?").arg(j.to || "?")) : (j?.error ? j.error.title + (j.error.message ? " " + j.error.message : "") : qsTr("That couldn't be updated.")));
        });
    }

    // To the trash (it may hold a login of its own). What you added from it stays in
    // your library, as do the files you downloaded.
    function remove(id: string, done: var): void {
        // Its service stops first.
        if (id === "home-link" && !Link.removing) {
            Link.remove(() => root.remove(id, done));
            return;
        }
        // Only its own downloads stop.
        for (const show of new Set(Object.values(root.downloads).map(d => d.show)))
            if (show.startsWith("src:" + id + ":"))
                root.cancel(show);
        root.call(["remove", id], j => {
            root.refresh(() => Link.removing = false);
            done?.(!!j?.ok, j?.ok ? "" : (j?.error?.title ?? "") + " " + (j?.error?.message ?? ""));
        });
    }

    Component.onCompleted: {
        root.refresh();
        if (TvConfig.loaded)
            root.findPaused();
    }

    // A failure says so for a while, then goes.
    onLastErrorChanged: if (root.lastError) clearError.restart()

    // Shows and movies you added from a source that never got matched online (added
    // before this, or offline then): looked up quietly, one at a time, unless you chose
    // the source's own details.
    Timer {
        interval: 20000
        repeat: true
        // (Not under a game or a video.)
        running: Media.loaded && root.looking.length === 0 && TvState.onScreen && !Player.running
        onTriggered: {
            const m = Media.items.find(x => x.source === "plugin" && x.info !== "lookup" && !x.infoChosen && Date.now() - (x.lookupTried ?? 0) > 86400000);
            if (m) {
                root.setInfo(m.id, "lookup", true);
                return;
            }
            const old = TvConfig.data.libraryUpdates === "off" ? null : Media.items.find(x => x.source === "plugin" && x.info === "lookup" && x.kind === "show" && x.seasons?.length === 1 && !x.placeChecked && !x.pick && Date.now() - (x.lookupTried ?? 0) > 86400000);
            if (old)
                root.checkPlace(old);
        }
    }

    Timer {
        id: clearError

        interval: 7000
        onTriggered: root.lastError = ""
    }

    Component {
        id: oneShot

        Process {
            id: proc

            property var request: null

            signal finished(var reply)

            stdinEnabled: proc.request !== null
            onStarted: {
                if (proc.request !== null) {
                    write(JSON.stringify(proc.request) + "\n");
                    stdinEnabled = false;
                }
            }
            stdout: StdioCollector {
                onStreamFinished: {
                    let j = null;
                    try {
                        j = JSON.parse(text.trim().split("\n").pop());
                    } catch (e) {}
                    proc.finished(j ?? { ok: false, error: { code: "failed", title: qsTr("Something went wrong."), message: "" } });
                    proc.destroy();
                }
            }
        }
    }
}
