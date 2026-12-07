pragma ComponentBehavior: Bound
// caelestia-tv-mode:managed
// Installed into the shell by the Caelestia TV Mode plugin
// (https://github.com/COCONAT10MEN/caelestia-tv-mode) and removed by its revert.
// Settings -> Display & Sound -> TV Mode. TV mode itself runs as its own process;
// this page only edits ~/.config/caelestia/tv-mode.json and starts or stops it.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import qs.components.filedialog
import qs.utils

PageBase {
    id: root

    readonly property string pluginDir: "@PLUGIN_DIR@"
    readonly property string tvBin: root.pluginDir + "/bin/tv-mode"
    readonly property string configPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/caelestia/tv-mode.json"

    // The config as it is on disk; keys this page does not know are kept as they are.
    property var cfg: ({})
    property bool running: false
    property bool chordsReady: true

    readonly property var defaults: ({
            outputName: "",
            outputEdid: "",
            autoStart: true,
            exitOnDisconnect: true,
            dynamicColour: true,
            showConnection: true,
            profileName: "",
            steam: true,
            atlauncher: true,
            atlauncherDir: "",
            libraryFolders: [],
            metadataKey: "",
            steamKey: "",
            steamFriends: true,
            steamWishlist: true,
            fetchArtwork: true,
            hiddenApps: [],
            appsFullscreen: true,
            autoplayNext: true,
            showsFolder: "",
            moviesFolder: "",
            musicFolder: ""
        })

    function shortPath(p: string): string {
        const home = Quickshell.env("HOME");
        return p.startsWith(home + "/") ? "~" + p.substring(home.length) : p;
    }

    // Which folder setting the folder dialog is choosing for.
    property string pickingFor: ""

    function get(key: string): var {
        const v = root.cfg[key];
        return v === undefined ? root.defaults[key] : v;
    }

    function set(key: string, value: var): void {
        const next = Object.assign({}, root.cfg);
        next[key] = value;
        root.cfg = next;
        file.setText(JSON.stringify(next, null, 4) + "\n");
    }

    function screenKey(s: var): string {
        return s && (s.model || s.serialNumber) ? `${s.model ?? ""}|${s.serialNumber ?? ""}` : "";
    }

    // ------------------------------------------------------------------ the TV

    // Plain data for the TV menu; Variants turns it into menu items and keeps
    // the ones that did not change.
    readonly property var screenOptions: {
        const out = [{ value: "", edid: "", text: qsTr("Automatic: any HDMI screen"), icon: "auto_awesome" }];
        const seen = {};
        for (const s of Quickshell.screens) {
            seen[s.name] = true;
            out.push({ value: s.name, edid: root.screenKey(s), text: s.model ? `${s.model} (${s.name})` : s.name, icon: "tv" });
        }
        const saved = root.get("outputName");
        if (saved && !seen[saved])
            out.push({ value: saved, edid: root.get("outputEdid"), text: qsTr("%1 (not connected)").arg(saved), icon: "tv_off" });
        return out;
    }

    readonly property Variants screenItems: Variants {
        model: root.screenOptions

        MenuItem {
            required property var modelData
            readonly property string edid: modelData.edid

            text: modelData.text
            icon: modelData.icon
            value: modelData.value
        }
    }

    function activeScreenItem(): var {
        const want = root.get("outputName");
        const items = root.screenItems.instances;
        for (let i = 0; i < items.length; i++)
            if (items[i].value === want)
                return items[i];
        return items[0] ?? null;
    }

    // Non-visual helpers: PageBase only takes items as children.
    Item {
        visible: false

        FileDialog {
            id: folderDialog

            selectFolder: true
            title: root.pickingFor === "moviesFolder" ? qsTr("Choose the movies folder") : root.pickingFor === "musicFolder" ? qsTr("Choose the music folder") : qsTr("Choose the TV shows folder")
            cwd: Paths.cwdSegments(root.get(root.pickingFor || "showsFolder"))
            onAccepted: path => root.set(root.pickingFor, path.replace(/^file:\/\//, "").replace(/\/+$/, ""))
        }


        FileView {
            id: file

            path: root.configPath
            watchChanges: true
            printErrors: false
            onLoaded: {
                try {
                    root.cfg = JSON.parse(text() || "{}") ?? {};
                } catch (e) {
                    root.cfg = {};
                }
            }
            onLoadFailed: root.cfg = {}
            onFileChanged: reload()
        }

        Process {
            id: runningCheck

            command: [root.tvBin, "running"]
            onExited: code => root.running = code === 0
        }

        // Is the KDE Key Chords add-on (for Meta+T+V) running?
        Process {
            id: chordCheck

            command: ["systemctl", "--user", "is-active", "--quiet", "key-chords.service"]
            onExited: code => root.chordsReady = code === 0
        }

        Timer {
            interval: 2000
            repeat: true
            triggeredOnStart: true
            running: root.visible
            onTriggered: {
                if (!runningCheck.running)
                    runningCheck.running = true;
                if (!chordCheck.running)
                    chordCheck.running = true;
            }
        }
    }

    // ------------------------------------------------------------------ shortcut

    readonly property var shortcut: {
        const _ = KeybindsModel.keybinds;
        const hits = KeybindsModel.query("tvMode").filter(k => k.name === "tvMode");
        return hits[0] ?? null;
    }

    Loader {
        id: dialogLoader

        active: false
        sourceComponent: KeyCaptureDialog {
            onConfirm: (name, newKey) => KeybindsModel.setKey(name, newKey)
            onClear: name => KeybindsModel.setKey(name, "")
            onUnblocked: dialogLoader.active = false
        }
    }

    title: qsTr("TV Mode")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        StyledText {
            Layout.fillWidth: true
            Layout.bottomMargin: Tokens.spacing.normal
            text: qsTr("A full-screen home for your TV, made for a controller: games, movies, shows and apps. It runs on its own, apart from the desktop, so nothing it does can take the desktop down. Hold the Home button (or Esc) to leave it.")
            color: Colours.palette.m3onSurfaceVariant
            font: NexusStyle.secondaryFont
            wrapMode: Text.Wrap
        }

        RowButton {
            Layout.fillWidth: true
            first: true
            last: true
            icon: root.running ? "close" : "live_tv"
            text: root.running ? qsTr("Close TV mode") : qsTr("Open TV mode now")
            subtext: root.running ? qsTr("TV mode is running") : qsTr("Opens on the TV if it is connected, otherwise on this screen")
            onClicked: {
                if (root.running)
                    Quickshell.execDetached([root.tvBin, "close"]);
                else
                    Quickshell.execDetached([root.tvBin, "open", root.get("outputName") || (Kwin.cursorOutputName?.() ?? "")]);
                root.running = !root.running;
            }
        }

        SectionHeader {
            text: qsTr("Your TV")
        }

        SelectRow {
            Layout.fillWidth: true
            first: true
            label: qsTr("TV")
            subtext: qsTr("The screen TV mode belongs to")
            fallbackIcon: "tv"
            menuItems: root.screenItems.instances
            active: root.activeScreenItem()
            onSelected: item => {
                if (item.value === root.get("outputName"))
                    return;
                const next = Object.assign({}, root.cfg, { outputName: item.value, outputEdid: item.edid });
                root.cfg = next;
                file.setText(JSON.stringify(next, null, 4) + "\n");
            }
        }

        ToggleRow {
            Layout.fillWidth: true
            text: qsTr("Start when the TV is connected")
            subtext: qsTr("Turning the TV on, or plugging it in, opens TV mode on it")
            checked: root.get("autoStart")
            onToggled: root.set("autoStart", checked)
        }

        ToggleRow {
            Layout.fillWidth: true
            text: qsTr("Close when the TV is disconnected")
            checked: root.get("exitOnDisconnect")
            onToggled: root.set("exitOnDisconnect", checked)
        }

        ShortcutRow {
            Layout.fillWidth: true
            visible: root.shortcut !== null
            actionName: "tvMode"
            label: qsTr("Open or close on the focused screen")
            keybind: root.shortcut?.bind ?? ""
            isOverridden: root.shortcut?.isOverridden ?? false
            isShell: true
            onAddClicked: target => {
                dialogLoader.active = true;
                dialogLoader.item.shortcutName = "tvMode";
                dialogLoader.item.currentKey = root.shortcut?.bind ?? "";
                dialogLoader.item.targetItem = target;
                dialogLoader.item.open();
            }
            onKeybindEdited: newKey => KeybindsModel.setKey("tvMode", newKey)
            onResetClicked: KeybindsModel.resetKey("tvMode")
        }

        InfoRow {
            Layout.fillWidth: true
            last: true
            icon: "keyboard_command_key"
            label: qsTr("Meta+T+V also opens or closes it")
            wrapSubtext: true
            subtext: root.chordsReady ? qsTr("Hold Meta, press T, then V. Meta+T and Meta+V on their own work as before.") : qsTr("Setting up… this needs the free KDE Key Chords add-on, which TV mode installs for you when Caelestia starts (it needs internet once).")
        }

        SectionHeader {
            text: qsTr("Look")
        }

        ToggleRow {
            Layout.fillWidth: true
            first: true
            text: qsTr("Colours from the artwork")
            subtext: qsTr("The colours follow the game, movie or show in focus")
            checked: root.get("dynamicColour")
            onToggled: root.set("dynamicColour", checked)
        }

        ToggleRow {
            Layout.fillWidth: true
            text: qsTr("Show the TV's name and mode on start")
            checked: root.get("showConnection")
            onToggled: root.set("showConnection", checked)
        }

        TextFieldRow {
            Layout.fillWidth: true
            last: true
            label: qsTr("Your name")
            subtext: qsTr("Used in the greeting; empty uses your account's name")
            value: root.get("profileName")
            placeholderText: qsTr("Account name")
            onEditingFinished: v => root.set("profileName", v.trim())
        }

        SectionHeader {
            text: qsTr("Games")
        }

        ToggleRow {
            Layout.fillWidth: true
            first: true
            text: qsTr("Steam")
            subtext: qsTr("Every library folder Steam knows about")
            checked: root.get("steam")
            onToggled: root.set("steam", checked)
        }

        TextFieldRow {
            Layout.fillWidth: true
            visible: root.get("steam")
            label: qsTr("More Steam library folders")
            subtext: qsTr("Only if a library is missing; separate folders with commas")
            value: (root.get("libraryFolders") ?? []).join(", ")
            placeholderText: qsTr("/mnt/Games/Steam")
            onEditingFinished: v => root.set("libraryFolders", v.split(",").map(x => x.trim()).filter(x => x !== ""))
        }

        ToggleRow {
            Layout.fillWidth: true
            text: qsTr("ATLauncher")
            subtext: qsTr("Minecraft instances")
            checked: root.get("atlauncher")
            onToggled: root.set("atlauncher", checked)
        }

        TextFieldRow {
            Layout.fillWidth: true
            visible: root.get("atlauncher")
            label: qsTr("ATLauncher folder")
            subtext: qsTr("Empty finds it on its own")
            value: root.get("atlauncherDir")
            placeholderText: qsTr("Automatic")
            onEditingFinished: v => root.set("atlauncherDir", v.trim())
        }

        ToggleRow {
            Layout.fillWidth: true
            text: qsTr("Download missing artwork")
            subtext: qsTr("Covers and backdrops from Steam's store when a game has none on disk")
            checked: root.get("fetchArtwork")
            onToggled: root.set("fetchArtwork", checked)
        }

        TextFieldRow {
            Layout.fillWidth: true
            last: true
            label: qsTr("Steam Web API key")
            subtext: qsTr("Optional: friends playing on Home, every game you own in Games, and every achievement. Free from steamcommunity.com/dev/apikey. Stays on this computer.")
            value: root.get("steamKey")
            placeholderText: qsTr("Not set")
            field.echoMode: TextInput.Password
            onEditingFinished: v => root.set("steamKey", v.trim())
        }

        SectionHeader {
            text: qsTr("Watch")
        }

        RowButton {
            Layout.fillWidth: true
            first: true
            icon: "live_tv"
            trailingIcon: "folder_open"
            text: qsTr("TV shows folder")
            subtext: root.get("showsFolder") ? root.shortPath(root.get("showsFolder")) : qsTr("Not set. New shows put in this folder show up in TV mode by themselves.")
            onClicked: {
                root.pickingFor = "showsFolder";
                folderDialog.open();
            }
        }

        RowButton {
            Layout.fillWidth: true
            icon: "movie"
            trailingIcon: "folder_open"
            text: qsTr("Movies folder")
            subtext: root.get("moviesFolder") ? root.shortPath(root.get("moviesFolder")) : qsTr("Not set. New movies put in this folder show up in TV mode by themselves.")
            onClicked: {
                root.pickingFor = "moviesFolder";
                folderDialog.open();
            }
        }

        RowButton {
            Layout.fillWidth: true
            visible: root.get("showsFolder") !== "" || root.get("moviesFolder") !== ""
            icon: "folder_off"
            text: qsTr("Stop using these folders")
            subtext: qsTr("What's already in the library stays")
            onClicked: {
                root.set("showsFolder", "");
                root.set("moviesFolder", "");
            }
        }

        InfoRow {
            Layout.fillWidth: true
            icon: "fact_check"
            wrapSubtext: true
            label: qsTr("How new videos are added")
            subtext: qsTr("When TV mode is open, it checks these folders. What it's sure about is added straight away; anything else waits in Watch → “New to check” so you can confirm it first.")
        }

        ToggleRow {
            Layout.fillWidth: true
            text: qsTr("Play the next episode automatically")
            checked: root.get("autoplayNext")
            onToggled: root.set("autoplayNext", checked)
        }

        TextFieldRow {
            Layout.fillWidth: true
            label: qsTr("TMDB API key")
            subtext: qsTr("Optional: posters, backdrops and episode names for movies and shows. Stays on this computer.")
            value: root.get("metadataKey")
            placeholderText: qsTr("Not set")
            field.echoMode: TextInput.Password
            onEditingFinished: v => root.set("metadataKey", v.trim())
        }

        // TMDB's terms ask for their logo and this notice wherever their data is used.
        InfoRow {
            Layout.fillWidth: true
            last: true
            wrapSubtext: true
            label: qsTr("Movie and show details from TMDB")
            subtext: qsTr("This product uses the TMDB API but is not endorsed or certified by TMDB.")
            leadingComponent: Image {
                source: "file://" + root.pluginDir + "/app/assets/tmdb.svg"
                width: 120
                height: Math.round(120 * 35.52 / 273.42)
                sourceSize.width: 240
                fillMode: Image.PreserveAspectFit
            }
        }

        SectionHeader {
            text: qsTr("Music")
        }

        RowButton {
            Layout.fillWidth: true
            first: true
            last: root.get("musicFolder") === ""
            icon: "library_music"
            trailingIcon: "folder_open"
            text: qsTr("Music folder")
            subtext: root.get("musicFolder") ? root.shortPath(root.get("musicFolder")) : qsTr("Your Music folder. Songs in it show up in TV mode's Music tab by themselves.")
            onClicked: {
                root.pickingFor = "musicFolder";
                folderDialog.open();
            }
        }

        RowButton {
            Layout.fillWidth: true
            last: true
            visible: root.get("musicFolder") !== ""
            icon: "undo"
            text: qsTr("Use the Music folder again")
            subtext: qsTr("Back to your usual Music folder")
            onClicked: root.set("musicFolder", "")
        }

        SectionHeader {
            text: qsTr("Apps")
        }

        ToggleRow {
            Layout.fillWidth: true
            first: true
            last: (root.get("hiddenApps") ?? []).length === 0
            text: qsTr("Open apps full screen")
            checked: root.get("appsFullscreen")
            onToggled: root.set("appsFullscreen", checked)
        }

        RowButton {
            Layout.fillWidth: true
            last: true
            visible: (root.get("hiddenApps") ?? []).length > 0
            icon: "visibility"
            text: qsTr("Show hidden apps again")
            subtext: qsTr("%n app(s) hidden on the TV", "", (root.get("hiddenApps") ?? []).length)
            onClicked: root.set("hiddenApps", [])
        }
    }
}
