pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Where intros and credits are, for the player's Synced skips. TV mode looks them up
// itself (helpers/skips.py): IntroDB, TheIntroDB, SkipDB and AniSkip, and when they don't
// know an episode, by listening for the music it shares with another one. What's found is
// kept, the surest first, so each episode is only looked up once in a while.
// ~/.local/share/caelestia-tv-mode/skips.json
//   { "<episode or movie id>": { show, season, dur, at, heard, intro: [CHOICE], outro: [CHOICE],
//     pick: { intro, outro } } }   (CHOICE and its fields: helpers/skips.py)
Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/caelestia-tv-mode"
    property var data: ({})
    property bool loaded: false
    // [{ cmd, req, ids, done }]: one at a time, the video playing comes first.
    property var queue: []
    // Ids being looked up or listened to now.
    property var busy: []
    // A program that listening needs and isn't installed ("" when all is there).
    property string missing: ""

    readonly property real day: 86400000

    // What the helper needs to know about an episode ({ season, number, ... }) or a movie.
    // Seasons that are another show's on TMDB are asked for as that one.
    function ask(m: var, e: var): var {
        const page = m.id;
        if (e?.part) {
            m = Media.find(e.part) ?? m;
            e = Object.assign({}, e, { season: e.own });
        }
        const s = e ? (m.seasons ?? []).find(x => x.number === e.season) : null;
        const v = e ?? m;
        return {
            id: v.id, show: m.id, page: page, kind: m.kind, title: m.title ?? "", year: m.year ?? 0, tmdb: m.tmdb ?? 0, ids: m.ids ?? null,
            season: s?.tmdbSeason || (e?.season ?? 0), number: (e?.number ?? 0) + (s?.tmdbOffset ?? 0), own: e?.season ?? 0,
            // (Whole minutes are a rounded length from online, not this video's.)
            duration: (v.runtime ?? 0) % 60 ? v.runtime : 0, path: v.path ?? "", plugin: m.plugin ?? "", remote: v.remote ?? "",
            options: m.plugin ? SourcePlugins.optionsFor(m.plugin, m.id) : null
        };
    }

    function choices(id: string, kind: string): var {
        return root.data[id]?.[kind] ?? [];
    }

    // The one to use: yours if you picked one ("none": none of them), else the surest.
    function best(id: string, kind: string): var {
        const list = root.choices(id, kind);
        const pick = root.data[id]?.pick?.[kind] ?? "";
        return pick === "none" ? null : list.find(c => c.by.includes(pick)) ?? list[0] ?? null;
    }

    // Nothing for this one: where the others of its season have it, when they agree.
    function learned(show: string, season: int, id: string, kind: string, duration: real): var {
        if (root.data[id]?.pick?.[kind] === "none" || !(duration > 0))
            return null;
        const at = [];
        for (const k in root.data) {
            const x = root.data[k];
            const c = x.show === show && x.season === season && k !== id ? root.best(k, kind) : null;
            const long = c ? c.length || x.dur : 0;
            if (c && c.score >= 0.6 && (kind === "intro" || long > 0))
                at.push(kind === "intro" ? [c.start, c.end] : [duration - long + c.start, duration - long + c.end]);
        }
        const near = i => Math.max(...at.map(a => a[i])) - Math.min(...at.map(a => a[i])) <= 6;
        return at.length && near(0) && near(1) ? { start: at[0][0], end: Math.min(at[0][1], duration), length: 0, by: ["learned"], score: 0.4 } : null;
    }

    // Left / right through what was found, and "none of these".
    function cyclePick(id: string, kind: string, step: int): void {
        const keys = root.choices(id, kind).map(c => c.by[0]).concat(["none"]);
        const x = root.data[id];
        const now = x?.pick?.[kind] === "none" ? keys.length - 1 : Math.max(0, root.choices(id, kind).indexOf(root.best(id, kind)));
        root.put(id, { pick: Object.assign({}, x?.pick ?? {}, { [kind]: keys[(now + step + keys.length) % keys.length] }) });
    }

    function put(id: string, fields: var): void {
        root.data = Object.assign({}, root.data, { [id]: Object.assign({}, root.data[id] ?? {}, fields) });
        save.restart();
    }

    // A new match: its times were another season's.
    function forget(show: string): void {
        const d = {};
        for (const k in root.data)
            if (root.data[k].show !== show)
                d[k] = root.data[k];
        root.data = d;
        save.restart();
    }

    // Looks up an episode (and the one after it), then listens if that wasn't enough.
    // others: the rest of its season, nearest first.
    function want(a: var, duration: real, others: var): void {
        if (!root.loaded || !a || !SourcePlugins.pluginDir)
            return;
        const me = Object.assign({}, a, duration > 0 ? { duration: duration } : {});
        const next = others[0];
        const items = [me].concat(next ? [next] : []).filter(x => root.stale(x));
        if (items.length)
            root.add("find", { items: items, key: TvConfig.data.metadataKey ?? "" }, items);
        root.listen(me, others);
        // The next one too, so it's ready before its intro.
        if (next)
            root.listen(next, [me].concat(others.slice(1)));
    }

    // Every episode at once (Edit → Skips), a few at a time.
    property var pending: ({})
    function left(show: string): int {
        return root.pending[show] ?? 0;
    }
    function findAll(m: var): void {
        if (root.left(m.id))
            return;
        const all = m.kind === "show" ? Media.episodes(m).map(e => root.ask(m, e)) : [root.ask(m, null)];
        for (let i = 0; i < all.length; i += 6)
            root.add("find", { items: all.slice(i, i + 6), key: TvConfig.data.metadataKey ?? "" }, all.slice(i, i + 6));
        root.count();
    }
    function count(): void {
        const n = {};
        for (const q of root.queue.concat(proc.running && proc.asked ? [proc.asked] : []))
            if (q.cmd === "find")
                for (const x of q.items)
                    n[x.page] = (n[x.page] ?? 0) + 1;
        root.pending = n;
    }

    // Asked again now and then: people keep adding times.
    function stale(a: var): bool {
        const x = root.data[a.id];
        return !root.busy.includes(a.id) && !(x?.at > Date.now() - (x?.intro?.length && x?.outro?.length ? 60 : 2) * root.day);
    }

    function listen(a: var, others: var): void {
        const near = others.filter(o => o.show === a.show && o.own === a.own && o.id !== a.id).slice(0, 4);
        if (a.kind === "show" && near.length && TvConfig.data.skipListen !== false)
            root.add("listen", { item: a, others: near }, [a]);
    }

    // Is there anything to listen for? Files take two seconds; a stream has to be fetched,
    // so only for what no database is reasonably sure of.
    function unsure(a: var): bool {
        const x = root.data[a.id] ?? {};
        const least = a.path ? 0.9 : 0.6;
        return !(x.heard > Date.now() - 7 * root.day) && ["intro", "outro"].some(k => !((x[k]?.[0]?.score ?? 0) >= least));
    }

    function add(cmd: string, req: var, items: var): void {
        root.queue = root.queue.filter(q => q.cmd !== cmd || q.items[0].id !== items[0].id).concat([{ cmd: cmd, req: req, items: items }]);
        root.next();
    }

    // The video was closed: nothing more is fetched for it.
    function rest(): void {
        root.queue = [];
    }

    function next(): void {
        if (proc.running || !root.queue.length)
            return;
        const q = root.queue[0];
        root.queue = root.queue.slice(1);
        if (q.cmd === "listen" && !root.unsure(q.items[0])) {
            root.next();
            return;
        }
        const known = x => Object.assign({}, x, { known: { intro: root.choices(x.id, "intro"), outro: root.choices(x.id, "outro") } });
        const req = q.cmd === "find" ? Object.assign({}, q.req, { items: q.req.items.map(known) }) : { item: known(q.req.item), others: q.req.others.map(known) };
        root.busy = q.items.map(x => x.id);
        proc.asked = q;
        proc.request = JSON.stringify(req);
        proc.command = ["python3", "-I", SourcePlugins.pluginDir + "/helpers/skips.py", q.cmd];
        proc.running = true;
    }

    Process {
        id: proc

        property var asked: null
        property string request: ""

        stdinEnabled: true
        onStarted: {
            write(request + "\n");
            stdinEnabled = false;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                let times = null;
                try {
                    const r = JSON.parse(text);
                    times = r.times;
                    root.missing = r.missing ?? "";
                } catch (e) {}
                const q = proc.asked;
                for (const a of q.cmd === "find" ? q.items : [q.req.item].concat(q.req.others)) {
                    const t = times?.[a.id];
                    // (No answer at all, offline say: asked again next time.)
                    const mark = q.cmd === "find" ? { at: Date.now() } : a.id === q.items[0].id ? { heard: Date.now() } : {};
                    if (t)
                        root.put(a.id, Object.assign({ show: a.show, season: a.own, dur: a.duration || root.data[a.id]?.dur || 0, intro: t.intro, outro: t.outro }, mark));
                }
            }
        }
        onRunningChanged: {
            if (running)
                return;
            root.busy = [];
            root.count();
            stdinEnabled = true;
            Qt.callLater(root.next);
        }
    }

    Timer {
        id: save

        interval: 400
        onTriggered: {
            if (!root.loaded)
                return;
            Quickshell.execDetached(["mkdir", "-p", root.dir]);
            file.setText(JSON.stringify(root.data));
        }
    }

    FileView {
        id: file

        path: root.dir + "/skips.json"
        printErrors: false
        onLoaded: {
            try {
                root.data = JSON.parse(text()) ?? {};
            } catch (e) {}
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }
}
