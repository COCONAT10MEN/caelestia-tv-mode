pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// What was played and where it stopped: ~/.local/share/caelestia-tv-mode/history.json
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

    function played(id: string): void {
        update(id, { lastPlayed: Math.floor(Date.now() / 1000) });
    }

    Timer {
        id: save

        interval: 500
        onTriggered: {
            Quickshell.execDetached(["mkdir", "-p", root.dir]);
            file.setText(JSON.stringify(root.items, null, 1));
        }
    }

    FileView {
        id: file

        path: root.dir + "/history.json"
        printErrors: false
        watchChanges: true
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
