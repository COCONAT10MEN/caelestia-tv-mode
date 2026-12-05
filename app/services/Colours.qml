pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// TV mode's colours. Same names and API as Caelestia's own Colours service (so its logo
// and animation components work unchanged), but self-contained: it reads the scheme
// Caelestia writes (~/.local/state/caelestia/scheme.json) and never talks to KWin.
//
//   palette  - what the UI draws with: the desktop scheme, or, with dynamic colour on,
//              a palette generated from the focused item's backdrop (Caelestia's own
//              generator, `caelestia wallpaper -p`), fading over about 600 ms
//   base     - always the desktop scheme
Singleton {
    id: root

    readonly property string statePath: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/caelestia/scheme.json"
    readonly property string cachePath: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/caelestia-tv-mode/palettes.json"

    // Caelestia's components read these.
    property bool switchingTheme: false
    readonly property bool light: baseMode === "light"
    readonly property alias palette: live
    readonly property alias base: basePalette

    property string baseMode: "dark"
    property var baseColours: ({})
    property var accentColours: null
    // The image the accent was (or is being) made from.
    property string accentSource: ""
    property int fadeMs: 600

    property var cache: ({})
    property string wanted: ""
    property string running: ""

    /// Use `source` (a file path or file:// URL) for the accent; "" goes back to the
    /// desktop scheme. Calls made while focus moves quickly settle on the last one.
    function accentFrom(source: string, slow: bool): void {
        root.fadeMs = slow ? 2400 : 600;
        const path = String(source || "").replace(/^file:\/\//, "");
        root.wanted = path;
        settle.restart();
    }

    function apply(): void {
        const path = root.wanted;
        if (!TvConfig.dynamicColour || path === "") {
            root.accentSource = "";
            root.accentColours = null;
            return;
        }
        if (root.cache[path]) {
            root.accentSource = path;
            root.accentColours = root.cache[path];
            return;
        }
        if (!gen.running) {
            root.running = path;
            gen.command = ["caelestia", "wallpaper", "-p", path, "-N"];
            gen.running = true;
        }
    }

    Timer {
        id: settle

        interval: 140
        onTriggered: root.apply()
    }

    Process {
        id: gen

        stdout: StdioCollector {
            onStreamFinished: {
                const path = root.running;
                try {
                    const scheme = JSON.parse(text.slice(text.indexOf("{")));
                    if (scheme && scheme.colours) {
                        const c = root.cache;
                        c[path] = scheme.colours;
                        root.cache = c;
                        saveCache.restart();
                    }
                } catch (e) {
                    console.warn("[tv] no palette for", path, e);
                }
                if (root.wanted === path && root.cache[path]) {
                    root.accentSource = path;
                    root.accentColours = root.cache[path];
                }
            }
        }
        onExited: {
            // Focus moved on while this one ran: do the latest one now.
            if (root.wanted !== root.running)
                Qt.callLater(root.apply);
        }
    }

    Connections {
        target: TvConfig

        function onDynamicColourChanged(): void {
            root.apply();
        }
    }

    TvPalette {
        id: basePalette

        animate: false
        colours: root.baseColours
    }

    TvPalette {
        id: live

        fadeMs: root.fadeMs
        colours: TvConfig.dynamicColour && root.accentColours ? root.accentColours : root.baseColours
    }

    FileView {
        id: scheme

        path: root.statePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const s = JSON.parse(text());
                if (s && s.colours) {
                    root.baseMode = s.mode || "dark";
                    root.baseColours = s.colours;
                }
            } catch (e) {
                console.warn("[tv] could not read the colour scheme", e);
            }
        }
    }

    // Palettes made before, so a backdrop seen once colours instantly next time.
    FileView {
        id: cacheFile

        path: root.cachePath
        printErrors: false
        onLoaded: {
            try {
                const c = JSON.parse(text());
                if (c && typeof c === "object")
                    root.cache = Object.assign(c, root.cache);
            } catch (e) {}
        }
    }

    Timer {
        id: saveCache

        interval: 2000
        onTriggered: {
            // Keep the newest few hundred.
            const keys = Object.keys(root.cache);
            const c = {};
            for (const k of keys.slice(-400))
                c[k] = root.cache[k];
            Quickshell.execDetached(["mkdir", "-p", root.cachePath.replace(/\/[^/]*$/, "")]);
            cacheFile.setText(JSON.stringify(c));
        }
    }
}
