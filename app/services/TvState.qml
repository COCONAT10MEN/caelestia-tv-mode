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
    property string runningTitle: ""
    // Full-screen pages over the tabs (details, show page, settings, player ...).
    property var pages: []

    // The output TV mode is on, and how it reads on the boot line.
    property string screenName: ""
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
