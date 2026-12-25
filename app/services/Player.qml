pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Videos. They play inside TV mode (the player page, ui/PlayerPage.qml, with libmpv
// from the TvMpv module built from player/). If that module isn't built (no compiler,
// or still building on the very first run), plain mpv plays full screen on the TV
// instead. Positions go into History for Resume either way.
Singleton {
    id: root

    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""
    readonly property string runtime: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/caelestia-tv-mode"

    // The video module loaded: videos play in TV mode's own window.
    readonly property bool embedded: {
        const c = Qt.createComponent(Qt.resolvedUrl("../ui/PlayerVideo.qml"), Component.PreferSynchronous);
        const ok = c.status === Component.Ready;
        if (!ok)
            console.warn("[tv] video module not available, using plain mpv:", c.errorString());
        return ok;
    }

    // The player page is up (or the fallback mpv is running).
    property bool open: false
    readonly property bool running: open || external
    // Plain mpv (the fallback) has the screen: TV mode waits behind it.
    readonly property bool external: proc.running || waiting
    // A video is playing (not paused): the screen stays awake.
    property bool playing: false
    property var current: null
    property int serial: 0
    // The player page itself, while it's up (Link reads and controls it).
    property Item page: null

    // TvRoot opens the player page for this.
    signal requested(var playlist)
    // Close the player (IPC "quit").
    signal quitRequested

    // IPC: "quit", or "act <action>" as from the controller.
    function send(line: string): void {
        if (line === "quit") {
            if (root.open)
                root.quitRequested();
            else if (proc.running)
                proc.running = false;
        } else if (line.startsWith("act ") && root.open) {
            Input.send(line.slice(4), false);
        }
    }

    function play(playlist: var): void {
        if (!playlist?.items?.length || root.running)
            return;
        // shortcut: plain mpv gets only the chosen video from an online source, without
        // the source's headers; fine while the video module is the normal way to play.
        const first = playlist.items[playlist.index ?? 0];
        // On a device that's away.
        const why = Link.why(first.on);
        if (why) {
            Link.say(why, "cloud_off");
            return;
        }
        if (!root.embedded && !first.source && first.plugin) {
            SourcePlugins.stream(first.plugin, first.remoteKind, first.remote, s => {
                if (s)
                    root.play(Object.assign({}, playlist, { items: [Object.assign({}, first, { source: s.url, subs: s.subtitles.map(x => x.url) })], index: 0 }));
            }, first.id);
            return;
        }
        root.current = playlist.items[playlist.index ?? 0];
        if (!playlist.trailer)
            Stats.videoStart(playlist);
        playlist.autoplayNext = TvConfig.data.autoplayNext;
        if (root.embedded) {
            root.open = true;
            root.requested(playlist);
            return;
        }
        root.serial++;
        const path = `${root.runtime}/playlist-${root.serial}.json`;
        listFile.path = path;
        proc.command = [root.pluginDir + "/bin/tv-player", "run", TvState.screenName, path];
        root.waiting = true;
        TvState.curtain = true;
        listFile.setText(JSON.stringify(playlist));
        // (A trailer isn't something you watched.)
        if (!playlist.trailer) {
            History.played(root.current.id);
            Stats.videoPlayed(root.current.id);
        }
    }

    // From the player page.
    // Steam trailers ("trailer:…") play like anything else but aren't kept as watched.
    function kept(id: string): bool {
        return !String(id).startsWith("trailer:");
    }

    function started(id: string): void {
        if (!root.kept(id))
            return;
        History.played(id);
        Stats.videoPlayed(id);
    }

    function position(id: string, t: real, d: real): void {
        if (!root.kept(id))
            return;
        if (d > 0)
            History.update(id, { position: t, duration: d, lastPlayed: Math.floor(Date.now() / 1000), watched: t / d > 0.95 });
        Stats.videoAt(id, t);
    }

    function finished(id: string, d: real): void {
        if (!root.kept(id))
            return;
        History.update(id, { watched: true, position: 0, duration: d ?? 0, lastPlayed: Math.floor(Date.now() / 1000) });
        Stats.videoFinished(id);
    }

    function closed(): void {
        root.open = false;
        root.current = null;
    }

    // ------------------------------------------------------------- plain mpv fallback

    property bool waiting: false

    FileView {
        id: listFile

        printErrors: false
        atomicWrites: true
        onSaved: {
            if (!root.waiting)
                return;
            root.waiting = false;
            proc.running = true;
            handOver.restart();
        }
        onSaveFailed: {
            root.waiting = false;
            TvState.curtain = false;
        }
    }

    Process {
        id: proc

        stdout: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (m.e === "item" && root.kept(m.id)) {
                    History.played(m.id);
                    Stats.videoPlayed(m.id);
                }
            }
        }
        onExited: {
            handOver.stop();
            root.current = null;
            Quickshell.execDetached(["sh", "-c", `rm -f '${root.runtime}'/playlist-*.json`]);
            TvState.steppedAside = false;
            lift.restart();
        }
    }

    Timer {
        id: handOver

        interval: 2500
        onTriggered: if (proc.running) TvState.steppedAside = true
    }

    Timer {
        id: lift

        interval: 140
        onTriggered: TvState.curtain = false
    }
}
