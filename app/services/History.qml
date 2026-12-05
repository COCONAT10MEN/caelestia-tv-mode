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
        onPathChanged: root.items = ({})
        onFileChanged: reload()
        onLoaded: {
            try {
                const j = JSON.parse(text());
                if (j && typeof j === "object")
                    root.items = j;
            } catch (e) {}
        }
    }
}
