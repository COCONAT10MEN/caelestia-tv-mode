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
        { key: "apps", label: qsTr("Apps"), icon: "apps" }
    ]

    property int tab: 0
    // "header" (top bar) or "content" (the tab's own items).
    property string zone: "content"
    property bool booting: true
    property bool leaving: false
    // A game or app TV mode launched is running: the TV UI is hidden until it exits.
    property bool steppedAside: false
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

    // How the 1920 x 1080 layout maps to the screen (TvRoot keeps these current).
    // At exactly 1:1 text is drawn natively, hinted to the pixel grid like the desktop
    // shell; on a scaled-up layout (a 4K TV at 100 %) it is drawn as curves instead,
    // which stay sharp at any scale.
    property real uiScale: 1
    property real pixelScale: 1
    readonly property bool crispText: Math.abs(uiScale - 1) < 0.001
    property string modeText: ""

    readonly property string userName: {
        const n = TvConfig.data.profileName || root.realName || Quickshell.env("USER") || "";
        return n.length > 0 ? n.charAt(0).toUpperCase() + n.slice(1) : "";
    }
    property string realName: ""

    signal exitRequested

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

    function exit(): void {
        if (!root.leaving) {
            root.leaving = true;
            root.exitRequested();
        }
    }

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
}
