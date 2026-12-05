pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// Music: your Music folder (songs, albums, artists, covers from the files), played in
// the background by an audio-only mpv (helpers/music_player.py) while you browse. It
// also shows and controls what another player is playing (Namida, Spotify, a browser
// ...) through the system's media controls (MPRIS).
Singleton {
    id: root

    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""
    readonly property string folder: TvConfig.data.musicFolder || root.xdgMusic || (Quickshell.env("HOME") + "/Music")
    property string xdgMusic: ""

    // ------------------------------------------------------------------ library

    property var tracks: []
    property bool scanning: false
    property bool scanned: false

    readonly property var albums: {
        const by = {};
        for (const t of root.tracks) {
            if (!t.album)
                continue;
            const key = (t.albumArtist || t.artist) + "|" + t.album;
            if (!by[key])
                by[key] = { id: "album:" + key, title: t.album, artist: t.albumArtist || t.artist, year: t.year, cover: t.cover, tracks: [] };
            const a = by[key];
            a.tracks.push(t);
            if (!a.cover && t.cover)
                a.cover = t.cover;
            if (!a.year && t.year)
                a.year = t.year;
        }
        const out = Object.values(by);
        for (const a of out)
            a.tracks.sort((x, y) => (x.disc - y.disc) || (x.track - y.track) || x.title.localeCompare(y.title));
        return out.sort((x, y) => x.title.localeCompare(y.title));
    }

    readonly property var artists: {
        const by = {};
        for (const t of root.tracks) {
            // "A, B" / "A x B" / "A feat. B": each artist gets the song.
            const names = (t.artist || qsTr("Unknown artist")).split(/\s*(?:,|&|;|\bx\b|\bfeat\.?|\bft\.?)\s*/i).filter(n => n);
            for (const n of names) {
                const k = n.toLowerCase();
                if (!by[k])
                    by[k] = { id: "artist:" + k, title: n, cover: "", tracks: [] };
                by[k].tracks.push(t);
                if (!by[k].cover && t.cover)
                    by[k].cover = t.cover;
            }
        }
        return Object.values(by).sort((x, y) => x.title.localeCompare(y.title));
    }

    function rescan(): void {
        if (scan.running || !root.pluginDir)
            return;
        root.scanning = true;
        scan.command = ["python3", "-I", root.pluginDir + "/helpers/music.py", "scan", root.folder];
        scan.running = true;
    }

    Process {
        id: scan

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.tracks = JSON.parse(text).tracks ?? [];
                } catch (e) {}
            }
        }
        onExited: {
            root.scanning = false;
            root.scanned = true;
        }
    }

    Process {
        running: true
        command: ["xdg-user-dir", "MUSIC"]
        stdout: StdioCollector {
            onStreamFinished: {
                const d = text.trim();
                if (d && d !== Quickshell.env("HOME"))
                    root.xdgMusic = d;
                Qt.callLater(root.rescan);
            }
        }
        onExited: code => {
            if (code !== 0)
                Qt.callLater(root.rescan);
        }
    }

    onFolderChanged: if (scanned) rescan()

    // New songs in the folder show up on their own (cheap: unchanged files aren't read).
    Timer {
        running: true
        repeat: true
        interval: 2 * 60 * 1000
        onTriggered: root.rescan()
    }

    // ------------------------------------------------------------------ playback

    // Ours: the queue (tracks) and where it is.
    property var queue: []
    property int index: -1
    property bool playing: false
    property real position: 0
    property real duration: 0
    property bool shuffle: false
    property string repeat: "off"
    property bool idle: true
    readonly property var track: index >= 0 ? (queue[index] ?? null) : null
    readonly property bool active: !idle && track !== null

    function play(list: var, start: int): void {
        if (!list || !list.length)
            return;
        root.queue = list;
        root.index = Math.max(0, start ?? 0);
        root.position = 0;
        root.duration = list[root.index]?.duration ?? 0;
        root.idle = false;
        // Something else playing stops for this.
        if (root.other?.isPlaying && root.other.canPause)
            root.other.pause();
        root.send({ cmd: "play", files: list.map(t => t.path), index: root.index });
        root.send({ cmd: "volume", value: TvConfig.data.musicVolume });
    }

    function shuffleAll(list: var): void {
        if (!list?.length)
            return;
        root.send({ cmd: "shuffle", on: true });
        root.shuffle = true;
        root.play(list, Math.floor(Math.random() * list.length));
    }

    function toggle(): void {
        if (root.active)
            root.send({ cmd: "toggle" });
        else if (root.other?.canTogglePlaying)
            root.other.togglePlaying();
    }

    function pause(): void {
        if (root.active && root.playing)
            root.send({ cmd: "pause", on: true });
    }

    function next(): void {
        if (root.active)
            root.send({ cmd: "next" });
        else if (root.other?.canGoNext)
            root.other.next();
    }

    function previous(): void {
        if (root.active)
            root.send({ cmd: "prev" });
        else if (root.other?.canGoPrevious)
            root.other.previous();
    }

    function seek(sec: real): void {
        if (root.active) {
            root.send({ cmd: "seek", sec: sec });
        } else if (root.other?.canSeek) {
            root.other.position = Math.max(0, root.other.position + sec);
        }
    }

    function jump(i: int): void {
        if (root.active)
            root.send({ cmd: "jump", index: i });
    }

    function setShuffle(on: bool): void {
        root.shuffle = on;
        root.send({ cmd: "shuffle", on: on });
    }

    function cycleRepeat(): void {
        const next = root.repeat === "off" ? "all" : root.repeat === "all" ? "one" : "off";
        root.repeat = next;
        root.send({ cmd: "repeat", mode: next });
    }

    function stop(): void {
        root.send({ cmd: "stop" });
        root.queue = [];
        root.index = -1;
        root.idle = true;
        root.playing = false;
    }

    function send(obj: var): void {
        if (!root.pluginDir)
            return;
        if (!player.running) {
            pending.push(obj);
            player.running = true;
            return;
        }
        player.write(JSON.stringify(obj) + "\n");
    }

    property var pending: []

    Process {
        id: player

        command: ["python3", "-I", root.pluginDir + "/helpers/music_player.py"]
        stdinEnabled: true
        environment: Quickshell.env("TV_DRY_RUN") === "1" ? ({ TV_MUSIC_SILENT: "1" }) : ({})
        stdout: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (m.e === "ready") {
                    const p = root.pending;
                    root.pending = [];
                    for (const o of p)
                        player.write(JSON.stringify(o) + "\n");
                } else if (m.e === "state") {
                    root.playing = m.playing;
                    if (m.index >= 0)
                        root.index = m.index;
                    root.position = m.pos;
                    if (m.dur > 0)
                        root.duration = m.dur;
                    root.idle = m.idle && !root.playing;
                    root.shuffle = m.shuffle;
                    root.repeat = m.repeat;
                }
            }
        }
        onExited: {
            root.playing = false;
            root.idle = true;
        }
    }

    // A video or a game takes over: the music pauses.
    Connections {
        target: Player

        function onRunningChanged(): void {
            if (Player.running)
                root.pause();
        }
    }

    Connections {
        target: TvState

        function onSteppedAsideChanged(): void {
            if (TvState.steppedAside)
                root.pause();
        }
    }

    // ------------------------------------------------------------------ other players

    // Another app's player (MPRIS): the one playing, else the last one that was.
    readonly property var others: Mpris.players.values.filter(p => p && p.canControl && !/caelestia|tv-player/i.test(p.identity ?? ""))
    property MprisPlayer lastOther: null
    readonly property MprisPlayer other: others.find(p => p.isPlaying) ?? (root.others.includes(root.lastOther) ? root.lastOther : null)

    onOtherChanged: if (other) lastOther = other

    // MPRIS positions don't tick by themselves.
    Timer {
        running: root.other?.isPlaying ?? false
        repeat: true
        interval: 1000
        onTriggered: root.other?.positionChanged()
    }

    // What the Now playing card and page show: ours first, else the other player.
    readonly property var now: {
        if (root.active)
            return {
                ours: true,
                title: root.track.title,
                artist: root.track.artist,
                album: root.track.album,
                cover: root.track.cover ? "file://" + root.track.cover : "",
                playing: root.playing,
                position: root.position,
                length: root.duration || root.track.duration,
                source: qsTr("Your music"),
                canSeek: true,
                canNext: true,
                canPrev: true
            };
        const o = root.other;
        if (o && (o.trackTitle || o.isPlaying))
            return {
                ours: false,
                title: o.trackTitle || qsTr("Unknown song"),
                artist: o.trackArtist || "",
                album: o.trackAlbum || "",
                cover: o.trackArtUrl || "",
                playing: o.isPlaying,
                position: o.positionSupported ? o.position : 0,
                length: o.lengthSupported ? o.length : 0,
                source: o.identity || qsTr("Another player"),
                canSeek: o.canSeek,
                canNext: o.canGoNext,
                canPrev: o.canGoPrevious
            };
        return null;
    }

    function time(sec: real): string {
        const s = Math.max(0, Math.floor(sec || 0));
        const m = Math.floor(s / 60);
        return m >= 60 ? `${Math.floor(m / 60)}:${String(m % 60).padStart(2, "0")}:${String(s % 60).padStart(2, "0")}` : `${m}:${String(s % 60).padStart(2, "0")}`;
    }
}
