pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The Watch library (movies and shows): ~/.local/share/caelestia-tv-mode/media.json
//   { "items": [{ id, type: "movie" | "show", title, year, source: "local" | "link",
//                 path, url, cover, backdrop, description, genres, runtime,
//                 seasons: [{ number, episodes: [{ id, number, title, path, url,
//                                                   thumb, runtime }] }] }] }
Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/caelestia-tv-mode"
    property var items: []

    // Movies and shows with something to pick up, newest first.
    readonly property var continueItems: []
}
