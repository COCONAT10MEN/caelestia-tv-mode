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

    // TV mode's own: [{ show, title, cover, count, current: { label, progress }, waiting, error }]
    readonly property var own: {
        const groups = {};
        for (const [key, d] of Object.entries(SourcePlugins.downloads)) {
            const g = groups[d.show] ?? (groups[d.show] = { show: d.show, items: [] });
            g.items.push(Object.assign({ key: key }, d));
        }
        return Object.values(groups).map(g => {
            const m = Media.find(g.show);
            const going = g.items.find(i => !i.waiting && !i.error);
            const ep = going && m?.kind === "show" ? Media.episodes(m).find(e => e.id === going.key) : null;
            return {
                show: g.show,
                title: m?.title ?? qsTr("Video"),
                source: m ? SourcePlugins.name(m.plugin) : "",
                cover: m?.cover ?? "",
                count: g.items.length,
                current: going ? { label: ep ? qsTr("S%1 E%2").arg(ep.season).arg(ep.number) : "", progress: going.progress } : null,
                error: g.items.find(i => i.error)?.error ?? null
            };
        });
    }

    readonly property int count: root.steam.length + root.own.length
    // Something is actually moving (not paused or waiting): the PC shouldn't go to sleep.
    readonly property bool busy: root.steam.some(s => s.state === "downloading") || root.own.some(o => o.current !== null)

    // A download is done ("Sintel", "Steam · Marvel Rivals is updated").
    signal finished(string text, string icon)

    // What finished before, newest first (for the whole PC, not per profile):
    // [{ title, type: own|steam, kind (Steam: install|update), cover, time (ms) }]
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
        if (proc.running || !root.pluginDir)
            return;
        const was = root.steam.map(s => s.appid).join(",");
        proc.command = ["python3", "-I", root.pluginDir + "/helpers/library.py", "downloads"].concat(was ? ["--was", was] : []);
        proc.running = true;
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
                    return Object.assign({}, s, { speed: speed, cover: g?.cover ?? "" });
                });
                root.last = last;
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

        function onDownloaded(title: string, show: string): void {
            root.finished(qsTr("%1 is downloaded").arg(title), "download_done");
            const m = Media.find(show);
            root.remember({ title: title, type: "own", cover: m?.cover ?? "", source: m ? SourcePlugins.name(m.plugin) : "" });
        }
    }
}
