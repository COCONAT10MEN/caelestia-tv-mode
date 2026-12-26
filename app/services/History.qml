pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// What was played and where it stopped, for the active profile:
// ~/.local/share/caelestia-tv-mode/history.json (yours) or history-<profile>.json
//   { "<item id>": { lastPlayed, position, duration, watched } }
Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/caelestia-tv-mode"
    property var items: ({})

    function get(id: string): var {
        return root.items[id] ?? null;
    }

    function lastPlayed(id: string): real {
        return root.items[id]?.lastPlayed ?? 0;
    }

    function progress(id: string): real {
        const h = root.items[id];
        if (!h || !h.duration || h.watched)
            return 0;
        return Math.max(0, Math.min(1, h.position / h.duration));
    }

    function update(id: string, fields: var): void {
        const all = Object.assign({}, root.items);
        all[id] = Object.assign({}, all[id] ?? {}, fields);
        root.items = all;
        save.restart();
    }

    // Progress made on another device (Link): { id: { position, duration, watched, at } }.
    // Only what's newer than ours counts. Returns the ids it changed.
    function merge(fresh: var): var {
        // The file isn't read yet: writing now would lose what's in it.
        if (!root.loaded) {
            root.early = Object.assign({}, root.early, fresh);
            return [];
        }
        const now = Math.floor(Date.now() / 1000), all = Object.assign({}, root.items), got = [];
        for (const id in fresh) {
            const p = fresh[id], at = Math.min(now, Math.floor(p?.at ?? 0));
            if (!(at > root.lastPlayed(id)))
                continue;
            all[id] = Object.assign({}, all[id] ?? {}, { lastPlayed: at, position: Number(p.position) || 0, duration: Number(p.duration) || 0, watched: !!p.watched });
            got.push(id);
        }
        if (got.length) {
            root.items = all;
            save.restart();
        }
        return got;
    }

    property bool loaded: false
    property var early: ({})
    onLoadedChanged: if (root.loaded) {
        const e = root.early;
        root.early = ({});
        root.merge(e);
    }

    // Write now (before switching profiles).
    function flush(): void {
        if (!save.running)
            return;
        save.stop();
        // Its own file object, so the profile switch right after can't redirect it.
        flushFile.path = file.path;
        flushFile.setText(JSON.stringify(root.items, null, 1));
    }

    FileView {
        id: flushFile

        printErrors: false
    }

    function write(): void {
        Quickshell.execDetached(["mkdir", "-p", root.dir]);
        file.setText(JSON.stringify(root.items, null, 1));
    }

    // Watched, or not any more. In order: what's up next is after the last one watched, or
    // the first one that isn't any more.
    function mark(ids: var, watched: bool): void {
        const now = Math.floor(Date.now() / 1000), all = Object.assign({}, root.items);
        ids.forEach((id, i) => all[id] = Object.assign({}, all[id] ?? {}, { lastPlayed: watched ? now - (ids.length - 1 - i) : now - i, position: 0, watched: watched }));
        root.items = all;
        save.restart();
    }

    function played(id: string): void {
        update(id, { lastPlayed: Math.floor(Date.now() / 1000) });
    }

    Timer {
        id: save

        interval: 500
        onTriggered: root.write()
    }

    FileView {
        id: file

        path: Profiles.historyPath
        printErrors: false
        watchChanges: true
        onPathChanged: {
            root.loaded = false;
            root.early = ({});
            root.items = ({});
        }
        onFileChanged: reload()
        onLoaded: {
            try {
                const j = JSON.parse(text());
                if (j && typeof j === "object")
                    root.items = j;
            } catch (e) {}
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }
}
