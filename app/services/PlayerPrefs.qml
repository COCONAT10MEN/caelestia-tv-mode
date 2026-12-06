pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The player's settings: per show (or movie) and for every video.
// ~/.local/share/caelestia-tv-mode/player.json
//   { "all": { volume, subScale, night },
//     "shows": { "<show or movie id>": { introSkip, audioLang, subLang, subsOff, subDelay, audioDelay, subScale } } }
Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/caelestia-tv-mode"
    property var data: ({ all: {}, shows: {} })
    property bool loaded: false

    function show(id: string): var {
        return root.data.shows?.[id] ?? {};
    }

    function all(): var {
        return root.data.all ?? {};
    }

    function setShow(id: string, fields: var): void {
        if (!id)
            return;
        const d = Object.assign({ all: {}, shows: {} }, root.data);
        d.shows = Object.assign({}, d.shows);
        d.shows[id] = Object.assign({}, d.shows[id] ?? {}, fields);
        root.data = d;
        save.restart();
    }

    function setAll(fields: var): void {
        const d = Object.assign({ all: {}, shows: {} }, root.data);
        d.all = Object.assign({}, d.all ?? {}, fields);
        root.data = d;
        save.restart();
    }

    Timer {
        id: save

        interval: 400
        onTriggered: {
            if (!root.loaded)
                return;
            Quickshell.execDetached(["mkdir", "-p", root.dir]);
            file.setText(JSON.stringify(root.data, null, 1));
        }
    }

    FileView {
        id: file

        path: root.dir + "/player.json"
        printErrors: false
        onLoaded: {
            try {
                const j = JSON.parse(text());
                root.data = { all: j.all ?? {}, shows: j.shows ?? {} };
            } catch (e) {}
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }
}
