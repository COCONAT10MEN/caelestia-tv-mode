pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Home Link (the official plugin "home-link", docs/home-link.md): phones, browsers and
// other PCs at home. Its own service does the work; this talks to it through
// `link.py tv`, JSON lines both ways: what's on screen goes out, and what a phone asks for
// comes in and is done with TV mode's own functions. Without the plugin nothing here runs.
Singleton {
    id: root

    readonly property var plugin: SourcePlugins.addons.find(p => p.id === "home-link") ?? null
    readonly property bool on: root.plugin !== null && !root.removing
    property bool removing: false

    // { engine: { state, progress, message }, wake: { supported, enabled }, convert, start: { enabled, message }, message, name, firewall, port }
    property var status: null
    // [{ id, name, kind: web|android|pc, home, shares, seen }]
    property var devices: []
    // Who is watching something now, on any device: [{ profile, device ("pc": here), name, kind }]
    property var watching: []
    // The code on screen while a phone is being connected: { code, urls, until }, and the
    // one that just connected.
    property var pair: null
    property var paired: null
    // The code was typed wrong too often: it takes a new one, asked for here.
    signal pairDead

    // A note in the top right (Notice), and a game picked on a phone (TvRoot starts it).
    signal say(string text, string icon)
    signal gameWanted(var game)

    // What opens this PC's firewall for the phones, by the one it has.
    property string firewallCommand: "sudo ufw allow 8722/tcp"

    // What the keys go to (TvRoot), and the keyboard on screen (Keyboard): a phone types
    // into it.
    property Item typer: null
    property Item keyboard: null
    readonly property bool typing: root.typer ? (root.typer.typing ?? false) && !!root.keyboard : false

    // ------------------------------------------------------------------ the bridge

    property int fails: 0

    onOnChanged: {
        if (root.on) {
            bridge.running = true;
            return;
        }
        restart.stop();
        bridge.running = false;
        root.status = null;
        root.devices = [];
        root.watching = [];
        root.sharedText = "[]";
    }
    Component.onCompleted: if (root.on) bridge.running = true

    function send(obj: var): void {
        if (bridge.running)
            bridge.write(JSON.stringify(obj) + "\n");
    }

    function set(key: string, value: var): void {
        root.send({ t: "set", key: key, value: value });
    }

    Process {
        id: bridge

        command: ["python3", (root.plugin?.dir ?? "") + "/link.py", "tv"]
        stdinEnabled: true
        onStarted: root.tell()
        stdout: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                root.hear(m);
            }
        }
        onExited: {
            root.status = null;
            root.pair = null;
            root.watching = [];
            if (root.on)
                restart.start();
        }
    }

    Process {
        id: firewall

        command: ["sh", "-c", "command -v ufw"]
        onExited: code => {
            const port = root.status?.port ?? 8722;
            root.firewallCommand = code === 0 ? `sudo ufw allow ${port}/tcp` : `sudo firewall-cmd --permanent --add-port=${port}/tcp && sudo firewall-cmd --reload`;
        }
    }

    // Nothing heard for a while: its service isn't there.
    property bool silent: false

    Timer {
        interval: 15000
        running: root.on && !root.status
        onRunningChanged: root.silent = false
        onTriggered: root.silent = true
    }

    // Again if it ever dies, ever slower while it keeps dying.
    Timer {
        id: restart

        interval: Math.min(60000, 2000 * Math.pow(2, root.fails))
        onTriggered: {
            root.fails++;
            bridge.running = root.on;
        }
    }

    // Its service: "enable" once it's added or updated, "disable" before it goes.
    function service(cmd: string, done: var): void {
        const dir = root.plugin?.dir ?? "";
        if (!dir || Quickshell.env("TV_DRY_RUN") === "1") {
            console.warn("[tv] home link (dry run): " + cmd);
            done?.();
            return;
        }
        runner.createObject(root, { command: ["python3", dir + "/link.py", cmd], done: done });
    }

    function added(): void {
        root.removing = false;
        // (The bridge too: it's the old copy's after an update.)
        root.service("enable", () => {
            root.fails = 0;
            bridge.running = false;
        });
    }

    function remove(done: var): void {
        root.service("disable", () => {
            root.removing = true;
            done();
        });
    }

    Component {
        id: runner

        Process {
            id: run

            property var done

            running: true
            onExited: {
                run.done?.();
                run.destroy();
            }
        }
    }

    function hear(m: var): void {
        root.fails = 0;
        switch (m.t) {
        case "do":
            root.act(m);
            break;
        case "status":
            // Its service (re)started: it knows nothing yet.
            if (!root.status)
                root.tell();
            root.status = m;
            if (m.firewall === "blocked")
                firewall.running = true;
            break;
        case "devices":
            root.devices = (m.items ?? []).filter(d => d?.id && !d.me);
            break;
        case "watching":
            root.watching = m.items ?? [];
            break;
        case "shared":
            root.sharedText = JSON.stringify(m.items ?? []);
            break;
        case "progress":
            if (m.profile === Profiles.active.id)
                root.progressed(m.items ?? {});
            break;
        case "pair":
            root.pair = m;
            break;
        case "pairDead":
            root.pair = null;
            root.pairDead();
            break;
        case "paired":
            root.paired = m.device ?? {};
            root.pair = null;
            break;
        }
    }

    // ------------------------------------------------------------------ what's on screen

    readonly property var page: Player.page && !Player.page.leaving ? Player.page : null

    // Everything but the positions, so it only changes when something really did.
    readonly property string live: {
        if (!root.on)
            return "";
        const p = root.page, it = p?.item, now = Music.now;
        const track = (t, on) => ({ id: String(t.id), label: [p.trackName(t), p.trackDetail(t)].filter(x => x).join(" · "), on: on });
        return JSON.stringify({
            open: !TvState.background && !TvState.leaving,
            half: false,
            page: p ? "player" : TvState.tabs[TvState.tab].key,
            profile: Profiles.active.id,
            volume: Volume.level,
            volumeMax: Volume.max,
            muted: Volume.muted,
            typing: root.typing,
            // (A key or a password never leaves the PC.)
            text: root.typing && !root.keyboard.secret ? root.keyboard.text : "",
            video: !it ? null : {
                id: it.id,
                item: p.showId,
                title: it.title ?? "",
                subtitle: it.subtitle ?? "",
                art: it.art || p.playlist.art || "",
                duration: Math.round(p.duration * 10) / 10,
                paused: p.paused,
                buffering: p.buffering,
                subs: p.subTracks.map(t => track(t, String(t.id) === p.sid)),
                audio: p.audioTracks.map(t => track(t, !!t.selected)),
                speed: p.speed,
                next: p.nextItem !== null,
                prev: p.prevItem !== null,
                skip: p.showSkip ? "intro" : p.showOutro ? "outro" : null
            },
            // (The PC stays awake for them.)
            downloading: Object.values(SourcePlugins.downloads).some(d => !d.error),
            music: !now ? null : { title: now.title, artist: now.artist, cover: now.cover, duration: now.length, playing: now.playing }
        });
    }
    onLiveChanged: if (root.live && !soon.running) soon.start()

    readonly property string games: root.on ? JSON.stringify(Library.games.filter(g => g.installed !== false).map(g => ({ id: g.id, title: g.title, cover: g.cover || "" }))) : ""
    onGamesChanged: root.sendGames()

    function sendGames(): void {
        if (root.games)
            root.send({ t: "games", items: JSON.parse(root.games) });
    }

    function sendState(): void {
        if (!root.live)
            return;
        const s = JSON.parse(root.live);
        if (s.video)
            s.video.position = root.page?.pos ?? 0;
        if (s.music)
            s.music.position = Music.now?.position ?? 0;
        root.sent = { spot: root.spot, at: Date.now() };
        root.send({ t: "state", state: s });
    }

    // Where it is, watched only for a jump (a seek): the phones count on from what was sent.
    property var sent: ({ spot: 0, at: 0 })
    readonly property real spot: !root.on ? 0 : Music.now?.playing ? Music.now.position : root.page?.pos ?? 0
    onSpotChanged: {
        const gone = (Date.now() - root.sent.at) / 1000 * (Music.now?.playing ? 1 : root.page?.speed ?? 1);
        if (Math.abs(root.spot - root.sent.spot - gone) > 2 && !soon.running)
            soon.start();
    }

    function tell(): void {
        root.sendState();
        root.sendGames();
    }

    // (A moment, so a change of several things goes once.)
    Timer {
        id: soon

        interval: 60
        onTriggered: root.sendState()
    }

    Timer {
        interval: 5000
        repeat: true
        running: root.on && (Player.playing || !!Music.now?.playing)
        onTriggered: root.sendState()
    }

    // ------------------------------------------------------------------ the remote

    readonly property var navKeys: ["up", "down", "left", "right", "accept", "back", "options", "details", "x", "prevTab", "nextTab", "homeTap"]
    // When each device (its name) last pressed something, for the note when one picks up
    // the remote.
    property var used: ({})
    property string lastWho: ""

    function greet(from: string): void {
        const now = Date.now();
        if (now - (root.used[from] ?? 0) > 600000)
            root.say(qsTr("%1 is controlling the TV").arg(from || qsTr("A phone")), root.icon(root.known.find(x => x.name === from)?.kind));
        root.used[from] = now;
        root.lastWho = from;
    }

    function act(m: var): void {
        const p = root.page;
        const num = v => typeof v === "number" && isFinite(v);
        root.greet(String(m.from ?? ""));
        Input.lastActive = Date.now();
        switch (m.do) {
        case "nav":
            if (root.navKeys.includes(m.key))
                Input.send(m.key, false);
            break;
        case "open":
            TvState.background = false;
            break;
        case "play":
            root.play(m);
            break;
        case "toggle":
            p?.togglePause();
            break;
        case "pause":
        case "resume":
            if (p && p.paused !== (m.do === "pause"))
                p.togglePause();
            break;
        case "stop":
            if (p?.item)
                root.left = { id: p.item.id, title: p.item.show || p.item.title, at: Date.now() };
            root.next = null;
            Player.send("quit");
            break;
        case "seek":
            if (num(m.to))
                p?.seekAt(m.to);
            break;
        case "skip":
            if (num(m.by))
                p?.seekBy(m.by);
            break;
        case "next":
        case "prev":
            p?.press(m.do);
            break;
        case "skipPart":
            if (p?.showSkip)
                p.press("skip");
            else if (p?.showOutro)
                p.press("outro");
            break;
        case "subs": {
            const id = m.no ? "no" : String(m.id);
            if (id === "no" || p?.subTracks.some(t => String(t.id) === id))
                p?.pickSub(id);
            break;
        }
        case "audio":
            if (p?.audioTracks.some(t => String(t.id) === String(m.id)))
                p.pickAudio(String(m.id));
            break;
        case "speed":
            if (num(m.to))
                p?.mpv?.setProperty("speed", Math.max(0.25, Math.min(4, m.to)));
            break;
        case "volume":
            if (num(m.to))
                Volume.setTo(Math.round(m.to));
            else if (num(m.by))
                Volume.step(m.by > 0 ? 1 : -1);
            break;
        case "mute":
            Volume.toggleMute();
            break;
        case "text":
            if (root.typing && typeof m.text === "string") {
                root.keyboard.text = m.text.slice(0, 500);
                root.keyboard.edited(root.keyboard.text);
            }
            break;
        case "textDone":
            // As Enter on a real keyboard.
            if (root.typing)
                Input.send("options", false);
            break;
        case "game": {
            const g = Library.find(String(m.id));
            if (g && g.installed !== false) {
                Player.send("quit");
                root.gameWanted(g);
            }
            break;
        }
        case "musicPlay": {
            const i = Music.tracks.findIndex(t => t.id === String(m.id).replace(/^music:/, ""));
            if (i < 0)
                break;
            // (The video that's on waits for it.)
            if (p && !p.paused)
                p.togglePause();
            Music.play(Music.tracks, i);
            break;
        }
        case "musicToggle":
            Music.toggle();
            break;
        case "musicNext":
            Music.next();
            break;
        case "musicPrev":
            Music.previous();
            break;
        case "musicSeek":
            if (num(m.to))
                Music.seekTo(m.to);
            break;
        }
    }

    // ------------------------------------------------------------------ playing here

    // A video a phone asked for, until TV mode can start it.
    property var next: null

    function play(m: var): void {
        const p = root.page, at = typeof m.position === "number" && isFinite(m.position) ? Math.max(0, m.position) : -1;
        // It's on already: only its place changes.
        if (p?.loaded && p.item?.id === m.id) {
            if (at >= 0)
                p.seekAt(at);
            if (p.paused)
                p.togglePause();
            return;
        }
        // (Its show first, when the phone said which: the same id could be nowhere else.)
        let e = null;
        const has = x => x.kind === "movie" ? x.id === m.id : !!(e = Media.episodes(x).find(v => v.id === m.id));
        const first = m.item ? Media.view(m.item) : null;
        const entry = first && has(first) ? first : Media.library.find(has);
        if (!entry) {
            root.say(qsTr("That video isn't here any more"), "error");
            return;
        }
        // (Another profile is open than the phone's: it stays, and this counts for it.)
        if (m.profile && m.profile !== Profiles.active.id)
            root.say(qsTr("Playing as %1, whose profile is open here").arg(Profiles.active.name), "account_circle");
        const list = Media.playlistFor(entry, e, false);
        if (at >= 0)
            list.items[list.index].start = at;
        root.next = list;
        root.begin();
    }

    // Now, or as soon as the boot screen, a closing player or plain mpv is out of the way.
    function begin(): void {
        if (!root.next || TvState.leaving)
            return;
        const p = root.page;
        if (TvState.booting || Player.running && !p) {
            if (Player.external)
                Player.send("quit");
            wait.restart();
            return;
        }
        const list = root.next;
        root.next = null;
        TvState.background = false;
        // From under a game (it stays open), or instead of one that's still starting.
        if (Launcher.starting)
            Launcher.cancel();
        else if (TvState.steppedAside || Launcher.playing) {
            TvState.steppedAside = false;
            Launcher.browse();
        }
        if (p)
            p.swap(list);
        else
            Player.play(list);
    }

    Timer {
        id: wait

        interval: 250
        onTriggered: root.begin()
    }

    // ------------------------------------------------------------------ progress

    // What a phone just stopped here: when its progress moves on, it carries on there.
    property var left: null

    function progressed(items: var): void {
        const mine = Object.assign({}, items);
        // What's playing here is newer than anything sent.
        if (root.page?.item)
            delete mine[root.page.item.id];
        const got = History.merge(mine);
        if (root.left && got.includes(root.left.id)) {
            if (Date.now() - root.left.at < 30000 && !Player.running)
                root.say(qsTr("%1 continues on %2").arg(root.left.title).arg(root.lastWho || qsTr("your phone")), "devices");
            root.left = null;
        }
    }

    // ------------------------------------------------------------------ other devices' videos

    function icon(kind: string): string {
        return kind === "web" ? "public" : kind === "pc" ? "computer" : "smartphone";
    }

    // The devices without when they were last seen: only a real change rebuilds the covers.
    readonly property string knownText: JSON.stringify(root.devices.map(d => ({ id: d.id, name: d.name, kind: d.kind, home: !!d.home })))
    readonly property var known: JSON.parse(root.knownText)
    property string sharedText: "[]"

    // Where a video that isn't on this PC is (on: device ids): one that's home first.
    function where(on: var): var {
        const l = (on ?? []).map(id => root.known.find(d => d.id === id)).filter(d => d);
        const d = l.find(x => x.home) ?? l[0];
        return { name: d?.name || qsTr("Another device"), icon: root.icon(d?.kind), away: !d?.home };
    }

    // Why it can't be played now ("" when it can).
    function why(on: var): string {
        const d = on ? root.where(on) : null;
        return d?.away ? qsTr("%1 is away. This plays when it's home again.").arg(d.name) : "";
    }

    // What only they have, as library entries (Media.library adds them).
    readonly property var entries: JSON.parse(root.sharedText).map(it => root.toEntry(it)).filter(e => e)

    // Where a video this PC would otherwise stream plays from: a phone at home that has the file ("" when none does).
    function fromPhone(id: string): string {
        for (const e of root.entries) {
            const v = e.kind === "movie" ? e : e.seasons.reduce((l, s) => l.concat(s.episodes), []).find(x => x.id === id);
            if (v?.id === id && v.url && !root.where(v.on).away)
                return v.url;
        }
        return "";
    }

    function toEntry(it: var): var {
        const all = it.kind === "movie" ? [it.video] : (it.seasons ?? []).reduce((l, s) => l.concat(s.episodes ?? []), []);
        const mine = v => /^http:\/\/127\.0\.0\.1:\d+\//.test(v?.url ?? "");
        const key = /^(http:\/\/127\.0\.0\.1:\d+)\/.*[?&](t=[^&]+)/.exec(all.find(mine)?.url ?? "");
        if (!key)
            return null;
        // Its pictures come from the link, like the video.
        const art = p => (p ?? "").startsWith("/art/") ? key[1] + p + "?" + key[2] : p ?? "";
        const e = { id: it.id, kind: it.kind, title: it.title ?? "", year: it.year ?? 0, description: it.description ?? "", genres: it.genres ?? [], cover: art(it.cover), backdrop: art(it.backdrop), tmdb: it.tmdb ?? 0, added: it.added ?? 0, source: "device", on: it.on ?? [] };
        if (it.kind === "movie")
            return Object.assign(e, { url: it.video.url, runtime: it.video.runtime || it.runtime || 0, on: it.video.on ?? e.on });
        return Object.assign(e, {
            seasons: it.seasons.map(s => ({
                        number: s.number, name: s.name ?? "", poster: art(s.poster),
                        episodes: (s.episodes ?? []).filter(mine).map(v => ({ id: v.id, number: v.number, title: v.title || qsTr("Episode %1").arg(v.number), description: v.description ?? "", thumb: art(v.thumb), runtime: v.runtime ?? 0, source: "device", url: v.url, on: v.on ?? e.on }))
                    })).filter(s => s.episodes.length)
        });
    }
}
