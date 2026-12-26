pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Everything downloading, in one list: Steam installing or updating a game (read from its
// app manifests by helpers/library.py, every few seconds while the Downloads page is
// open, every 20 s otherwise) and TV mode's own downloads from source plugins
// (SourcePlugins.downloads, one row per show or movie).
Singleton {
    id: root

    // Steam: [{ appid, title, kind: install|update, state: downloading|paused|queued, done,
    // total, speed (bytes/s), cover }]
    property var steam: []
    // The Downloads page is open: Steam is read more often.
    property bool watching: false
    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""

    // TV mode's own, one row per episode or movie, in the order they go (the one going,
    // the queue, then any that failed): [{ type: "own", key, show, title, label, cover,
    // backdrop, source, state: downloading|queued|failed, progress, done, total (bytes, 0
    // while unknown), speed (bytes/s), error }]
    readonly property var own: {
        const d = SourcePlugins.downloads;
        const keys = Object.keys(d);
        const order = [...new Set(keys.filter(k => !d[k].waiting && !d[k].error && !d[k].paused).concat(SourcePlugins.queue.map(j => j.key).filter(k => d[k] && !d[k].error)).concat(keys.filter(k => d[k].waiting && !d[k].error)).concat(keys.filter(k => d[k].error)))];
        const shows = {};
        return order.map(k => {
            const v = d[k];
            const m = shows[v.show] !== undefined ? shows[v.show] : (shows[v.show] = Media.find(v.show) ?? null);
            const ep = m?.kind === "show" ? Media.episodes(m).find(e => e.id === k) : null;
            return {
                type: "own",
                key: k,
                show: v.show,
                title: m?.title ?? qsTr("Video"),
                label: ep ? qsTr("S%1 E%2").arg(ep.season).arg(ep.number) + (ep.title ? " · " + ep.title : "") : (m?.kind === "movie" ? qsTr("Movie") : ""),
                cover: m?.cover ?? "",
                backdrop: ep?.thumb || m?.backdrop || m?.cover || "",
                source: m?.plugin ? (SourcePlugins.name(m.plugin) || "") : "",
                pausable: v.pausable === true,
                state: v.error ? "failed" : v.paused ? "paused" : v.waiting ? "queued" : "downloading",
                progress: Math.max(0, v.progress ?? 0),
                done: v.done ?? 0,
                total: v.total ?? 0,
                speed: v.speed ?? 0,
                error: v.error ?? null
            };
        });
    }

    // Steam's queue, controlled through Steam itself (helpers/steam_ctl.py). Linked once
    // Steam has started with control turned on.
    property bool steamLinked: false
    // Steam is paused: "tv" while TV mode's own download goes first (one at a time),
    // "you" when paused from the Downloads page; "" when it's free to go.
    property string steamPause: ""
    readonly property bool ownMoving: root.own.some(o => o.state === "downloading")

    // shortcut: Steam's manifests don't say when its downloads are suspended, so a pause
    // is shown from steamPause; a pause made in Steam itself shows once Steam marks it.
    readonly property var steamRows: root.steam.map(s => Object.assign({ type: "steam" }, s, s.state === "downloading" && root.steamPause ? { state: root.steamPause === "tv" ? "queued" : "paused", speed: 0 } : {})).sort((a, b) => root.rank(a) - root.rank(b))

    function rank(s: var): int {
        return s.state === "downloading" ? 0 : s.state === "paused" ? 1 : 2;
    }

    // The one download shown as going (TV mode's own first, else Steam's, paused or not),
    // and everything else, up next: TV mode's queue, Steam's other games, then any that
    // failed.
    readonly property var all: root.own.filter(o => o.state !== "failed").concat(root.steamRows).concat(root.own.filter(o => o.state === "failed"))
    readonly property var active: root.all.length && (root.all[0].state === "downloading" || root.all[0].state === "paused" && (root.all[0].type === "own" || root.steamPause === "you")) ? [root.all[0]] : []
    readonly property var waiting: root.all.slice(root.active.length)
    readonly property bool moving: root.all.some(o => o.state === "downloading")

    // Runs helpers/steam_ctl.py ARGS; done({ok, error} or status).
    function steamCtl(args: var, done: var): void {
        if (!root.pluginDir || !Launchers.present)
            return;
        const p = ctl.createObject(root, { command: ["python3", "-I", root.pluginDir + "/helpers/steam_ctl.py"].concat(args) });
        p.finished.connect(j => {
            if (j?.error === "notConnected")
                root.steamLinked = false;
            if (done)
                done(j ?? {});
        });
        p.running = true;
    }

    // One at a time: Steam waits while TV mode's own download runs, and goes on after.
    function balance(): void {
        if (!TvConfig.data.steamControl)
            return;
        if (root.ownMoving && root.steamPause === "" && root.steam.some(s => s.state === "downloading")) {
            root.steamPause = "tv";
            root.steamCtl(["pause"], j => {
                if (!j.ok && root.steamPause === "tv")
                    root.steamPause = "";
            });
        } else if (!root.ownMoving && root.steamPause === "tv") {
            root.steamPause = "";
            root.steamCtl(["resume"], null);
        }
    }

    onOwnMovingChanged: root.balance()
    onWatchingChanged: if (root.watching) root.measure()

    Connections {
        target: TvConfig.data

        function onSteamControlChanged(): void {
            root.steamCtl([TvConfig.data.steamControl ? "enable" : "disable"], null);
        }
    }

    Component.onCompleted: {
        if (TvConfig.data.steamControl)
            root.steamCtl(["enable"], null);
    }

    Component {
        id: ctl

        Process {
            id: p

            signal finished(var j)

            stdout: StdioCollector {
                onStreamFinished: {
                    let j = null;
                    try {
                        j = JSON.parse(text.trim().split("\n").pop());
                    } catch (e) {}
                    p.finished(j);
                    p.destroy();
                }
            }
        }
    }

    readonly property int count: root.steam.length + root.own.length
    // Something is actually moving (not paused or waiting): the PC shouldn't go to sleep.
    readonly property bool busy: root.moving

    // A download is done ("Sintel", "Steam · Marvel Rivals is updated").
    signal finished(string text, string icon)

    // What finished before, newest first (for the whole PC, not per profile):
    // [{ title, type: own|steam, kind (Steam: install|update), cover, time (ms), and for
    // TV mode's own: source, path (where it went), size (bytes) }]
    property var history: []
    readonly property string historyPath: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/caelestia-tv-mode/downloads.json"

    function remember(entry: var): void {
        root.history = [Object.assign({ time: Date.now() }, entry)].concat(root.history).slice(0, 100);
        Quickshell.execDetached(["mkdir", "-p", root.historyPath.replace(/\/[^/]*$/, "")]);
        historyFile.setText(JSON.stringify(root.history, null, 1));
    }

    function forget(index: int): void {
        root.history = root.history.filter((_, i) => i !== index);
        historyFile.setText(JSON.stringify(root.history, null, 1));
    }

    // A finished one's file off the disk, and it off the list.
    function deleteFile(index: int): void {
        const path = root.history[index]?.path;
        if (path)
            SourcePlugins.deleteDownload(path);
        root.forget(index);
        Qt.callLater(root.measure);
    }

    // What your downloads take up (bytes; -1 while it isn't known), when the page opens.
    property real used: -1
    function measure(): void {
        const files = [];
        for (const m of Media.items)
            if (m.source === "plugin")
                files.push(...[m].concat(Media.episodes(m)).map(v => v.path).filter(p => p));
        du.command = ["du", "-cb", "--"].concat(files);
        if (files.length)
            du.running = true;
        else
            root.used = 0;
    }

    Process {
        id: du

        stdout: StdioCollector {
            onStreamFinished: root.used = Number((text.trim().split("\n").pop() ?? "").split("\t")[0]) || 0
        }
    }

    function clearHistory(): void {
        root.history = [];
        historyFile.setText("[]");
    }

    FileView {
        id: historyFile

        path: root.historyPath
        printErrors: false
        onLoaded: {
            try {
                const j = JSON.parse(text());
                if (Array.isArray(j))
                    root.history = j;
            } catch (e) {}
        }
    }

    // Bytes seen last time per appid, for the speed.
    property var last: ({})

    function refresh(): void {
        // (Only Steam's are read: TV mode's own come from SourcePlugins.)
        if (proc.running || !root.pluginDir || !Launchers.present)
            return;
        const was = root.steam.map(s => s.appid).join(",");
        proc.command = ["python3", "-I", root.pluginDir + "/helpers/library.py", "downloads"].concat(was ? ["--was", was] : []);
        proc.running = true;
        if (TvConfig.data.steamControl && (root.watching || root.steamPause))
            root.steamCtl(["status"], j => root.steamLinked = !!j.connected);
    }

    // "4 min left" from bytes to go and the speed ("" when it can't tell).
    function left(done: real, total: real, speed: real): string {
        if (!(total > done) || !(speed > 0))
            return "";
        const s = (total - done) / speed;
        if (s < 60)
            return qsTr("under a minute left");
        if (s < 3600)
            return qsTr("%1 min left").arg(Math.ceil(s / 60));
        return qsTr("%1 h %2 min left").arg(Math.floor(s / 3600)).arg(Math.round((s % 3600) / 60));
    }

    function size(b: real): string {
        if (b >= 1e9)
            return qsTr("%1 GB").arg((b / 1e9).toFixed(1));
        if (b >= 1e6)
            return qsTr("%1 MB").arg(Math.round(b / 1e6));
        return qsTr("%1 KB").arg(Math.max(0, Math.round(b / 1e3)));
    }

    Process {
        id: proc

        stdout: StdioCollector {
            onStreamFinished: {
                let j;
                try {
                    j = JSON.parse(text);
                } catch (e) {
                    return;
                }
                const now = Date.now();
                const last = {};
                for (const id of j.finished ?? []) {
                    const g = Library.games.find(x => x.appid === id);
                    const was = root.steam.find(x => x.appid === id);
                    const name = g?.title ?? was?.title;
                    root.finished(qsTr("%1 is ready to play").arg(name || qsTr("Your game")), "sports_esports");
                    root.remember({ title: name || qsTr("A game"), type: "steam", kind: was?.kind ?? "update", cover: g?.cover ?? was?.cover ?? "" });
                }
                root.steam = (j.steam ?? []).map(s => {
                    const before = root.last[s.appid];
                    let speed = 0;
                    if (before && s.state === "downloading" && s.done >= before.done && now > before.t)
                        // Smoothed, so it doesn't jump around between reads.
                        speed = Math.round(((s.done - before.done) / ((now - before.t) / 1000)) * 0.6 + (before.speed ?? 0) * 0.4);
                    last[s.appid] = { done: s.done, t: now, speed: speed };
                    const g = Library.games.find(x => x.appid === s.appid);
                    return Object.assign({}, s, { speed: speed, cover: g?.cover ?? "", backdrop: g?.hero || "" });
                });
                root.last = last;
                root.balance();
            }
        }
    }

    Timer {
        running: TvState.onScreen
        repeat: true
        triggeredOnStart: true
        interval: root.watching ? 3000 : 20000
        onTriggered: root.refresh()
    }

    Connections {
        target: SourcePlugins

        function onDownloaded(title: string, show: string, path: string, size: real): void {
            root.finished(qsTr("%1 is downloaded").arg(title), "download_done");
            const m = Media.find(show);
            root.remember({ title: title, type: "own", cover: m?.cover ?? "", source: m ? SourcePlugins.name(m.plugin) : "", path: path, size: size });
        }
    }
}
