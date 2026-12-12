pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Apps (pinned and recent ones on Home): the same .desktop apps as the desktop launcher (Waydroid's Android apps
// included), sorted into TV categories. Favourites are shared with Caelestia's launcher
// (shell.json -> launcher.favouriteApps) and apps hidden there stay hidden here.
// "Pin to Home" and "Hide on TV" are TV-only (tv-mode.json).
Singleton {
    id: root

    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""
    readonly property string shellJson: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/caelestia/shell.json"

    // From shell.json (the desktop launcher's lists; entries may be /regexes/).
    property var desktopFavourites: []
    property var desktopHidden: []
    // The desktop's clock setting (Settings → Language & Region): "Auto", "TwelveHour"
    // or "TwentyFourHour".
    property string clockFormat: "Auto"

    readonly property var categories: [
        { key: "favorites", label: qsTr("Favorites") },
        { key: "all", label: qsTr("All apps") },
        { key: "internet", label: qsTr("Internet") },
        { key: "multimedia", label: qsTr("Multimedia") },
        { key: "games", label: qsTr("Games") },
        { key: "development", label: qsTr("Development") },
        { key: "graphics", label: qsTr("Graphics") },
        { key: "office", label: qsTr("Office") },
        { key: "system", label: qsTr("System") },
        { key: "android", label: qsTr("Android") }
    ]

    readonly property var palette: ["#ff9e64", "#9ea7ff", "#8fd88a", "#82d3d6", "#ffaee8", "#c0c1ff", "#9ccaff", "#e9c46a", "#6bb8ff", "#ffb59b", "#ffb3b5", "#c9a3ff", "#ffb95c", "#ff8a80", "#d6baff"]

    // Every app TV mode can show, hidden ones included (marked), sorted by name.
    readonly property var all: {
        const tvHidden = TvConfig.data.hiddenApps;
        const pinned = TvConfig.data.pinnedApps;
        const favs = root.desktopFavourites;
        const _ = Overrides.items;
        const out = [];
        const seen = new Set();
        for (const e of DesktopEntries.applications.values) {
            if (!e || e.noDisplay || seen.has(e.id) || !e.name)
                continue;
            if (root.matches(root.desktopHidden, e.id))
                continue;
            seen.add(e.id);
            out.push(root.entry(e, favs, tvHidden, pinned));
        }
        return out.sort((a, b) => a.title.localeCompare(b.title));
    }
    readonly property var visible: all.filter(a => !a.hidden)
    readonly property int hiddenCount: all.length - visible.length
    readonly property var pinned: {
        const ids = TvConfig.data.pinnedApps;
        const out = [];
        for (const id of ids) {
            const a = root.visible.find(x => x.desktopId === id);
            if (a)
                out.push(a);
        }
        return out;
    }

    function inCategory(a: var, cat: string): bool {
        if (cat === "all")
            return true;
        if (cat === "favorites")
            return a.favourite;
        return a.category === cat;
    }

    function list(cat: string): var {
        return root.visible.filter(a => root.inCategory(a, cat));
    }

    function count(cat: string): int {
        return root.list(cat).length;
    }

    function matches(list: var, id: string): bool {
        for (const f of list ?? []) {
            if (typeof f !== "string")
                continue;
            if (f.length > 2 && f.startsWith("/") && f.endsWith("/")) {
                try {
                    if (new RegExp(f.slice(1, -1)).test(id))
                        return true;
                } catch (e) {}
            } else if (f === id) {
                return true;
            }
        }
        return false;
    }

    function categoryOf(e: var): string {
        const c = Array.from(e.categories ?? []);
        if (e.id.startsWith("waydroid."))
            return "android";
        if (c.includes("Game"))
            return "games";
        if (c.includes("Development") || c.includes("IDE"))
            return "development";
        if (c.includes("AudioVideo") || c.includes("Audio") || c.includes("Video"))
            return "multimedia";
        if (c.includes("Network") || c.includes("WebBrowser") || c.includes("Chat") || c.includes("InstantMessaging") || c.includes("Email"))
            return "internet";
        if (c.includes("Graphics") || c.includes("Photography"))
            return "graphics";
        if (c.includes("Office") || c.includes("Education"))
            return "office";
        return "system";
    }

    // 2 works great with a controller, 1 partly, 0 keyboard and mouse.
    function controllerOf(e: var, cat: string): int {
        const c = Array.from(e.categories ?? []);
        const has = (...xs) => xs.some(x => c.includes(x));
        if (cat === "games")
            return 2;
        if (cat === "android")
            return has("Game") ? 2 : 1;
        if (has("TerminalEmulator", "Development", "IDE", "TextEditor", "WordProcessor", "Spreadsheet", "Presentation", "2DGraphics", "RasterGraphics", "VectorGraphics", "3DGraphics", "Chat", "InstantMessaging", "Email", "Recorder", "AudioVideoEditing"))
            return 0;
        if (has("Viewer", "Player", "TV"))
            return 2;
        if (has("WebBrowser", "AudioVideo", "Audio", "Video", "FileManager", "Settings", "Monitor", "Photography", "Office"))
            return 1;
        return 0;
    }

    function controllerLabel(level: int): string {
        return level === 2 ? qsTr("Works great with a controller") : level === 1 ? qsTr("Partly works with a controller") : qsTr("Keyboard & mouse");
    }

    function categoryLabel(key: string): string {
        return root.categories.find(c => c.key === key)?.label ?? "";
    }

    function hash(s: string): int {
        let h = 0;
        for (let i = 0; i < s.length; i++)
            h = (h * 31 + s.charCodeAt(i)) | 0;
        return Math.abs(h);
    }

    function iconSource(icon: string): string {
        if (!icon)
            return "";
        if (icon.startsWith("/"))
            return "file://" + icon;
        return Quickshell.iconPath(icon, true);
    }

    function entry(e: var, favs: var, tvHidden: var, pinned: var): var {
        const cat = root.categoryOf(e);
        const ctrl = root.controllerOf(e, cat);
        const android = cat === "android";
        let cmd = Array.from(e.command ?? []);
        if (e.runInTerminal && cmd.length)
            cmd = ["konsole", "-e"].concat(cmd);
        const title = e.name;
        return Overrides.apply({
            id: "app:" + e.id,
            desktopId: e.id,
            type: "app",
            kind: android ? qsTr("Android app") : qsTr("App"),
            badge: qsTr("App"),
            title: title,
            mono: title.charAt(0).toUpperCase(),
            colour: root.palette[root.hash(e.id) % root.palette.length],
            icon: root.iconSource(e.icon ?? ""),
            category: cat,
            categoryLabel: root.categoryLabel(cat),
            fromLabel: android ? qsTr("Android app via Waydroid") : qsTr("Desktop app"),
            controller: ctrl,
            controllerLabel: root.controllerLabel(ctrl),
            description: e.comment || e.genericName || "",
            sourceLabel: android ? qsTr("Waydroid") : qsTr("Desktop app"),
            meta: [root.categoryLabel(cat), android ? qsTr("Android") : ""].filter(x => x).join(" · "),
            favourite: root.matches(favs, e.id),
            favouriteByRegex: root.matches(favs, e.id) && !favs.includes(e.id),
            pinned: pinned.includes(e.id),
            hidden: tvHidden.includes(e.id),
            cta: qsTr("Open"),
            cover: "",
            wideCover: "",
            hero: "",
            progress: 0,
            lastPlayed: History.lastPlayed("app:" + e.id),
            launch: cmd,
            workingDirectory: e.workingDirectory ?? "",
            source: "app"
        });
    }

    function launch(a: var): void {
        if (!a || !a.launch?.length)
            return;
        Launcher.launch({
            id: a.id,
            title: a.title,
            source: "app",
            workingDirectory: a.workingDirectory,
            launch: ["systemd-run", "--user", "--scope", "--quiet", "--"].concat(a.launch)
        }, {
            fullscreen: TvConfig.data.appsFullscreen,
            loose: true
        });
    }

    // ------------------------------------------------------------------ editing

    function setList(key: string, id: string, on: bool): void {
        const cur = Array.from(TvConfig.data[key]).filter(x => x !== id);
        if (on)
            cur.push(id);
        TvConfig.data[key] = cur;
        TvConfig.save();
    }

    function setPinned(a: var, on: bool): void {
        root.setList("pinnedApps", a.desktopId, on);
    }

    function setHidden(a: var, on: bool): void {
        root.setList("hiddenApps", a.desktopId, on);
        if (on)
            root.setList("pinnedApps", a.desktopId, false);
    }

    // Favourites live in shell.json, shared with the desktop launcher.
    function setFavourite(a: var, on: bool): void {
        const next = root.desktopFavourites.filter(x => x !== a.desktopId);
        if (on)
            next.push(a.desktopId);
        root.desktopFavourites = next;
        favWriter.command = ["python3", "-I", root.pluginDir + "/helpers/apps.py", "favourite", a.desktopId, on ? "on" : "off"];
        favWriter.running = true;
    }

    Process {
        id: favWriter
    }

    FileView {
        path: root.shellJson
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const j = JSON.parse(text());
                root.desktopFavourites = Array.from(j?.launcher?.favouriteApps ?? []);
                root.desktopHidden = Array.from(j?.launcher?.hiddenApps ?? []);
                const cf = j?.services?.clockFormat;
                const old = j?.services?.useTwelveHourClock;
                root.clockFormat = typeof cf === "string" ? cf : typeof old === "boolean" ? (old ? "TwelveHour" : "TwentyFourHour") : "Auto";
            } catch (e) {}
        }
    }
}
