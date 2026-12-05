pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Your own edits to games and apps that come from elsewhere (Steam, ATLauncher, desktop
// apps): ~/.local/share/caelestia-tv-mode/overrides.json
//   { "<item id>": { title, cover, hero, description } }
// They change only how TV mode shows the item. Steam, ATLauncher and the app itself are
// never touched, and "Reset" brings back what they say.
Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/caelestia-tv-mode"
    property var items: ({})

    function get(id: string): var {
        return root.items[id] ?? null;
    }

    function has(id: string): bool {
        const o = root.items[id];
        return !!o && Object.keys(o).length > 0;
    }

    // The item as TV mode shows it: your edits on top, the original kept for Reset.
    function apply(x: var): var {
        const o = root.items[x?.id ?? ""];
        if (!o || Object.keys(o).length === 0)
            return x;
        const out = Object.assign({}, x, { edited: true });
        for (const k of ["title", "cover", "hero", "description"])
            if (o[k])
                out[k] = o[k];
        return out;
    }

    function set(id: string, fields: var): void {
        const next = Object.assign({}, root.items);
        const cur = Object.assign({}, next[id] ?? {});
        for (const k in fields) {
            if (fields[k] === "" || fields[k] === null || fields[k] === undefined)
                delete cur[k];
            else
                cur[k] = fields[k];
        }
        if (Object.keys(cur).length)
            next[id] = cur;
        else
            delete next[id];
        root.items = next;
        save.restart();
    }

    function reset(id: string): void {
        const next = Object.assign({}, root.items);
        delete next[id];
        root.items = next;
        save.restart();
    }

    Timer {
        id: save

        interval: 250
        onTriggered: {
            Quickshell.execDetached(["mkdir", "-p", root.dir]);
            file.setText(JSON.stringify(root.items, null, 1));
        }
    }

    FileView {
        id: file

        path: root.dir + "/overrides.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const j = JSON.parse(text());
                root.items = j && typeof j === "object" ? j : {};
            } catch (e) {}
        }
    }
}
