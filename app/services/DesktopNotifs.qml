pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The desktop's notifications, so nobody on the couch is cut off from them. Caelestia
// keeps its list in ~/.local/state/caelestia/notifs.json (written a few seconds after
// each change); dismissing here dismisses on the desktop too. There is no "open": that
// would take you out of TV mode. (On Caelestia TV OS there are none.)
Singleton {
    id: root

    // Newest first: { id, time, summary, body, appName, appIcon, image, urgency }
    property var items: []
    readonly property int count: items.length
    // Ones dismissed here that the file still lists until Caelestia saves again.
    property var gone: ({})
    property var known: ({})
    property bool primed: false

    // A notification that arrived while TV mode is open.
    signal arrived(var n)

    // Quiet on the desktop while TV mode is on screen (no chimes or pop-ups; they show
    // here instead): Caelestia's named hold, so your own Do Not Disturb is left alone.
    readonly property bool quiet: TvState.onScreen && !TvState.leaving
    onQuietChanged: root.hold(root.quiet)
    function hold(on: bool): void {
        if (!Quickshell.env("TV_DRY_RUN") && !Os.enabled)
            Quickshell.execDetached(["qs", "-c", "caelestia", "ipc", "call", "notifs", "setDndHold", "tv-mode", on ? "true" : "false"]);
    }

    function dismiss(id: string): void {
        const g = Object.assign({}, root.gone);
        g[id] = true;
        root.gone = g;
        root.items = root.items.filter(n => n.id !== id);
        Quickshell.execDetached(["gdbus", "call", "--session", "-d", "org.freedesktop.Notifications", "-o", "/org/freedesktop/Notifications", "-m", "org.freedesktop.Notifications.CloseNotification", String(id)]);
    }

    function clearAll(): void {
        const g = Object.assign({}, root.gone);
        for (const n of root.items)
            g[n.id] = true;
        root.gone = g;
        root.items = [];
        Quickshell.execDetached(["qs", "-c", "caelestia", "ipc", "call", "notifs", "clear"]);
    }

    function parse(text: string): void {
        let data = [];
        try {
            data = JSON.parse(text);
        } catch (e) {
            return;
        }
        if (!Array.isArray(data))
            return;
        const list = data.filter(n => n && n.id !== undefined && !root.gone[String(n.id)]).map(n => ({
                    id: String(n.id),
                    time: new Date(n.time).getTime() || 0,
                    summary: n.summary ?? "",
                    body: n.body ?? "",
                    appName: n.appName ?? "",
                    appIcon: n.appIcon ?? "",
                    image: n.image ?? "",
                    urgency: n.urgency ?? 1
                }));
        list.sort((a, b) => b.time - a.time);
        const k = Object.assign({}, root.known);
        for (const n of list) {
            if (!k[n.id]) {
                k[n.id] = true;
                if (root.primed)
                    root.arrived(n);
            }
        }
        root.known = k;
        root.items = list;
        root.primed = true;
    }

    FileView {
        path: Os.enabled ? "" : (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/caelestia/notifs.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.parse(text())
    }
}
