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
            root.enrich();
        }
    }

    // ------------------------------------------------------------------ online details

    // What the files don't say (cover, album, year, genre), from free services that need
    // no account (Deezer, iTunes). Off in Settings sends nothing anywhere.
    readonly property bool online: TvConfig.data.musicOnline !== false
    property real lastEnrich: 0

    onOnlineChanged: if (online) {
        lastEnrich = 0;
        enrich();
    }

    function enrich(): void {
        if (!root.online || enricher.running || !root.pluginDir || !root.tracks.length)
            return;
        // Every new scan may bring new songs, but no more than every 10 minutes.
        if (Date.now() - root.lastEnrich < 10 * 60 * 1000)
            return;
        root.lastEnrich = Date.now();
        enricher.command = ["python3", "-I", root.pluginDir + "/helpers/music.py", "enrich"];
        enricher.running = true;
    }

    Process {
        id: enricher

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    if ((JSON.parse(text).found ?? 0) > 0)
                        Qt.callLater(root.rescan);
                } catch (e) {}
            }
        }
    }

    // Lyrics of the song playing: { synced: [[sec, line]...] | null, plain, source }.
    // From a .lrc / .txt next to the song, its tags, else LRCLIB.
    property var lyrics: null
    property string lyricsFor: ""
    property bool lyricsLoading: false
    readonly property bool hasLyrics: !!(lyrics?.synced?.length || lyrics?.plain)
    // The line being sung (-1 before the first).
    readonly property int lyricLine: {
        const s = root.lyrics?.synced;
        if (!s?.length)
            return -1;
        const t = root.position + 0.25;
        let lo = 0, hi = s.length - 1, at = -1;
        while (lo <= hi) {
            const mid = (lo + hi) >> 1;
            if (s[mid][0] <= t) {
                at = mid;
                lo = mid + 1;
            } else {
                hi = mid - 1;
            }
        }
        return at;
    }

    onTrackChanged: root.loadLyrics()

    function loadLyrics(): void {
        const t = root.track;
        if (!t || !root.pluginDir) {
            root.lyrics = null;
            root.lyricsFor = "";
            return;
        }
        if (t.id === root.lyricsFor)
            return;
        root.lyricsFor = t.id;
        root.lyrics = null;
        root.lyricsLoading = true;
        lyricsProc.running = false;
        lyricsProc.wanted = t.id;
        lyricsProc.command = ["python3", "-I", root.pluginDir + "/helpers/music.py", "lyrics", t.path, t.artist ?? "", t.title ?? "", t.album ?? "", String(t.duration ?? 0)];
        lyricsProc.running = true;
    }

    Process {
        id: lyricsProc

        property string wanted: ""

        environment: root.online ? ({}) : ({ TV_MUSIC_OFFLINE: "1" })
        stdout: StdioCollector {
            onStreamFinished: {
                if (lyricsProc.wanted !== root.lyricsFor)
                    return;
                try {
                    root.lyrics = JSON.parse(text);
                } catch (e) {
                    root.lyrics = null;
                }
                root.lyricsLoading = false;
            }
        }
        onExited: root.lyricsLoading = false
    }

    // About an artist: { picture, bio, about, fans, source }, looked up once and kept.
    property var artistInfo: ({})
    property var artistQueue: []

    function artist(name: string): var {
        const k = (name ?? "").toLowerCase().trim();
        if (!k)
            return null;
        const got = root.artistInfo[k];
        if (got !== undefined)
            return got;
        // Called from bindings: queue it outside of them.
        Qt.callLater(root.fetchArtist, k);
        return null;
    }

    function fetchArtist(k: string): void {
        if (root.artistInfo[k] !== undefined || root.artistQueue.includes(k) || artistProc.key === k && artistProc.running)
            return;
        root.artistQueue = root.artistQueue.concat([k]);
        root.nextArtist();
    }

    function nextArtist(): void {
        if (artistProc.running || !root.artistQueue.length || !root.pluginDir)
            return;
        const k = root.artistQueue[0];
        root.artistQueue = root.artistQueue.slice(1);
        artistProc.key = k;
        artistProc.command = ["python3", "-I", root.pluginDir + "/helpers/music.py", "artist", k];
        artistProc.running = true;
    }

    Process {
        id: artistProc

        property string key: ""

        environment: root.online ? ({}) : ({ TV_MUSIC_OFFLINE: "1" })
        stdout: StdioCollector {
            onStreamFinished: {
                let j = null;
                try {
                    j = JSON.parse(text);
                } catch (e) {}
                const m = Object.assign({}, root.artistInfo);
                m[artistProc.key] = j ?? {};
                root.artistInfo = m;
            }
        }
        onExited: Qt.callLater(root.nextArtist)
    }

    Process {
        // (Not on Caelestia TV OS: it's ~/Music there.)
        running: !Os.enabled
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

    Component.onCompleted: if (Os.enabled) Qt.callLater(root.rescan)
    onFolderChanged: if (scanned) rescan()

    // New songs in the folder show up on their own (cheap: unchanged files aren't read).
    // (Paused while a game has the screen.)
    Timer {
        running: TvState.onScreen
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

    // The queue's songs (indices into `queue`) in the order they play: shuffle and
    // "Play next" change it.
    property var order: []
    readonly property int orderPos: root.order.indexOf(root.index)
    // What plays after this song, in order.
    readonly property var upNext: root.orderPos < 0 ? [] : root.order.slice(root.orderPos + 1).map(i => ({ index: i, track: root.queue[i] })).filter(x => x.track)

    function play(list: var, start: int): void {
        if (!list || !list.length)
            return;
        root.collection = "";
        root.queue = list;
        root.order = list.map((t, i) => i);
        root.index = Math.max(0, start ?? 0);
        root.position = 0;
        root.duration = list[root.index]?.duration ?? 0;
        root.idle = false;
        // Something else playing stops for this.
        if (root.other?.isPlaying && root.other.canPause)
            root.other.pause();
        root.send({ cmd: "play", files: list.map(t => t.path), index: root.index });
        // The player itself at full: loudness is the one volume (Volume), as everywhere.
        root.send({ cmd: "volume", value: 100 });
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

    function seekTo(sec: real): void {
        if (root.active) {
            root.position = Math.max(0, sec);
            root.send({ cmd: "seekTo", sec: sec });
        } else if (root.other?.canSeek) {
            root.other.position = Math.max(0, sec);
        }
    }

    // Play next / add to the end; starts playing when nothing is.
    function addToQueue(list: var, next: bool): void {
        if (!list?.length)
            return;
        if (!root.active) {
            root.play(list, 0);
            return;
        }
        root.queue = root.queue.concat(list);
        root.send({ cmd: "add", files: list.map(t => t.path), next: next });
    }

    function removeFromQueue(i: int): void {
        if (root.active && i !== root.index)
            root.send({ cmd: "remove", index: i });
    }

    // ------------------------------------------------------------------ volume, sleep

    readonly property int volume: Volume.level

    // A step louder (1) or quieter (-1) of the one volume (the menu's too).
    function stepVolume(d: int): void {
        Volume.step(d);
    }

    // Sleep timer: 0 off, minutes, or -1 "at the end of this song".
    property int sleepMode: 0
    property int sleepLeft: 0
    readonly property var sleepSteps: [0, 15, 30, 45, 60, 90, -1]
    readonly property string sleepLabel: sleepMode === 0 ? qsTr("Off") : sleepMode < 0 ? qsTr("End of song") : qsTr("%1 min").arg(Math.max(1, Math.ceil(sleepLeft / 60)))

    function setSleep(m: int): void {
        root.sleepMode = m;
        root.sleepLeft = m > 0 ? m * 60 : 0;
        root.send({ cmd: "stopAfter", on: m < 0 });
    }

    function cycleSleep(dir: int): void {
        const i = root.sleepSteps.indexOf(root.sleepMode);
        const n = root.sleepSteps.length;
        root.setSleep(root.sleepSteps[((i < 0 ? 0 : i) + (dir ?? 1) + n) % n]);
    }

    Timer {
        running: root.sleepMode > 0 && root.playing
        repeat: true
        interval: 1000
        onTriggered: {
            root.sleepLeft--;
            if (root.sleepLeft <= 0) {
                root.sleepMode = 0;
                root.pause();
            }
        }
    }

    // ------------------------------------------------------------------ liked songs

    // By file path; ~/.local/share/caelestia-tv-mode/music-likes.json
    property var likes: ({})
    readonly property var liked: root.tracks.filter(t => root.likes[t.path])

    function isLiked(t: var): bool {
        return !!(t && root.likes[t.path]);
    }

    function toggleLike(t: var): void {
        if (!t?.path)
            return;
        const l = Object.assign({}, root.likes);
        if (l[t.path])
            delete l[t.path];
        else
            l[t.path] = Date.now();
        root.likes = l;
        likesFile.setText(JSON.stringify(l));
    }

    FileView {
        id: likesFile

        path: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/caelestia-tv-mode/music-likes.json"
        printErrors: false
        atomicWrites: true
        // A phone changes it too (Home Link).
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.likes = JSON.parse(text()) ?? {};
            } catch (e) {}
        }
    }

    // ------------------------------------------------------------------ playlists

    // Your playlists, by file path: ~/.local/share/caelestia-tv-mode/music-playlists.json
    // [{ id, name, paths }]. Liked songs is the built-in favourites list.
    property var playlists: []
    // What the queue was started from: "" (songs, an album ...), "liked" or a playlist id.
    property string collection: ""

    readonly property var playlistCards: root.playlists.map(p => {
        const byPath = root.trackIndex;
        const tracks = p.paths.map(x => byPath[x]).filter(t => t);
        return { id: p.id, kind: "playlist", title: p.name, tracks: tracks, cover: tracks.find(t => t.cover)?.cover ?? "", artist: tracks.length === 1 ? qsTr("1 song") : qsTr("%1 songs").arg(tracks.length) };
    })
    readonly property var trackIndex: {
        const m = {};
        for (const t of root.tracks)
            m[t.path] = t;
        return m;
    }
    readonly property string collectionName: root.collection === "liked" ? qsTr("Liked") : (root.playlists.find(p => p.id === root.collection)?.name ?? qsTr("All songs"))

    function savePlaylists(list: var): void {
        root.playlists = list;
        playlistsFile.setText(JSON.stringify(list));
    }

    function createPlaylist(songs: var): string {
        let n = root.playlists.length + 1;
        while (root.playlists.some(p => p.name === qsTr("Playlist %1").arg(n)))
            n++;
        const id = "pl" + Date.now().toString(36);
        root.savePlaylists(root.playlists.concat([{ id: id, name: qsTr("Playlist %1").arg(n), paths: (songs ?? []).map(t => t.path) }]));
        return id;
    }

    function addToPlaylist(id: string, songs: var): void {
        root.savePlaylists(root.playlists.map(p => p.id !== id ? p : Object.assign({}, p, { paths: p.paths.concat(songs.map(t => t.path).filter(x => !p.paths.includes(x))) })));
    }

    function removeFromPlaylist(id: string, songs: var): void {
        const gone = new Set(songs.map(t => t.path));
        root.savePlaylists(root.playlists.map(p => p.id !== id ? p : Object.assign({}, p, { paths: p.paths.filter(x => !gone.has(x)) })));
    }

    function renamePlaylist(id: string, name: string): void {
        root.savePlaylists(root.playlists.map(p => p.id !== id ? p : Object.assign({}, p, { name: name })));
    }

    function deletePlaylist(id: string): void {
        root.savePlaylists(root.playlists.filter(p => p.id !== id));
        if (root.collection === id)
            root.collection = "";
    }

    // Play everything, your favourites, or a playlist.
    function playCollection(id: string): void {
        const list = id === "liked" ? root.liked : id === "" ? root.tracks : (root.playlistCards.find(p => p.id === id)?.tracks ?? []);
        if (!list.length)
            return;
        root.play(list, 0);
        root.collection = id;
    }

    FileView {
        id: playlistsFile

        path: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/caelestia-tv-mode/music-playlists.json"
        printErrors: false
        atomicWrites: true
        // A phone changes it too (Home Link).
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.playlists = JSON.parse(text()) ?? [];
            } catch (e) {}
        }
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
        root.order = [];
        root.index = -1;
        root.setSleep(0);
        root.idle = true;
        root.playing = false;
    }

    function send(obj: var): void {
        if (!root.pluginDir)
            return;
        if (!player.running) {
            pending.push({ cmd: "device", name: Launcher.sink });
            pending.push(obj);
            player.running = true;
            return;
        }
        player.write(JSON.stringify(obj) + "\n");
    }

    property var pending: []

    Connections {
        target: Launcher

        function onSinkChanged(): void {
            if (player.running)
                root.send({ cmd: "device", name: Launcher.sink });
        }
    }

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
                } else if (m.e === "order") {
                    root.order = m.order ?? [];
                } else if (m.e === "stopped-after") {
                    root.sleepMode = 0;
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
                    Stats.musicState(root.track, root.playing);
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
                year: root.track.year ?? 0,
                genre: root.track.genre ?? "",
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
