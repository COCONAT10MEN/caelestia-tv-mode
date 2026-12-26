pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// TV mode's settings: ~/.config/caelestia/tv-mode.json. The same file is edited from
// Settings -> Display & Sound -> TV Mode, so changes made there land here live.
Singleton {
    id: root

    readonly property string path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/caelestia/tv-mode.json"
    readonly property alias data: adapter
    property bool loaded: false

    // Shorthands.
    readonly property bool dynamicColour: adapter.dynamicColour
    readonly property bool showConnection: adapter.showConnection

    function save(): void {
        file.writeAdapter();
    }

    // Settings → Export / Import: everything but what belongs to this PC (the TMDB key,
    // which screen is the TV, the sound output).
    readonly property var personal: ["metadataKey", "steamKey", "outputName", "outputEdid", "audioOutput", "tvName", "updateLater", "updateLaterAt"]
    property string transfer: ""

    function exportTo(folder: string): void {
        const o = JSON.parse(file.text() || "{}");
        for (const k of root.personal)
            delete o[k];
        out.path = folder.replace(/\/$/, "") + "/tv-mode-settings.json";
        out.setText(JSON.stringify(o, null, 2) + "\n");
        root.transfer = qsTr("Saved to %1").arg(out.path);
    }

    function importFrom(path: string): void {
        reader.path = "";
        reader.path = path;
    }

    FileView {
        id: out

        printErrors: false
    }

    FileView {
        id: reader

        printErrors: false
        onLoaded: {
            let o = null;
            try {
                o = JSON.parse(text());
            } catch (e) {}
            let n = 0;
            for (const k in o ?? {}) {
                if (k in adapter && !root.personal.includes(k) && typeof adapter[k] === typeof o[k] && typeof o[k] !== "object") {
                    adapter[k] = o[k];
                    n++;
                }
            }
            if (n)
                root.save();
            root.transfer = n ? qsTr("Loaded %1 settings").arg(n) : qsTr("That file has no TV mode settings");
        }
        onLoadFailed: root.transfer = qsTr("Couldn't read that file")
    }

    FileView {
        id: file

        path: root.path
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.loaded = true
        onLoadFailed: error => {
            // First run: write the defaults so Settings has a file to edit.
            if (error === FileViewError.FileNotFound)
                writeAdapter();
            root.loaded = true;
        }

        JsonAdapter {
            id: adapter

            // The output that counts as "the TV": its connector name, and its EDID
            // (manufacturer:model:serial) when the TV reports one.
            property string outputName: ""
            property string outputEdid: ""
            property bool autoStart: true
            // Clicks and chimes as you move around (services/Sounds.qml).
            property bool sounds: true
            // The controller buzzes as you move, pick and hold Home (services/Sounds.qml).
            property bool rumble: true
            // Steam's downloads can be paused, reordered and removed from TV mode
            // (helpers/steam_ctl.py: a flag file in Steam's folder, read when Steam starts).
            property bool steamControl: true
            // Also start when a controller turns on, and the controller's logo button
            // (Xbox / PS) opens TV mode (main.qml watches while TV mode is closed).
            property bool padStart: false
            property bool guideOpens: false
            // The logo playing as TV mode opens.
            property bool opening: true
            // Minutes with nothing pressed before the screensaver (0: never), and how long
            // it runs before the PC sleeps (0: never).
            property int screensaver: 10
            property int idleSleep: 0
            // Caelestia TV OS: the update answered with "Later", and when (services/Updates.qml).
            property string updateLater: ""
            // What this TV is called, as typed (its network name is made from it).
            property string tvName: ""
            // Its keyboard's layout (Settings → System → Time and language).
            property string keyboardLayout: "us"
            property real updateLaterAt: 0
            // The version whose "What's new" was shown.
            property string seenVersion: ""
            property bool exitOnDisconnect: true
            property bool dynamicColour: true
            property bool showConnection: true
            // The button hints (top right, and "B Back" at the top left).
            property bool showHints: true
            // Where the navigation bar sits: "bottom", "top", "left" or "right".
            property string navPosition: "bottom"
            // LB / RB (and Tab) stop on "all" bar items (your picture too) or only "tabs".
            // The bar shows when the mouse reaches the "edges" (top or bottom) or "bar" side only.
            property string navMouse: "bar"
            // Movie and show covers: "portrait" posters, "landscape" backdrops, or "mixed" (posters, the focused one a backdrop).
            property string coverStyle: "mixed"
            // Games and Search covers, same choices as coverStyle.
            property string homeCovers: "mixed"
            property string gamesCovers: "mixed"
            property string searchCovers: "mixed"
            // Each tab's layout: "home" (details on top, a row of covers at the bottom)
            // or "grid" (a grid of covers beside a details panel).
            property string watchLayout: "home"
            property string gamesLayout: "home"
            property string searchLayout: "home"
            // Which side the details panel sits on in the grid layouts: "right" or "left".
            property string detailsSide: "right"
            // Show page: "tabs" (one season at a time) or "stacked" (each season's row under the last).
            property string seasonLayout: "stacked"
            // Show page: each season's own portrait poster at the start of its episodes.
            property bool seasonPosters: true
            // Mini player: the words over the cover (pressing the cover turns them off).
            property bool deckLyrics: true
            // First-visit questions already asked: "home,watch,show,music".
            property string asked: ""
            // In December, a nudge on Home when your year's recap is ready.
            property bool recapTeaser: true
            // Pointing with the mouse moves the selection (and scrolls); off by default.
            property bool hoverFocus: false
            // The tour ran (or was skipped) once.
            property bool toured: false
            property bool episodeNames: true
            // Online changes to stored shows/movies: "ask" (review them) or "off".
            property string libraryUpdates: "ask"
            // Intros no database knows are found by the sound two episodes share.
            // (Off at first on Caelestia TV OS: a lot of work for an old laptop.)
            property bool skipListen: !Os.enabled
            // Where the sound goes while TV mode is open: "display" (the TV), "default", or a sink.
            property string audioOutput: "display"
            property string profileName: ""
            property bool steam: true
            property bool atlauncher: true
            property string atlauncherDir: ""
            property list<string> libraryFolders: []
            property string metadataKey: ""
            // Steam Web API key (optional): friends, every game you own, all achievements.
            property string steamKey: ""
            property bool steamFriends: true
            property bool steamWishlist: true
            // Default folders: anything new in them is picked up by itself.
            property string moviesFolder: ""
            property string showsFolder: ""
            // Where episodes and movies downloaded from online sources go ("": ~/Videos/TV mode).
            property string downloadsFolder: ""
            // Source plugins: their settings ({ <plugin>: { <setting>: <choice> } }) and the
            // options picked for a title ({ <entry id>: { <option>: <choice> } }).
            property var pluginSettings: ({})
            property var pluginOptions: ({})
            // A plugin tab's Filter picks: { "<plugin>": { kind, <filter id>: <choice id> } }
            // Downloads paused, to go on with later: [{ job, progress, done, total, part }].
            property var pausedDownloads: []
            property var pluginFilters: ({})
            property string lastImportFolder: ""
            // Music: "" is your Music folder (XDG_MUSIC_DIR, usually ~/Music).
            property string musicFolder: ""
            property int musicVolume: 100
            property bool musicOnline: true
            property bool fetchArtwork: true
            property list<string> favorites: []
            property var shortcuts: []
            property bool autoplayNext: true
            // The file picker: recent folders, list or grid, sort, hidden files.
            property list<string> pickerRecent: []
            property string pickerView: "list"
            property string pickerSort: "name"
            property bool pickerSortDesc: false
            property bool pickerHidden: false
        }
    }
}
