pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Everything TV mode can play: games from every source (helpers/library.py: Steam,
// ATLauncher) plus your own shortcuts, and the Watch library (Media). The last scan is
// kept on disk so TV mode opens with the library already there.
Singleton {
    id: root

    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""
    readonly property string cachePath: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/caelestia-tv-mode/library.json"

    property var scanned: []
    property var sources: ({})
    property bool scanning: false

    // Shortcuts you added (Settings, or "Add a game").
    readonly property var shortcuts: (TvConfig.data.shortcuts || []).map(s => ({
                id: "shortcut:" + s.id,
                source: "shortcut",
                title: s.title || "",
                installed: true,
                lastPlayed: History.lastPlayed("shortcut:" + s.id),
                playtime: 0,
                cover: s.cover || "",
                hero: s.backdrop || "",
                logo: "",
                description: s.description || "",
                launch: ["sh", "-c", s.command || ""],
                secondary: { label: qsTr("Edit shortcut"), action: "editShortcut" },
                meta: qsTr("Added by you · launch command"),
                shortcut: s
            }))

    readonly property var games: {
        const _ = Overrides.items;
        const all = root.scanned.concat(root.shortcuts).map(g => {
            const h = History.lastPlayed(g.id);
            return Overrides.apply(h > (g.lastPlayed || 0) ? Object.assign({}, g, { lastPlayed: h }) : g);
        });
        return all;
    }

    readonly property var recentGames: games.filter(g => g.lastPlayed > 0).sort((a, b) => b.lastPlayed - a.lastPlayed)

    function bySource(source: string): var {
        return games.filter(g => g.source === source).sort((a, b) => (b.lastPlayed || 0) - (a.lastPlayed || 0) || a.title.localeCompare(b.title));
    }

    function find(id: string): var {
        return games.find(g => g.id === id) ?? null;
    }

    function sourceLabel(source: string): string {
        switch (source) {
        case "steam": return "Steam";
        case "atlauncher": return "ATLauncher";
        case "shortcut": return qsTr("Shortcut");
        case "local": return qsTr("Local file");
        case "link": return qsTr("Stream link");
        default: return source;
        }
    }

    // "2 hours ago", "yesterday", "3 days ago" ...
    function ago(unix: real): string {
        if (!unix)
            return "";
        const s = Math.max(0, Date.now() / 1000 - unix);
        if (s < 90) return qsTr("just now");
        if (s < 3600) return qsTr("%1 minutes ago").arg(Math.round(s / 60));
        if (s < 5400) return qsTr("an hour ago");
        if (s < 86400) return qsTr("%1 hours ago").arg(Math.round(s / 3600));
        if (s < 172800) return qsTr("yesterday");
        if (s < 30 * 86400) return qsTr("%1 days ago").arg(Math.round(s / 86400));
        if (s < 365 * 86400) return qsTr("%1 months ago").arg(Math.max(1, Math.round(s / (30 * 86400))));
        return qsTr("over a year ago");
    }

    function hours(minutes: real): string {
        if (!minutes)
            return "";
        if (minutes < 60)
            return qsTr("%1 min").arg(Math.round(minutes));
        return qsTr("%1 h").arg(Math.round(minutes / 60));
    }

    // One line of details for a game, like the mockups.
    function gameMeta(g: var): string {
        if (!g)
            return "";
        if (g.meta)
            return g.meta;
        const bits = [];
        if (g.playtime)
            bits.push(qsTr("%1 played").arg(hours(g.playtime)));
        if (g.lastPlayed)
            bits.push(qsTr("last played %1").arg(ago(g.lastPlayed)));
        const u = root.updateLabel(g);
        if (u)
            bits.unshift(u);
        if (!g.installed)
            bits.push(qsTr("Not installed"));
        else if (g.controller === "full")
            bits.push(qsTr("Controller supported"));
        else if (g.genres && g.genres.length && bits.length < 2)
            bits.push(g.genres.join(", "));
        return bits.join(" · ");
    }

    // "Update available", "Updating 42 %" ... ("" when the game is up to date).
    function updateLabel(g: var): string {
        const u = g?.update;
        if (!u)
            return "";
        const pct = Math.round((u.progress ?? 0) * 100);
        switch (u.state) {
        case "downloading":
            return pct > 0 ? qsTr("Updating %1%").arg(pct) : qsTr("Updating");
        case "paused":
            return pct > 0 ? qsTr("Update paused at %1%").arg(pct) : qsTr("Update paused");
        case "queued":
            return qsTr("Update queued");
        default:
            return qsTr("Update available");
        }
    }

    readonly property bool anyUpdating: root.scanned.some(g => g.update && g.update.state !== "required")

    function rescan(): void {
        if (scan.running || !root.pluginDir || !Launchers.present)
            return;
        const args = ["python3", "-I", root.pluginDir + "/helpers/library.py"];
        if (!TvConfig.data.steam)
            args.push("--no-steam");
        if (!TvConfig.data.atlauncher)
            args.push("--no-atlauncher");
        if (TvConfig.data.atlauncherDir)
            args.push("--atlauncher-dir", TvConfig.data.atlauncherDir);
        if (!TvConfig.data.fetchArtwork)
            args.push("--no-fetch");
        for (const f of TvConfig.data.libraryFolders)
            if (f)
                args.push("--steam-library", f);
        // With the Steam Web API key: every game these accounts own.
        for (const i of Steam.allIds)
            args.push("--account", i);
        scan.command = args;
        scan.environment = Steam.env();
        root.scanning = true;
        scan.running = true;
    }

    Process {
        id: scan

        stdout: SplitParser {
            onRead: line => {
                try {
                    const j = JSON.parse(line);
                    root.scanned = j.games || [];
                    root.sources = j.sources || {};
                    cacheFile.setText(line);
                } catch (e) {
                    console.warn("[tv] library:", e);
                }
            }
        }
        onExited: root.scanning = false
    }

    FileView {
        id: cacheFile

        path: root.cachePath
        printErrors: false
        onLoaded: {
            if (root.scanned.length > 0)
                return;
            try {
                const j = JSON.parse(text());
                root.scanned = j.games || [];
                root.sources = j.sources || {};
            } catch (e) {}
        }
    }

    // Rescan on start, when the sources change in Settings, and every few minutes
    // (cheap: it only reads a few files).
    Component.onCompleted: Qt.callLater(rescan)

    Connections {
        target: Launchers

        function onPresentChanged(): void {
            root.rescan();
        }
    }

    Connections {
        target: TvConfig.data

        function onSteamChanged(): void {
            root.rescan();
        }

        function onAtlauncherChanged(): void {
            root.rescan();
        }

        function onAtlauncherDirChanged(): void {
            root.rescan();
        }

        function onLibraryFoldersChanged(): void {
            root.rescan();
        }

        function onFetchArtworkChanged(): void {
            root.rescan();
        }
    }

    // While Steam is downloading an update, every few seconds, so its progress moves.
    // (Not while a game has the screen: Steam's files aren't read under it.)
    Timer {
        running: TvState.onScreen
        repeat: true
        interval: root.anyUpdating ? 5000 : 5 * 60 * 1000
        onTriggered: root.rescan()
    }

    // Back from a game: catch up at once (play time, last played, updates).
    Connections {
        target: TvState

        function onOnScreenChanged(): void {
            if (TvState.onScreen)
                root.rescan();
        }
    }
}
