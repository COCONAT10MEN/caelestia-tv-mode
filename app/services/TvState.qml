pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Where TV mode is: which screen it is on, the boot animation, the active tab, and
// whether it has stepped aside for a game or app.
Singleton {
    id: root

    readonly property var tabs: [
        { key: "home", label: qsTr("Home"), icon: "home" },
        { key: "games", label: qsTr("Games"), icon: "sports_esports" },
        { key: "watch", label: qsTr("Watch"), icon: "smart_display" },
        { key: "music", label: qsTr("Music"), icon: "music_note" },
        { key: "search", label: qsTr("Search"), icon: "search" }
    ]

    property int tab: 0
    // "header" (top bar) or "content" (the tab's own items).
    property string zone: "content"
    property bool booting: true
    // A tab's search is open over it, nothing typed yet (the tab's top row makes way).
    property bool searching: false
    // A menu open out of a page's button (Download): how far, so what's under it steps back.
    property real buttonMenu: 0
    // The backdrop picture behind the pages (for a menu's frosted blur).
    property Item backdropItem: null
    property bool leaving: false
    // Hidden while TV mode's own downloads finish (the desktop works as usual); it
    // closes itself when they're done, or comes back when TV mode is opened again.
    property bool background: false
    readonly property bool downloading: Downloads.own.some(o => o.state !== "failed")
    // A game or app TV mode launched is running: the TV UI is hidden until it exits.
    property bool steppedAside: false
    // TV mode's window is up (false while a game or plain mpv has the screen): endless
    // animations and background checks pause meanwhile, so they cost a game nothing.
    property bool onScreen: true
    // Black over the whole UI: the hand-over to and from the video player.
    property bool curtain: false
    // How much of TV mode is on screen (0..1): it fades in over the desktop, out to a
    // game or the desktop. The window is unmapped only once this reaches 0.
    property real presence: 0
    property string runningTitle: ""
    // Full-screen pages over the tabs (details, show page, settings, player ...).
    property var pages: []

    // The output TV mode is on, and how it reads on the boot line.
    property string screenName: ""
    // The TV's model name (its sound output is named after it).
    property string screenModel: ""

    // How the 1920 x 1080 layout maps to the screen (TvRoot keeps these current).
    // At exactly 1:1 text is drawn natively, hinted to the pixel grid like the desktop
    // shell; on a scaled-up layout (a 4K TV at 100 %) it is drawn as curves instead,
    // which stay sharp at any scale.
    property real uiScale: 1
    property real pixelScale: 1
    // How much of the bottom of a screen the navigation bar covers (screen units).
    property real bottomInset: 0
    // How far the navigation bar pushes a tab's first row down, when it's at the top.
    property real topInset: 0
    readonly property bool crispText: Math.abs(uiScale - 1) < 0.001
    property string modeText: ""

    readonly property string userName: {
        const n = TvConfig.data.profileName || root.realName || Quickshell.env("USER") || "";
        return n.length > 0 ? n.charAt(0).toUpperCase() + n.slice(1) : "";
    }
    property string realName: ""

    // Material Symbols with FILL=1 baked in and the overlapping shapes merged. The
    // variable font draws filled icons from overlapping pieces, which leaves a faint
    // seam across many of them at TV sizes; this copy draws them solid.
    // 12-hour clock with AM/PM, or 24-hour: the desktop's setting, and on "Auto" the
    // system's time format.
    // The desktop's clock setting (Caelestia's shell.json): "Auto", "TwelveHour" or "TwentyFourHour".
    property string clockFormat: "Auto"
    readonly property bool twelveHour: clockFormat === "TwelveHour" || (clockFormat !== "TwentyFourHour" && /a/i.test(Qt.locale().timeFormat(Locale.ShortFormat)))

    readonly property string filledFont: filledLoader.status === FontLoader.Ready ? filledLoader.name : ""

    FontLoader {
        id: filledLoader

        source: Qt.resolvedUrl("../assets/fonts/MaterialSymbolsRoundedFilled.ttf")
    }

    // Rubik, for when it isn't installed (Arch has no package of it).
    FontLoader {
        source: Os.enabled ? Qt.resolvedUrl("../assets/fonts/Rubik.ttf") : ""
    }

    signal exitRequested
    // Leaving with downloads going: ask first (ui/LeavePage.qml). On Caelestia TV OS there
    // is nowhere to leave to: always asked, and it's sleep, restart or power off.
    signal askLeave

    function pushPage(page: var): void {
        root.pages = root.pages.concat([page]);
    }

    function popPage(): bool {
        if (root.pages.length === 0)
            return false;
        root.pages = root.pages.slice(0, -1);
        return true;
    }

    function setTab(i: int): void {
        root.tab = (i + root.tabs.length) % root.tabs.length;
    }

    // "asking" (downloads going: the choice is on screen), "background" (hidden, still
    // downloading: left that way) or "leaving". force: stop the downloads and go.
    function exit(force: bool): string {
        if (Os.enabled) {
            root.askLeave();
            return "asking";
        }
        if (root.leaving)
            return "leaving";
        if (!force && root.background)
            return "background";
        if (!force && root.downloading) {
            root.askLeave();
            return "asking";
        }
        if (root.downloading)
            SourcePlugins.cancel("");
        root.leaving = true;
        root.exitRequested();
        return "leaving";
    }

    function toBackground(): void {
        if (Os.enabled)
            return;
        if (Player.running)
            Player.send("quit");
        if (Music.playing)
            Music.pause();
        root.background = true;
    }

    // All done while hidden: closes for good.
    onDownloadingChanged: if (!root.downloading && root.background) root.exit(true)

    // The user's real name, for "Welcome back, <name>".
    Process {
        running: true
        command: ["getent", "passwd", Quickshell.env("USER") || ""]
        stdout: StdioCollector {
            onStreamFinished: {
                const gecos = (text.split(":")[4] || "").split(",")[0].trim();
                if (gecos.length > 0)
                    root.realName = gecos;
            }
        }
    }

    // "3840 × 2160 @ 60 Hz" for the boot line, from KScreen.
    function readMode(): void {
        modeProc.running = true;
    }

    Process {
        id: modeProc

        command: ["kscreen-doctor", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    const o = (d.outputs || []).find(o => o.name === root.screenName);
                    const m = o && (o.modes || []).find(m => String(m.id) === String(o.currentModeId));
                    if (m)
                        root.modeText = `${m.size.width} × ${m.size.height} @ ${Math.round(m.refreshRate)} Hz`;
                } catch (e) {}
            }
        }
    }

    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/caelestia/shell.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const j = JSON.parse(text());
                const cf = j?.services?.clockFormat;
                const old = j?.services?.useTwelveHourClock;
                root.clockFormat = typeof cf === "string" ? cf : typeof old === "boolean" ? (old ? "TwelveHour" : "TwentyFourHour") : "Auto";
            } catch (e) {}
        }
    }
}
