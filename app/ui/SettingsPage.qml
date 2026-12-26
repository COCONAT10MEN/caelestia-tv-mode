import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.components

// TV mode's settings, made for the controller. The same file (tv-mode.json) is edited
// from Settings -> Display & Sound -> TV Mode on the desktop, so both stay in step.
//   up/down  move · A  toggle / edit / run · left/right  change a choice
TvPage {
    id: root

    // A pop-up over what's on screen, grown out of the row (or button) it was opened from.
    readonly property bool overlay: true
    // A big panel: the screen under it (header, bar) fades rather than being cut by its edges.
    readonly property bool coversScreen: true
    property real shown: 0

    // Jump to a section on open ("profile" from the avatar in the top bar).
    property string section: ""
    property int index: 0
    // Text being edited with the on-screen keyboard (row id), "" when none.
    property string editing: ""
    // What adding from a link / updating a plugin said.
    property string linkMsg: ""
    property var updateMsg: ({})
    property var officialMsg: ({})
    property string draft: ""
    property string confirm: ""
    onConfirmChanged: if (root.confirm !== "" && root.confirm !== "linkCopied") Sounds.play("warn")
    // How adding a source went.
    property string sourceMsg: ""
    readonly property bool typing: editing !== ""

    signal browseFolder(var done, string start)
    signal openProfiles
    signal startTour
    signal browseSettings(var done)
    // Home Link's pages.
    signal linkPair
    signal linkDevices
    // Caelestia TV OS: a page of the System tab.
    signal openSystem(string id)

    readonly property var cfg: TvConfig.data

    function screenKey(s: var): string {
        return s && (s.model || s.serialNumber) ? `${s.model ?? ""}|${s.serialNumber ?? ""}` : "";
    }

    readonly property var outputChoices: {
        const out = [{ name: "", edid: "", label: qsTr("Automatic: any HDMI screen") }];
        for (const s of Quickshell.screens)
            out.push({ name: s.name, edid: root.screenKey(s), label: s.model ? `${s.model} (${s.name})` : s.name });
        // The chosen TV isn't connected right now: keep it in the list.
        if (root.cfg.outputName && !out.some(o => o.name === root.cfg.outputName))
            out.push({ name: root.cfg.outputName, edid: root.cfg.outputEdid, label: qsTr("%1 (not connected)").arg(root.cfg.outputName) });
        return out;
    }
    // Sound: the TV itself, the desktop's default, or any output on this PC.
    property var sinks: []
    readonly property var audioChoices: [
        { name: "display", label: qsTr("Same as display") },
        { name: "default", label: qsTr("System default") }
    ].concat(root.sinks).concat((cfg.audioOutput ?? "display") !== "display" && cfg.audioOutput !== "default" && !root.sinks.some(s => s.name === cfg.audioOutput) ? [{ name: cfg.audioOutput, label: qsTr("%1 (not connected)").arg(cfg.audioOutput) }] : [])
    readonly property int audioIndex: Math.max(0, audioChoices.findIndex(o => o.name === (cfg.audioOutput ?? "display")))

    Process {
        running: true
        command: ["python3", "-I", (Quickshell.env("TV_PLUGIN_DIR") || "") + "/helpers/audio.py", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.sinks = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    readonly property int outputIndex: Math.max(0, outputChoices.findIndex(o => o.name === (cfg.outputName ?? "")))


    // Every row, each section starting with its header. The page shows one section at
    // a time, as a tab.
    readonly property var allRows: {
        const r = [];
        const sec = (id, label) => r.push({ kind: "section", id: id, label: label });
        const toggle = (key, label, sub) => r.push({ kind: "toggle", id: key, key: key, label: label, sub: sub ?? "", on: !!root.cfg[key] });
        const action = (id, label, sub, icon, extra) => r.push(Object.assign({ kind: "action", id: id, label: label, sub: sub ?? "", icon: icon ?? "chevron_right" }, extra ?? {}));

        const coverName = v => ({ landscape: qsTr("Landscape"), mixed: qsTr("Mixed") })[v] ?? qsTr("Portrait");
        const coverSub = v => v === "mixed" ? qsTr("Portrait, the focused one landscape") : "";
        const layoutName = v => v === "home" ? qsTr("Cozy") : qsTr("Compact");
        const layoutSub = v => v === "home" ? qsTr("Like Home: details on top, covers in a row at the bottom") : qsTr("Covers in a grid beside the details");

        if (Os.enabled) {
            sec("system", qsTr("System"));
            const page = (id, icon, label, sub) => r.push({ kind: "action", id: "system:" + id, system: id, lead: icon, icon: "chevron_right", label: label, sub: sub ?? "" });
            if (Os.live)
                page("install", "download", qsTr("Install on this device"), qsTr("You're running from the USB stick"));
            page("wifi", "wifi", qsTr("Wi-Fi"));
            page("bluetooth", "bluetooth", qsTr("Bluetooth"), qsTr("Controllers, remotes and headphones"));
            page("screen", "monitor", qsTr("Screen"), qsTr("Resolution"));
            page("sound", "speaker", qsTr("Sound output"));
            page("time", "schedule", qsTr("Time and language"));
            page("updates", "system_update_alt", qsTr("Updates"), Updates.needsRestart ? qsTr("Restart to finish the update") : Updates.available ? qsTr("Version %1 is ready").arg(Updates.found.latest) : "");
            r[r.length - 1].badge = Updates.available || Updates.needsRestart;
            page("power", "power_settings_new", qsTr("Power and sleep"));
            page("about", "info", qsTr("About"), Os.info.version ? qsTr("Version %1").arg(Os.info.version) : "");
            page("advanced", "terminal", qsTr("Advanced"), qsTr("Admin password, a terminal, the system log"));
        }

        sec("tv", qsTr("TV"));
        if (!Os.enabled || Quickshell.screens.length > 1)
            r.push({ kind: "choice", id: "output", label: qsTr("Which screen is the TV"), sub: Os.enabled ? qsTr("When more than one is connected") : qsTr("TV mode opens by itself when this screen connects"), value: root.outputChoices[root.outputIndex]?.label ?? "" });
        r.push({ kind: "choice", id: "audioOutput", label: qsTr("Sound"), sub: qsTr("Where the sound plays while TV mode is open"), value: root.audioChoices[root.audioIndex]?.label ?? "" });
        toggle("opening", qsTr("Opening"), qsTr("The logo plays as TV mode opens. Off: straight in"));
        toggle("sounds", qsTr("Sound effects"), Os.enabled ? qsTr("Clicks and chimes as you move around. Never over a video") : qsTr("Clicks and chimes as you move around, like the desktop's. Never over a video or a game"));
        toggle("rumble", qsTr("Controller vibration"), qsTr("A light buzz as you move and pick, growing as you hold Home. Never during a game"));
        // (Starting and closing are the desktop's business: on Caelestia TV OS it's always up.)
        if (!Os.enabled) {
            toggle("autoStart", qsTr("Start when the TV connects"));
            toggle("exitOnDisconnect", qsTr("Close when the TV disconnects"));
            toggle("padStart", qsTr("Start when a controller turns on"), qsTr("On the TV, when it's connected"));
            toggle("guideOpens", qsTr("Controller's logo button opens TV mode"), qsTr("The Xbox / PS button. Turn off \"Guide button focuses Steam\" in Steam's controller settings first"));
        }
        const mins = n => n === 0 ? qsTr("Never") : n >= 60 ? qsTr("%1 h").arg(n / 60) : qsTr("%1 min").arg(n);
        r.push({ kind: "choice", id: "screensaver", label: qsTr("Screensaver"), sub: qsTr("After this long with nothing pressed. Never over a video or a game"), value: mins(cfg.screensaver ?? 10) });
        r.push({ kind: "choice", id: "idleSleep", label: qsTr("Sleep when idle"), sub: (cfg.screensaver ?? 10) === 0 ? qsTr("Needs the screensaver on") : qsTr("The PC sleeps once the screensaver has run this long, unless music plays or something downloads"), value: mins(cfg.idleSleep ?? 0) });

        sec("profile", qsTr("Profile"));
        action("profiles", qsTr("Profiles"), (Launchers.present ? qsTr("This TV is on %1's profile. Each profile has its own history and Steam account.") : qsTr("This TV is on %1's profile. Each profile has its own history.")).arg(Profiles.active.name), "group");
        if (Profiles.steamAccounts.length > 1 || Array.isArray(Profiles.steamAccess(Profiles.active)))
            r.push({ kind: "choice", id: "steamPick", label: qsTr("Steam account on Play"), value: root.steamPickLabel });
        toggle("recapTeaser", qsTr("Recap in December"), qsTr("Your year in TV mode, offered on Home when it's ready. It's always in Stats too."));
        action("clearStats", qsTr("Clear %1's stats").arg(Profiles.active.name), root.confirm === "clearStats" ? qsTr("Press again: this can't be undone") : Stats.phones.length ? qsTr("What your phones counted too. Stats never leave your home") : qsTr("Stats are kept on this computer only"), "delete");

        sec("look", qsTr("Look"));
        r.push({ kind: "choice", id: "navPosition", label: qsTr("Navigation bar"), value: root.navNames[root.navIndex] });
        r.push({ kind: "choice", id: "navMouse", label: qsTr("Bar shows with the mouse at"), value: (cfg.navMouse ?? "edges") === "bar" ? qsTr("The bar's edge") : qsTr("Top or bottom edge") });
        r.push({ kind: "choice", id: "homeCovers", label: qsTr("Home covers"), value: coverName(cfg.homeCovers), sub: coverSub(cfg.homeCovers) });
        r.push({ kind: "choice", id: "detailsSide", label: qsTr("Details side"), sub: qsTr("Where the details sit in the Compact layout; the covers take the other side"), value: (cfg.detailsSide ?? "right") === "left" ? qsTr("Left") : qsTr("Right") });
        toggle("dynamicColour", qsTr("Colours from the artwork"));
        toggle("showConnection", qsTr("Show the connection line"), qsTr("On the boot screen"));
        toggle("showHints", qsTr("Show buttons on controls"));
        toggle("hoverFocus", qsTr("Pointer moves the selection"), qsTr("Pointing at something selects it and scrolls to it. Handy with an air mouse; off, the mouse only clicks"));
        action("exportSettings", qsTr("Export settings"), TvConfig.transfer || qsTr("To a file you pick a folder for (without your TMDB and Steam keys)"), "upload");
        action("importSettings", qsTr("Import settings"), qsTr("From a tv-mode-settings.json"), "download");
        action("tour", qsTr("Take the tour"), qsTr("A quick look around TV mode, setting up its look as it goes"), "explore");
        action("askAgain", qsTr("Ask me about the look again"), (TvConfig.data.asked ?? "") === "" ? qsTr("Each page asks the first time you open it") : qsTr("Home, Games, Watch, Search, Music and shows ask again next time"), "restart_alt");

        // (No launcher on this device: nothing here would do anything.)
        const gamesFrom = r.length;
        sec("games", qsTr("Games"));
        r.push({ kind: "choice", id: "gamesLayout", label: qsTr("Layout"), value: layoutName(cfg.gamesLayout), sub: layoutSub(cfg.gamesLayout) });
        r.push({ kind: "choice", id: "gamesCovers", label: qsTr("Covers"), value: coverName(cfg.gamesCovers), sub: coverSub(cfg.gamesCovers) });
        toggle("steam", qsTr("Steam"));
        toggle("steamControl", qsTr("Control Steam's downloads"), qsTr("Pause, reorder and remove them in Downloads. Lets programs on this PC talk to Steam while it runs; takes effect when Steam restarts"));
        toggle("atlauncher", qsTr("ATLauncher"), qsTr("Minecraft instances"));
        toggle("fetchArtwork", qsTr("Download missing artwork"), qsTr("Covers Steam hasn't cached yet"));
        for (const f of root.cfg.libraryFolders)
            action("folder:" + f, f, root.confirm === "folder:" + f ? qsTr("Press again to remove this folder") : qsTr("Extra Steam library"), "delete", { folder: f });
        action("addFolder", qsTr("Add a Steam library folder"), qsTr("Only if a library is missing"), "create_new_folder");
        action("rescan", Library.scanning ? qsTr("Looking for games…") : qsTr("Look for new games now"), "", "refresh");
        r.push({ kind: "text", id: "steamKey", key: "steamKey", secret: true, label: qsTr("Steam Web API key"), sub: qsTr("Optional, free: friends, every game you own, all achievements. Get one at steamcommunity.com/dev/apikey"), value: root.cfg.steamKey });
        toggle("steamFriends", qsTr("Friends playing, on Home"), !Steam.hasKey ? qsTr("Needs the Steam Web API key") : Steam.friendsError === "private" ? qsTr("Your friends list is private: make it public in Steam to see them here") : qsTr("Who's online and what they're playing"));
        toggle("steamWishlist", qsTr("Wishlist, in Games"), qsTr("With sale prices. Your Steam wishlist needs to be public"));

        if (!Launchers.present)
            r.length = gamesFrom;

        sec("watch", qsTr("Watch"));
        action("showsFolder", qsTr("TV shows folder"), root.cfg.showsFolder ? root.cfg.showsFolder : qsTr("Not set"), "folder_open", { folderKey: "showsFolder" });
        action("moviesFolder", qsTr("Movies folder"), root.cfg.moviesFolder ? root.cfg.moviesFolder : qsTr("Not set"), "folder_open", { folderKey: "moviesFolder" });
        if (root.cfg.showsFolder || root.cfg.moviesFolder)
            action("autoScan", Importer.autoScanning ? qsTr("Looking for new videos…") : qsTr("Look for new videos now"), qsTr("Sure matches are added; the rest wait in Watch to be checked"), "refresh");
        action("downloadsFolder", qsTr("Downloads go to"), root.cfg.moviesFolder && root.cfg.showsFolder ? qsTr("Your Movies and TV shows folders (this is for when one isn't set): %1").arg(SourcePlugins.downloadsDir) : root.cfg.moviesFolder || root.cfg.showsFolder ? qsTr("Your %1 folder, otherwise %2").arg(root.cfg.moviesFolder ? qsTr("Movies") : qsTr("TV shows")).arg(SourcePlugins.downloadsDir) : SourcePlugins.downloadsDir, "folder_open", { folderKey: "downloadsFolder" });
        r.push({ kind: "choice", id: "watchLayout", label: qsTr("Layout"), value: layoutName(cfg.watchLayout), sub: layoutSub(cfg.watchLayout) });
        r.push({ kind: "choice", id: "coverStyle", label: qsTr("Covers"), value: coverName(cfg.coverStyle), sub: coverSub(cfg.coverStyle) });
        r.push({ kind: "choice", id: "seasonLayout", label: qsTr("Seasons"), value: cfg.seasonLayout === "stacked" ? qsTr("One under another") : qsTr("Tabs") });
        toggle("seasonPosters", qsTr("Season posters"), qsTr("Each season's poster beside its episodes (without one, the show's, blurred, with the number)"));
        toggle("episodeNames", qsTr("Episode names"));
        r.push({ kind: "choice", id: "libraryUpdates", label: qsTr("Online changes"), sub: qsTr("New details for stored shows and movies"), value: (cfg.libraryUpdates ?? "ask") === "off" ? qsTr("Off") : qsTr("Let me review them") });
        toggle("autoplayNext", qsTr("Play the next episode automatically"));
        toggle("skipListen", qsTr("Find intros by listening"), qsTr("When no database knows an episode, compares its sound with the next one's (online episodes: downloads part of both)"));
        r.push({ kind: "text", id: "metadataKey", key: "metadataKey", secret: true, label: qsTr("TMDB key"), sub: qsTr("For covers, names and details of movies and shows"), value: root.cfg.metadataKey });
        r.push({ kind: "tmdb", id: "tmdbNotice", label: "" });

        sec("plugins", qsTr("Plugins"));
        const group = (id, label) => r.push({ kind: "group", id: "group:" + id, label: label });
        const plugin = src => {
            // Comes with the system, and is updated with it: nothing to remove.
            if (src.builtin)
                r.push({ kind: "info", id: "source:" + src.id, label: src.name + (src.version ? "  " + src.version : ""), sub: src.description ? qsTr("Built in · %1").arg(src.description) : qsTr("Built in"), lead: src.icon });
            else
                action("source:" + src.id, src.name + (src.version ? "  " + src.version : ""), root.confirm === "source:" + src.id ? (src.addon ? qsTr("Press again to remove it (it goes to the trash).") : qsTr("Press again to remove it (it goes to the trash). What you added from it stays in your library.")) : (src.description || qsTr("No description")), "delete", { source: src.id, lead: src.icon });
            // Added from a link: the newest copy from there.
            if (src.origin)
                action("update:" + src.id, src.name + " · " + qsTr("Update"), root.updateMsg[src.id] || qsTr("From %1").arg(src.origin), "update", { update: src.id, lead: "sync" });
            // Its own settings, under it.
            for (const o of src.addon ? [] : src.settings ?? [])
                r.push({ kind: "choice", id: "plug:" + src.id + ":" + o.id, label: src.name + " · " + o.label, sub: o.sub, value: SourcePlugins.chosen(o, cfg.pluginSettings?.[src.id]?.[o.id] ?? o.default) });
            if (src.id === "home-link")
                for (const x of root.linkRows)
                    r.push(x);
        };
        group("official", qsTr("Official plugins"));
        const ours = [];
        for (const o of SourcePlugins.official) {
            const got = SourcePlugins.officialInstalled(o);
            if (got) {
                ours.push(got);
                plugin(got);
            } else if (o.git)
                action("official:" + o.id, o.name, root.officialMsg[o.id] || o.description, "download", { official: o, lead: o.icon });
            else
                r.push({ kind: "info", id: "official:" + o.id, label: o.name, sub: qsTr("Coming in version 4 · %1").arg(o.description), lead: o.icon });
        }
        // The ones you added: most are online libraries, each a tab in Watch.
        group("yours", qsTr("Your plugins"));
        for (const src of SourcePlugins.list.concat(SourcePlugins.addons).filter(p => !ours.includes(p)))
            plugin(src);
        for (const pr of SourcePlugins.problems)
            action("problem:" + pr.dir, qsTr("Not a plugin: %1").arg(pr.dir.split("/").pop()), pr.message, "warning", { lead: "extension_off" });
        action("addSource", qsTr("Add a plugin"), root.sourceMsg || qsTr("A folder with a source.json (see the docs to make one). Only add plugins you trust: they run on this computer."), "add", { lead: "extension" });
        action("addSourceLink", qsTr("Add a plugin from a link"), root.linkMsg || qsTr("Its git link, like https://github.com/someone/my-plugin. It can be updated from here later."), "add", { lead: "link", key: "pluginLink" });

        sec("music", qsTr("Music"));
        action("musicFolder", qsTr("Music folder"), (root.cfg.musicFolder ? root.cfg.musicFolder : qsTr("Your Music folder: %1").arg(Music.folder)) + " · " + (Music.tracks.length === 1 ? qsTr("1 song") : qsTr("%1 songs").arg(Music.tracks.length)), "folder_open", { folderKey: "musicFolder" });
        toggle("deckLyrics", qsTr("Lyrics over the mini player's cover"), qsTr("Pressing the cover switches this too"));
        toggle("musicOnline", qsTr("Look up missing details online"), qsTr("Covers, albums, lyrics and artist info the files don't have. Free services, no account: Deezer, iTunes, LRCLIB, Wikipedia"));

        sec("search", qsTr("Search"));
        r.push({ kind: "choice", id: "searchLayout", label: qsTr("Layout"), value: layoutName(cfg.searchLayout), sub: cfg.searchLayout === "home" ? qsTr("The search bar in the middle, results in a row at the bottom") : qsTr("Results in a grid, the search bar above the details") });
        r.push({ kind: "choice", id: "searchCovers", label: qsTr("Covers"), value: coverName(cfg.searchCovers), sub: coverSub(cfg.searchCovers) });

        sec("leave", Os.enabled ? qsTr("Power") : qsTr("TV mode"));
        if (Os.enabled)
            action("exit", qsTr("Sleep, restart or power off"), qsTr("Holding Home does this too."), "power_settings_new");
        else
            action("exit", qsTr("Exit TV mode"), qsTr("Back to the desktop. Holding Home does this too."), "logout");
        return r;
    }
    // Home Link's own rows, under it.
    readonly property var linkRows: {
        const s = Link.status, r = [];
        const name = t => qsTr("Home Link") + " · " + t;
        if (!Link.on)
            return r;
        if (!s) {
            r.push({ kind: "info", id: "linkOff", lead: "sync", label: Link.silent ? qsTr("Home Link isn't running") : qsTr("Home Link is starting…"), sub: Link.silent ? qsTr("TV mode keeps trying. If it stays like this, update it or add it again") : "" });
            return r;
        }
        if (s.firewall === "blocked")
            r.push({ kind: "action", id: "linkFirewall", lead: "gpp_maybe", icon: "content_copy", label: qsTr("This PC's firewall is blocking your phones"), sub: root.confirm === "linkCopied" ? (Os.enabled ? qsTr("Copied. Paste it in a terminal") : qsTr("Copied. Paste it in a terminal on the desktop")) : qsTr("Run this once in a terminal: %1").arg(Link.firewallCommand) });
        r.push({ kind: "action", id: "linkPair", lead: "add_to_home_screen", icon: "qr_code_2", label: qsTr("Connect a phone"), sub: qsTr("Or a tablet, or another computer: scan a code and it's connected") });
        const n = Link.devices.length, home = Link.devices.filter(d => d.home).length;
        r.push({ kind: "action", id: "linkDevices", lead: "devices", icon: "chevron_right", label: name(qsTr("Devices")), sub: n === 0 ? qsTr("None yet") : [home ? qsTr("%1 at home").arg(home) : "", n - home ? qsTr("%1 away").arg(n - home) : ""].filter(t => t).join(" · ") });
        if (s.wake?.supported)
            r.push({ kind: "toggle", id: "linkWake", label: name(qsTr("Wake this PC from your phone")), sub: !s.wake.enabled && s.message || qsTr("Over the network, while it sleeps"), on: !!s.wake.enabled, set: on => Link.set("wake", on) });
        else
            r.push({ kind: "info", id: "linkWake", label: name(qsTr("Wake this PC from your phone")), sub: s.message || qsTr("This PC's network card can't do it") });
        if (s.start)
            r.push({ kind: "toggle", id: "linkStart", label: name(qsTr("Start with the PC")), sub: s.start.message || qsTr("Off: your phone only reaches this PC while TV mode is open"), on: !!s.start.enabled, set: on => Link.set("autostart", on) });
        // (One row through all of it, so the focus stays.)
        const e = s.engine ?? {}, conv = name(qsTr("Converting"));
        const busy = e.state === "starting" ? qsTr("Getting it ready…") : e.state !== "downloading" ? "" : e.progress > 0 ? qsTr("Downloading… %1%").arg(Math.round(e.progress * 100)) : qsTr("Downloading…");
        if (e.state === "ready")
            r.push({ kind: "toggle", id: "linkConvert", label: conv, sub: qsTr("Videos a phone can't play are converted for it"), on: !!s.convert, set: on => Link.set("convert", on) });
        else if (busy)
            r.push({ kind: "action", id: "linkConvert", icon: "downloading", label: conv, sub: busy });
        else
            r.push({ kind: "action", id: "linkConvert", icon: e.state === "error" ? "refresh" : "download", label: conv, sub: e.state === "error" ? (e.message || qsTr("It couldn't be downloaded")) + " · " + qsTr("Press to try again") : qsTr("For videos a phone can't play as they are. Press to download what it needs") });
        r.push({ kind: "text", id: "linkName", key: "linkName", label: name(qsTr("This PC's name")), sub: qsTr("How it shows on your phones"), value: s.name ?? "" });
        return r;
    }
    readonly property var sectionIcons: ({ system: "settings", tv: "tv", profile: "account_circle", look: "palette", games: "sports_esports", watch: "movie", plugins: "extension", music: "music_note", search: "search", leave: Os.enabled ? "power_settings_new" : "logout" })
    readonly property var tabs: allRows.filter(r => r.kind === "section").map(r => ({ id: r.id, label: r.label, icon: root.sectionIcons[r.id] ?? "settings", badge: r.id === "system" && (Updates.available || Updates.needsRestart) }))
    property string tab: ""
    readonly property int tabIndex: Math.max(0, tabs.findIndex(t => t.id === root.tab))
    // The focus is on the tabs (up from the first row), not a row.
    property bool tabsFocused: false
    // The open tab's rows.
    readonly property var rows: {
        const out = [], id = root.tabs[root.tabIndex]?.id;
        let cur = "";
        for (const r of root.allRows) {
            if (r.kind === "section")
                cur = r.id;
            else if (cur === id)
                out.push(r);
        }
        return out;
    }

    function setTab(i: int): void {
        const n = root.tabs.length;
        if (n === 0)
            return;
        root.tab = root.tabs[(i + n) % n].id;
        root.index = root.firstFrom(0, 1);
        root.confirm = "";
        // All the way up, its top margin included (positionViewAtBeginning stops short
        // of it, leaving the first row under the top fade).
        Qt.callLater(() => list.contentY = list.originY - list.topMargin);
    }
    readonly property var current: rows[index] ?? null

    backLabel: ""
    scrim: "none"
    selfAnimated: true
    outDuration: 320
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 320 : 560
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    readonly property var src: root.morphFrom ?? { x: 960 - 200, y: 540 - 40, width: 400, height: 80, radius: 40 }
    readonly property var dest: ({ x: (1920 - 1360) / 2, y: 90, width: 1360, height: 900 })

    function lerp(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }

    hints: root.tabsFocused ? [
        { button: "accept", label: qsTr("Open") },
        { button: "back", label: qsTr("Back") }
    ] : root.editing !== "" ? [
        { button: "accept", label: qsTr("Type") },
        { button: "x", label: qsTr("Delete") },
        { button: "options", label: qsTr("Done") },
        { button: "back", label: qsTr("Cancel") }
    ] : root.current?.folderKey ? [
        { button: "accept", label: qsTr("Choose folder") }
    ].concat(root.required(root.current.folderKey) ? [] : [{ button: "x", label: qsTr("Clear") }]).concat([
        { button: "back", label: qsTr("Back") }
    ]) : root.current?.kind === "choice" ? [
        { button: "accept", label: qsTr("Change") },
        { button: "back", label: qsTr("Back") }
    ] : [
        { button: "accept", label: qsTr("Select") },
        { button: "back", label: qsTr("Back") }
    ]

    Component.onCompleted: {
        if (root.section !== "")
            root.tab = root.section;
        root.index = root.firstFrom(0, 1);
        root.shown = 1;
    }

    // Rows that come and go above (Home Link's) leave the focus on the row it was on.
    property string focusId: ""
    onIndexChanged: root.focusId = root.rows[root.index]?.id ?? ""
    onRowsChanged: {
        // (They often change a few times at once: where you were before the first counts.)
        if (!root.place)
            root.place = { y: list.contentY, at: (list.itemAtIndex(root.index)?.y ?? 0) - list.contentY, rebuilt: false };
        if (list.count !== root.rows.length) {
            root.place.rebuilt = true;
            list.model = root.rows.length;
        }
        const i = root.focusId ? root.rows.findIndex(r => r.id === root.focusId && root.selectable(r)) : -1;
        if (i >= 0)
            root.index = i;
        else if (index >= rows.length || !selectable(rows[index]))
            index = firstFrom(Math.min(index, rows.length - 1), -1);
        root.focusId = root.rows[root.index]?.id ?? "";
        // Another number of rows builds the list again, from its top: the row you were on
        // stays where it was on screen.
        Qt.callLater(root.settle);
    }

    property var place: null

    function settle(): void {
        const p = root.place;
        let y = p.y;
        root.place = null;
        if (p.rebuilt) {
            list.positionViewAtIndex(root.index, ListView.Center);
            const it = list.itemAtIndex(root.index), top = list.originY - list.topMargin;
            const at = Math.max(20, Math.min(p.at, list.height - (it?.height ?? 0) - 40));
            y = Math.max(top, Math.min((it?.y ?? 0) - at, list.originY + list.contentHeight + list.bottomMargin - list.height));
        }
        list.contentY = y;
    }

    function selectable(r: var): bool {
        return r && r.kind !== "section" && r.kind !== "group" && r.kind !== "info" && r.kind !== "tmdb";
    }

    function firstFrom(i: int, dir: int): int {
        for (let k = i; k >= 0 && k < root.rows.length; k += dir)
            if (root.selectable(root.rows[k]))
                return k;
        for (let k = i; k >= 0 && k < root.rows.length; k -= dir)
            if (root.selectable(root.rows[k]))
                return k;
        return 0;
    }

    function required(key: string): bool {
        return key === "showsFolder" || key === "moviesFolder";
    }

    function setKey(key: string, value: var): void {
        TvConfig.data[key] = value;
        TvConfig.save();
    }

    readonly property var navPositions: ["bottom", "top", "left", "right"]
    readonly property var navNames: [qsTr("Bottom"), qsTr("Top"), qsTr("Left"), qsTr("Right")]
    readonly property int navIndex: Math.max(0, navPositions.indexOf(cfg.navPosition ?? "bottom"))

    // The active profile's Steam account on Play: ask every time, or always one.
    readonly property var steamPicks: ["all"].concat(Profiles.steamAccounts.map(a => a.account))
    readonly property int steamPickIndex: {
        const acc = Profiles.steamAccess(Profiles.active);
        if (acc === "all")
            return 0;
        if (Array.isArray(acc) && acc.length === 1)
            return Math.max(0, root.steamPicks.findIndex(n => n.toLowerCase() === acc[0].toLowerCase()));
        return -1;
    }
    readonly property string steamPickLabel: {
        if (root.steamPickIndex === 0)
            return qsTr("Ask every time");
        if (root.steamPickIndex < 0)
            return Profiles.steamSummary(Profiles.active);
        const a = Profiles.steamAccount(root.steamPicks[root.steamPickIndex]);
        return a ? (a.persona || a.account) : root.steamPicks[root.steamPickIndex];
    }

    function cycle(id: string, step: int): void {
        const lists = { navMouse: ["edges", "bar"], coverStyle: ["portrait", "mixed", "landscape"], gamesCovers: ["portrait", "mixed", "landscape"], homeCovers: ["portrait", "mixed", "landscape"], searchCovers: ["portrait", "mixed", "landscape"], watchLayout: ["grid", "home"], gamesLayout: ["home", "grid"], searchLayout: ["grid", "home"], detailsSide: ["right", "left"], screensaver: [0, 2, 5, 10, 15, 30, 60], idleSleep: [0, 15, 30, 60, 120], seasonLayout: ["tabs", "stacked"], libraryUpdates: ["ask", "off"] };
        if (id.startsWith("plug:")) {
            const [, pid, key] = id.split(":");
            const o = (SourcePlugins.source(pid)?.settings ?? []).find(x => x.id === key);
            if (!o)
                return;
            const i = Math.max(0, o.choices.findIndex(c => c.id === (TvConfig.data.pluginSettings?.[pid]?.[key] ?? o.default)));
            SourcePlugins.setSetting(pid, key, o.choices[(i + step + o.choices.length) % o.choices.length].id);
        } else if (lists[id]) {
            const v = lists[id];
            TvConfig.data[id] = v[(Math.max(0, v.indexOf(TvConfig.data[id] ?? v[0])) + step + v.length) % v.length];
            TvConfig.save();
        } else if (id === "steamPick") {
            const v = root.steamPicks;
            const next = v[(Math.max(0, root.steamPickIndex) + step + v.length) % v.length];
            Profiles.update(Profiles.current, { steam: next === "all" ? "all" : [next] });
        } else if (id === "navPosition") {
            TvConfig.data.navPosition = root.navPositions[(root.navIndex + step + 4) % 4];
            TvConfig.save();
        } else if (id === "audioOutput") {
            const n = root.audioChoices.length;
            TvConfig.data.audioOutput = root.audioChoices[(root.audioIndex + step + n) % n].name;
            TvConfig.save();
        } else {
            root.cycleOutput(step);
        }
    }

    function cycleOutput(step: int): void {
        const n = root.outputChoices.length;
        const o = root.outputChoices[(root.outputIndex + step + n) % n];
        TvConfig.data.outputName = o.name;
        TvConfig.data.outputEdid = o.edid;
        TvConfig.save();
    }

    function typeText(t: string): void {
        keyboard.type(t);
    }

    function finishEdit(save: bool): void {
        // A plugin's link isn't a setting: it's added from it.
        if (save && root.editing === "pluginLink" && root.draft.trim()) {
            root.linkMsg = qsTr("Adding…");
            SourcePlugins.install(root.draft.trim(), (ok, msg) => root.linkMsg = msg);
        } else if (save && root.editing === "linkName") {
            if (root.draft.trim())
                Link.set("name", root.draft.trim().slice(0, 40));
        } else if (save && root.editing !== "pluginLink")
            root.setKey(root.editing, root.draft.trim());
        root.editing = "";
    }

    function run(r: var): void {
        if (!r)
            return;
        const was = root.confirm;
        root.confirm = "";
        switch (r.kind) {
        case "toggle":
            if (r.set)
                r.set(!r.on);
            else
                root.setKey(r.key, !r.on);
            return;
        case "choice":
            root.cycle(r.id, 1);
            return;
        case "text":
            root.draft = root.cfg[r.key] ?? r.value ?? "";
            keyboard.text = root.draft;
            keyboard.row = 1;
            keyboard.col = 0;
            root.editing = r.key;
            return;
        }
        if (r.id === "addSourceLink") {
            root.draft = "";
            keyboard.text = "";
            keyboard.row = 1;
            keyboard.col = 0;
            root.editing = r.key;
            return;
        }
        if (r.system) {
            root.openSystem(r.system);
        } else if (r.id === "linkPair") {
            root.linkPair();
        } else if (r.id === "linkDevices") {
            root.linkDevices();
        } else if (r.id === "linkConvert") {
            if (r.icon !== "downloading")
                Link.send({ t: "engineInstall" });
        } else if (r.id === "linkFirewall") {
            Quickshell.clipboardText = Link.firewallCommand;
            root.confirm = "linkCopied";
        } else if (r.id === "addFolder") {
            root.browseFolder(path => {
                if (path && !root.cfg.libraryFolders.includes(path))
                    root.setKey("libraryFolders", Array.from(root.cfg.libraryFolders).concat([path]));
            }, "");
        } else if (r.id === "profiles") {
            root.openProfiles();
        } else if (r.id === "rescan") {
            Library.rescan();
        } else if (r.folderKey) {
            const start = root.cfg[r.folderKey] || "";
            root.browseFolder(path => {
                if (path)
                    root.setKey(r.folderKey, path.replace(/\/$/, ""));
            }, start);
        } else if (r.id === "addSource") {
            root.browseFolder(path => {
                if (!path)
                    return;
                root.sourceMsg = qsTr("Adding…");
                SourcePlugins.install(path, (ok, msg) => root.sourceMsg = msg);
            }, "");
        } else if (r.official) {
            const say = msg => root.officialMsg = Object.assign({}, root.officialMsg, { [r.official.id]: msg });
            // (Pressing again while it's being added does nothing.)
            if (root.officialMsg[r.official.id] === qsTr("Adding…"))
                return;
            say(qsTr("Adding…"));
            SourcePlugins.install(r.official.git, (ok, msg) => say(ok ? "" : msg));
        } else if (r.update !== undefined) {
            root.updateMsg = Object.assign({}, root.updateMsg, { [r.update]: qsTr("Updating…") });
            SourcePlugins.update(r.update, (ok, msg) => root.updateMsg = Object.assign({}, root.updateMsg, { [r.update]: msg }));
        } else if (r.source !== undefined) {
            if (was === r.id)
                SourcePlugins.remove(r.source, (ok, msg) => {
                    // An official one stays in the list, ready to add again: that says it.
                    if (SourcePlugins.official.some(o => o.id === r.source))
                        root.updateMsg = Object.assign({}, root.updateMsg, { [r.source]: ok ? "" : msg });
                    else
                        root.sourceMsg = ok ? qsTr("%1 removed").arg(r.label) : msg;
                });
            else
                root.confirm = r.id;
        } else if (r.id === "autoScan") {
            Importer.autoScan();
        } else if (r.id === "askAgain") {
            root.setKey("asked", "");
        } else if (r.id === "exportSettings") {
            root.browseFolder(path => {
                if (path)
                    TvConfig.exportTo(path);
            }, "");
        } else if (r.id === "importSettings") {
            root.browseSettings(path => {
                if (path)
                    TvConfig.importFrom(path);
            });
        } else if (r.id === "tour") {
            root.startTour();
        } else if (r.id === "clearStats") {
            if (was === r.id)
                Stats.clear();
            else
                root.confirm = r.id;
        } else if (r.id === "exit") {
            TvState.exit(false);
        } else if (r.folder !== undefined) {
            if (was === r.id)
                root.setKey("libraryFolders", Array.from(root.cfg.libraryFolders).filter(f => f !== r.folder));
            else
                root.confirm = r.id;
        }
    }

    function nav(a: string): bool {
        if (root.editing !== "") {
            if (a === "back") {
                root.finishEdit(false);
                return true;
            }
            if (a === "options") {
                root.finishEdit(true);
                return true;
            }
            keyboard.nav(a);
            return true;
        }
        if (root.tabsFocused) {
            switch (a) {
            case "left":
            case "right":
                root.setTab(root.tabIndex + (a === "right" ? 1 : -1));
                return true;
            case "down":
            case "accept":
                root.tabsFocused = false;
                return true;
            case "up":
                return true;
            }
        }
        switch (a) {
        case "up":
        case "down":
            {
                const dir = a === "down" ? 1 : -1;
                let moved = false;
                for (let k = root.index + dir; k >= 0 && k < root.rows.length; k += dir)
                    if (root.selectable(root.rows[k])) {
                        root.index = k;
                        moved = true;
                        break;
                    }
                // Up from the first row: to the tabs.
                if (!moved && dir < 0)
                    root.tabsFocused = true;
                root.confirm = "";
                return true;
            }
        case "left":
        case "right":
            if (root.current?.kind === "choice")
                root.cycle(root.current.id, a === "right" ? 1 : -1);
            else if (root.current?.kind === "toggle" && root.current.on !== (a === "right"))
                root.run(root.current);
            return true;
        case "prevPage":
        case "nextPage":
        case "prevTab":
        case "nextTab":
            // The next or previous tab.
            root.setTab(root.tabIndex + (a === "nextPage" || a === "nextTab" ? 1 : -1));
            return true;
        case "accept":
            root.run(root.current);
            return true;
        case "x":
            // Stop using a default folder (TV shows and Movies can only be changed).
            if (root.current?.folderKey && !root.required(root.current.folderKey))
                root.setKey(root.current.folderKey, "");
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45 * root.shown)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    Rectangle {
        id: panel

        x: root.lerp(root.src.x, root.dest.x, root.shown)
        y: root.lerp(root.src.y, root.dest.y, root.shown)
        width: root.lerp(root.src.width, root.dest.width, root.shown)
        height: root.lerp(root.src.height, root.dest.height, root.shown)
        radius: root.lerp(root.src.radius ?? 36, 44, root.shown)
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1))
        clip: true

        MouseArea {
            anchors.fill: parent
        }

        Item {
            width: root.dest.width
            height: root.dest.height
            opacity: Math.max(0, root.shown * 1.8 - 0.8)

            TText {
                x: 68
                y: 44
                text: qsTr("Settings")
                font.pixelSize: 44
                font.weight: 700
            }

            // The basic buttons, on the panel's corner.
            Hints {
                anchors.right: parent.right
                anchors.rightMargin: 52
                y: 60
                showHome: false
                hints: root.hints.filter(h => !(h.button === "accept" && h.label === qsTr("Select"))).map(h => h.button === "back" && root.editing === "" ? { button: "back", label: qsTr("Close") } : h)
            }

            // A tab per section, with LB / RB on either side.
            PageTabs {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 128
                tabs: root.tabs
                current: root.tabIndex
                focused: root.tabsFocused && root.editing === ""
                onStep: d => root.setTab(root.tabIndex + d)
                onPicked: i => {
                    root.tabsFocused = false;
                    root.setTab(i);
                }
            }

            ScrollFade {
                view: list
                base: panel.color
                atTop: true
            }

            ScrollFade {
                view: list
                base: panel.color
            }

            ListView {
                id: list

                x: 68 - 12
                y: 208
                width: root.dest.width - 2 * 68 + 24
                height: root.dest.height - y - 20
                clip: true
                interactive: false
                leftMargin: 12
                topMargin: 8
                bottomMargin: 40
                // A count, not the rows themselves: a change then updates the rows in
                // place instead of rebuilding the list (which jumped back to the top).
                // (Set by hand when the rows change, to stay where you were.)
                Component.onCompleted: model = root.rows.length
                currentIndex: root.index

                // An invisible highlight, so the list scrolls to keep the focused row in view.
                highlight: Item {}
                highlightFollowsCurrentItem: true
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: 140
                preferredHighlightEnd: height - 160
                highlightMoveDuration: 280

                delegate: Item {
                    id: row

                    required property int index
                    readonly property var modelData: root.rows[index] ?? ({})
                    readonly property bool on: root.index === index && root.editing === "" && !root.tabsFocused
                    readonly property bool isSection: modelData.kind === "section" || modelData.kind === "group"

                    width: list.width - 24
                    height: isSection ? (index === 0 ? 50 : 78) : modelData.kind === "tmdb" ? 96 : 84

                    // TMDB's notice and logo, as its terms ask.
                    Row {
                        visible: row.modelData.kind === "tmdb"
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 22

                        Image {
                            anchors.verticalCenter: parent.verticalCenter
                            source: Qt.resolvedUrl("../assets/tmdb.svg")
                            sourceSize.height: Math.ceil(22 * TvState.pixelScale)
                            height: 22
                            fillMode: Image.PreserveAspectFit
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 760
                            wrapMode: Text.Wrap
                            text: qsTr("This product uses the TMDB API but is not endorsed or certified by TMDB.")
                            font.pixelSize: 16
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                        }
                    }

                    TText {
                        visible: row.isSection
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 12
                        x: 8
                        text: row.modelData.label.toUpperCase()
                        font.pixelSize: 15
                        font.weight: 700
                        font.letterSpacing: 1.6
                        color: Colours.palette.m3primary
                    }

                    Rectangle {
                        visible: !row.isSection && row.modelData.kind !== "tmdb"
                        anchors.fill: parent
                        anchors.topMargin: 3
                        anchors.bottomMargin: 3
                        radius: 24
                        color: row.on ? Qt.alpha(Colours.palette.m3primary, 0.16) : Qt.alpha(Colours.palette.m3surfaceContainerHighest, 0.45)

                        Behavior on color {
                            CAnim {}
                        }

                        FocusRing {
                            anchors.fill: parent
                            radius: 28
                            shown: row.on
                        }

                        // A plugin's own icon, in front.
                        Glyph {
                            visible: !!row.modelData.lead
                            x: 26 + (32 - width) / 2
                            anchors.verticalCenter: parent.verticalCenter
                            icon: row.modelData.lead ?? ""
                            size: 32
                            color: Colours.palette.m3primary
                        }

                        Column {
                            x: row.modelData.lead ? 78 : 26
                            anchors.verticalCenter: parent.verticalCenter
                            // Buttons and switches need little on the right; values need more room.
                            width: parent.width - x - (row.modelData.kind === "info" ? 26 : row.modelData.kind === "action" ? 100 : row.modelData.kind === "toggle" ? 130 : 380)
                            spacing: 3

                            TText {
                                width: parent.width
                                elide: Text.ElideMiddle
                                text: row.modelData.label
                                font.pixelSize: 21
                                font.weight: 500
                                color: row.modelData.id === "exit" ? Colours.palette.m3error : Colours.palette.m3onSurface
                            }

                            TText {
                                width: parent.width
                                visible: text !== ""
                                elide: Text.ElideRight
                                text: row.modelData.sub ?? ""
                                font.pixelSize: 16
                                color: Qt.alpha(Colours.palette.m3onSurface, 0.62)
                            }
                        }

                        // Toggle
                        Rectangle {
                            visible: row.modelData.kind === "toggle"
                            anchors.right: parent.right
                            anchors.rightMargin: 26
                            anchors.verticalCenter: parent.verticalCenter
                            width: 64
                            height: 36
                            radius: 18
                            color: row.modelData.on ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.16)

                            Behavior on color {
                                CAnim {}
                            }

                            Rectangle {
                                x: row.modelData.on ? parent.width - width - 5 : 5
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26
                                height: 26
                                radius: 13
                                color: row.modelData.on ? Colours.palette.m3onPrimary : Qt.alpha(Colours.palette.m3onSurface, 0.7)

                                Behavior on x {
                                    Anim {
                                        type: Anim.FastSpatial
                                    }
                                }
                            }
                        }

                        // Value (choice, text)
                        Row {
                            visible: row.modelData.kind === "choice" || row.modelData.kind === "text"
                            anchors.right: parent.right
                            anchors.rightMargin: 22
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Symbol {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: row.modelData.kind === "choice"
                                text: "chevron_left"
                                size: 26
                                opacity: row.on ? 0.9 : 0.35
                            }

                            TText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, 320)
                                elide: Text.ElideRight
                                text: {
                                    const v = row.modelData.value ?? "";
                                    if (row.modelData.secret)
                                        return v ? "•".repeat(Math.min(12, v.length)) + v.slice(-4) : qsTr("Not set");
                                    return v || qsTr("Not set");
                                }
                                font.pixelSize: 19
                                color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
                            }

                            Symbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.kind === "choice" ? "chevron_right" : "edit"
                                size: 26
                                opacity: row.on ? 0.9 : 0.35
                            }
                        }

                        // Something waiting on that page (an update).
                        Rectangle {
                            visible: !!row.modelData.badge
                            anchors.right: parent.right
                            anchors.rightMargin: 66
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14
                            height: 14
                            radius: 7
                            color: Colours.palette.m3primary
                        }

                        Symbol {
                            visible: row.modelData.kind === "action"
                            anchors.right: parent.right
                            anchors.rightMargin: 26
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.icon ?? "chevron_right"
                            size: 28
                            color: row.modelData.id === "exit" || root.confirm === row.modelData.id ? Colours.palette.m3error : Colours.palette.m3onSurface
                            opacity: row.on ? 1 : 0.5
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !row.isSection && root.editing === ""
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: if (TvConfig.data.hoverFocus && root.selectable(row.modelData)) {
                                root.tabsFocused = false;
                                root.index = row.index;
                            }
                            onClicked: {
                                root.tabsFocused = false;
                                // A click selects the row too (hover doesn't, by default).
                                if (root.selectable(row.modelData))
                                    root.index = row.index;
                                root.run(row.modelData);
                            }
                        }
                    }
                }
            }
        }
    }

    // While typing: the page dims a little, the entry sits bottom centre.
    Rectangle {
        anchors.fill: parent
        z: 9
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.55)
        opacity: root.editing !== "" ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }
    }

    // Editing a text setting: bottom right, clear of the rows.
    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 96
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 96
        z: 10
        width: keyboard.implicitWidth + 64
        height: editCol.implicitHeight + 64
        radius: 32
        color: Colours.palette.m3surfaceContainerHigh
        opacity: root.editing !== "" ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }

        Column {
            id: editCol

            x: 32
            y: 32
            spacing: 22

            TText {
                text: root.rows.find(r => r.key === root.editing)?.label ?? ""
                font.pixelSize: 24
                font.weight: 600
            }

            Rectangle {
                width: keyboard.implicitWidth
                height: 60
                radius: 30
                color: Colours.palette.m3surfaceContainer
                border.width: 3
                border.color: Colours.palette.m3primary

                TText {
                    x: 24
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 48
                    elide: Text.ElideLeft
                    text: root.draft !== "" ? ((root.rows.find(r => r.key === root.editing)?.secret ?? false) && root.draft.length > 8 ? root.draft.slice(0, 4) + "…" + root.draft.slice(-4) : root.draft) : qsTr("Type, or paste with the Paste key")
                    font.pixelSize: 22
                    color: root.draft !== "" ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.5)
                }
            }

            Keyboard {
                id: keyboard

                text: root.draft
                secret: root.rows.find(r => r.key === root.editing)?.secret ?? false
                onEdited: t => root.draft = t
                onDone: root.finishEdit(true)
            }
        }
    }
}
