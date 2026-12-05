pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The Watch library (movies and shows): ~/.local/share/caelestia-tv-mode/media.json
//   { "items": [{ id, kind: "movie" | "show", title, year, description, genres, cover,
//                 backdrop, runtime, source: "local" | "link", path | url,
//                 seasons: [{ number, episodes: [{ id, number, title, path | url,
//                                                  source, thumb, runtime }] }] }] }
// Entries are built by helpers/media.py; where you stopped lives in History.
Singleton {
    id: root

    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""
    readonly property string dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/caelestia-tv-mode"

    property var items: []
    property bool loaded: false
    // Adds still being built: [{ title, kind }]
    property var pending: []
    property string lastError: ""

    signal added(var entry)

    readonly property var movies: items.filter(m => m.kind === "movie")
    readonly property var shows: items.filter(m => m.kind === "show")

    function find(id: string): var {
        return root.items.find(m => m.id === id) ?? null;
    }

    function episodes(show: var): var {
        const out = [];
        for (const s of show?.seasons ?? [])
            for (const e of s.episodes)
                out.push(Object.assign({ season: s.number }, e));
        return out;
    }

    function epLabel(e: var): string {
        return qsTr("S%1 · E%2").arg(e.season).arg(e.number);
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
        const eps = root.episodes(show);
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
        if (isShow) {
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
        const sub = isShow ? [qsTr("Show"), seasons === 1 ? qsTr("1 season") : qsTr("%1 seasons").arg(seasons)] : [qsTr("Movie")].concat(m.year ? [String(m.year)] : []).concat([m.source === "link" ? qsTr("stream") : qsTr("local")]);
        return {
            id: m.id,
            type: "media",
            mediaKind: m.kind,
            kind: isShow ? qsTr("TV show") : qsTr("Movie"),
            badge: isShow ? qsTr("Show") : qsTr("Movie"),
            title: m.title,
            // No poster yet: a frame from the video, cropped to 2:3.
            cover: m.cover || m.backdrop || "",
            wideCover: m.backdrop || m.cover || "",
            hero: m.backdrop || "",
            sourceLabel: isShow ? root.mixedLabel(m) : (m.source === "link" ? qsTr("Stream link") : qsTr("Local file")),
            meta: meta.join(" · "),
            sub: sub.join(" · "),
            description: m.description || "",
            cta: cta,
            progress: prog,
            lastPlayed: isShow ? root.showLastPlayed(m) : History.lastPlayed(m.id),
            upNext: up,
            item: m
        };
    }

    // Movies and shows with something to pick up, most recent first.
    readonly property var continueItems: {
        const _ = History.items;
        const out = [];
        for (const m of root.items) {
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
                        start: fromStart || !h || h.watched ? 0 : (h.position ?? 0)
                    }],
                index: 0
            };
        }
        const eps = root.episodes(m);
        const start = episode ?? root.nextUp(m) ?? eps[0];
        const i = Math.max(0, eps.findIndex(e => e.id === start?.id));
        return {
            items: eps.map((e, k) => {
                const h = History.get(e.id);
                return {
                    id: e.id,
                    title: e.title,
                    subtitle: qsTr("%1 · Season %2 · Episode %3").arg(m.title).arg(e.season).arg(e.number),
                    badge: qsTr("E%1").arg(e.number),
                    source: root.sourceOf(e),
                    thumb: e.thumb ? "file://" + e.thumb : "",
                    start: (k === i && fromStart) || !h || h.watched ? 0 : (h.position ?? 0)
                };
            }),
            index: i
        };
    }

    // ------------------------------------------------------------------ editing

    function add(req: var): void {
        root.lastError = "";
        root.pending = root.pending.concat([{ title: req.title || qsTr("Adding…"), kind: req.kind }]);
        const p = builder.createObject(root, { request: req });
        p.running = true;
    }

    // New episodes into an existing show: same season numbers join, files and links
    // already there are skipped.
    function merge(showId: string, entry: var): void {
        const show = root.find(showId);
        if (!show) {
            root.put(entry);
            return;
        }
        const next = JSON.parse(JSON.stringify(show));
        const have = new Set(root.episodes(next).map(e => e.path || e.url));
        for (const s of entry.seasons ?? []) {
            let target = next.seasons.find(x => x.number === s.number);
            if (!target) {
                target = { number: s.number, episodes: [] };
                next.seasons.push(target);
            }
            for (const e of s.episodes)
                if (!have.has(e.path || e.url))
                    target.episodes.push(e);
            target.episodes.sort((a, b) => a.number - b.number);
        }
        next.seasons.sort((a, b) => a.number - b.number);
        const list = root.items.map(m => m.id === showId ? next : m);
        root.items = list;
        save.restart();
    }

    function remove(id: string): void {
        root.items = root.items.filter(m => m.id !== id);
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
            file.setText(JSON.stringify({ items: root.items }, null, 1));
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
            } catch (e) {}
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }
}
