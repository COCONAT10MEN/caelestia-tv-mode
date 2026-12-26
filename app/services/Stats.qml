pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// What you watched, listened to and played, kept on this computer only, per profile:
// ~/.local/share/caelestia-tv-mode/stats.json (yours) or stats-<profile>.json
//   { v, recapSeen, years: { "2026": { tv, watch: {id: {t, k, s, p, f}}, songs: {path: {t, a, s, p}},
//     artists: {name: s}, games: {id: {t, src, s, p}}, days: {"2026-12-06": s} } } }
//   t title, k kind, s seconds, p plays/launches, f finished, a artist
//
// Nothing here polls: it rides on reports that happen anyway (the player's position
// every few seconds, the music helper's state, a game taking the screen and giving it
// back). Counts are added to the data in place, with no bindings watching it, so
// nothing on screen redraws for them. The file is written at most every 30 s.
Singleton {
    id: root

    readonly property string path: Profiles.dir + (Profiles.active.id === "me" ? "/stats.json" : "/stats-" + Profiles.active.id + ".json")
    property var data: ({ v: 1, years: {} })
    // Bumped when the numbers are read again (the stats page asks for it).
    property int revision: 0

    readonly property int thisYear: new Date().getFullYear()

    // What phones counted for this profile (Home Link keeps it, each phone's whole totals
    // in a file of its own): added when the numbers are read, never written into ours.
    // Not from before these were started over here (clear()).
    property var phoneBooks: ({})
    readonly property var phones: Object.values(root.phoneBooks).filter(b => b?.years && (b.cleared ?? 0) >= (root.data.cleared ?? 0)).map(b => b.years)

    function year(y: var): var {
        const k = String(y ?? new Date().getFullYear());
        let o = root.data.years[k];
        if (!o) {
            o = { tv: 0, watch: {}, songs: {}, artists: {}, games: {}, days: {} };
            root.data.years[k] = o;
        }
        return o;
    }

    function addDay(y: var, secs: real): void {
        const k = Qt.formatDate(new Date(), "yyyy-MM-dd");
        y.days[k] = (y.days[k] ?? 0) + secs;
    }

    function dirty(): void {
        if (!saveTimer.running)
            saveTimer.start();
    }

    // ------------------------------------------------------------- videos

    // What the player was handed: which show or movie the episodes belong to.
    property var video: null
    property string lastId: ""
    property real lastT: -1

    function videoStart(playlist: var): void {
        const first = playlist?.items?.[0];
        if (!first)
            return;
        root.video = {
            id: playlist.showId ?? first.id,
            title: first.show || first.title || "",
            kind: first.show ? "show" : "movie"
        };
        root.lastId = "";
    }

    function videoEntry(): var {
        const v = root.video;
        if (!v)
            return null;
        const y = root.year();
        let e = y.watch[v.id];
        if (!e) {
            e = { t: v.title, k: v.kind, s: 0, p: 0, f: 0 };
            y.watch[v.id] = e;
        }
        return e;
    }

    function videoPlayed(id: string): void {
        const e = root.videoEntry();
        if (!e)
            return;
        e.p++;
        root.dirty();
    }

    // Time counts by how far the video moved between two reports (so pauses, seeking
    // and skipping ahead aren't counted as watching).
    function videoAt(id: string, t: real): void {
        const dt = t - root.lastT;
        if (id === root.lastId && dt > 0 && dt <= 15) {
            const e = root.videoEntry();
            if (e) {
                e.s += dt;
                const y = root.year();
                y.tv += dt;
                root.addDay(y, dt);
                root.dirty();
            }
        }
        root.lastId = id;
        root.lastT = t;
    }

    function videoFinished(id: string): void {
        const e = root.videoEntry();
        if (!e)
            return;
        e.f++;
        root.dirty();
    }

    // ------------------------------------------------------------- music

    property string songKey: ""
    property real songMs: 0
    property real songHeard: 0

    // The music helper's state (twice a second while it plays).
    function musicState(track: var, playing: bool): void {
        const now = Date.now();
        const key = track?.path ?? "";
        if (key !== root.songKey) {
            root.songKey = key;
            root.songHeard = 0;
            root.songMs = now;
            return;
        }
        const dt = (now - root.songMs) / 1000;
        root.songMs = now;
        if (!playing || !key || dt <= 0 || dt > 5)
            return;
        const y = root.year();
        let e = y.songs[key];
        if (!e) {
            e = { t: track.title ?? "", a: track.artist ?? "", s: 0, p: 0 };
            y.songs[key] = e;
        }
        // A play counts once you've heard 30 s of it.
        if (root.songHeard < 30 && root.songHeard + dt >= 30)
            e.p++;
        root.songHeard += dt;
        e.s += dt;
        if (e.a)
            y.artists[e.a] = (y.artists[e.a] ?? 0) + dt;
        y.tv += dt;
        root.addDay(y, dt);
        root.dirty();
    }

    // ------------------------------------------------------------- games and apps

    property var game: null
    property real gameSince: 0

    function launched(item: var): void {
        if (!item?.id)
            return;
        const y = root.year();
        let e = y.games[item.id];
        if (!e) {
            e = { t: item.title ?? "", src: item.source ?? "", s: 0, p: 0 };
            y.games[item.id] = e;
        }
        e.p++;
        root.dirty();
    }

    function gameStopped(): void {
        if (!root.game || !root.gameSince)
            return;
        // (A computer that slept with a game open doesn't count the night.)
        const secs = Math.min((Date.now() - root.gameSince) / 1000, 12 * 3600);
        const y = root.year();
        let e = y.games[root.game.id];
        if (!e) {
            e = { t: root.game.title ?? "", src: root.game.source ?? "", s: 0, p: 1 };
            y.games[root.game.id] = e;
        }
        e.s += secs;
        root.addDay(y, secs);
        root.game = null;
        root.gameSince = 0;
        saveTimer.stop();
        root.write();
    }

    Connections {
        target: TvState

        function onSteppedAsideChanged(): void {
            if (TvState.steppedAside && Launcher.current) {
                root.game = Launcher.current.source === "system" ? null : { id: Launcher.current.id, title: Launcher.current.title, source: Launcher.current.source };
                root.gameSince = Date.now();
            } else if (!TvState.steppedAside) {
                root.gameStopped();
            }
        }

        // Time in TV mode itself (written when you leave it for a while).
        function onOnScreenChanged(): void {
            if (TvState.onScreen) {
                root.shownSince = Date.now();
            } else {
                root.countShown();
                root.write();
            }
        }
    }

    property real shownSince: Date.now()

    function countShown(): void {
        if (!root.shownSince)
            return;
        const secs = Math.min((Date.now() - root.shownSince) / 1000, 24 * 3600);
        const y = root.year();
        y.open = (y.open ?? 0) + secs;
        root.shownSince = TvState.onScreen ? Date.now() : 0;
    }

    // ------------------------------------------------------------- reading it back

    // Everything for one year ("" = all years together), sorted for the stats page.
    function summary(which: string): var {
        const _ = root.revision;
        const pick = years => which ? [years[which]].filter(y => y) : Object.values(years);
        const ys = pick(root.data.years);
        const watch = {}, songs = {}, artists = {}, games = {}, days = {};
        let open = 0;
        const add = (into, k, e) => {
            const o = into[k] ?? (into[k] = Object.assign({}, e, { s: 0, p: 0, f: 0 }));
            o.s += e.s ?? 0;
            o.p += e.p ?? 0;
            o.f += e.f ?? 0;
        };
        for (const y of ys) {
            for (const k in y.watch) {
                // A combined show counts as one, whichever of its parts was playing.
                const v = y.watch[k].k === "show" ? Media.view(k) : null;
                add(watch, v?.id ?? k, v ? Object.assign({}, y.watch[k], { t: v.title }) : y.watch[k]);
            }
            for (const k in y.songs)
                add(songs, k, y.songs[k]);
            for (const k in y.games)
                add(games, k, y.games[k]);
            for (const k in y.artists)
                artists[k] = (artists[k] ?? 0) + y.artists[k];
            for (const k in y.days)
                days[k] = (days[k] ?? 0) + y.days[k];
            open += y.open ?? 0;
        }
        // A phone knows a title by its name only: it goes with the same one here, else with the library's.
        const same = (a, b) => (a ?? "").toLowerCase() === (b ?? "").toLowerCase();
        for (const y of [].concat(...root.phones.map(pick))) {
            for (const k in y.watch) {
                const e = y.watch[k];
                const id = Object.keys(watch).find(i => watch[i].k === e.k && same(watch[i].t, e.t)) ?? Media.items.find(m => (m.kind === "show") === (e.k === "show") && same(m.title, e.t))?.id;
                const v = id && e.k === "show" ? Media.view(id) : null;
                add(watch, v?.id ?? id ?? k, v ? Object.assign({}, e, { t: v.title }) : e);
            }
            for (const k in y.songs) {
                const e = y.songs[k];
                add(songs, Object.keys(songs).find(i => same(songs[i].t, e.t) && same(songs[i].a, e.a)) ?? Music.tracks.find(t => same(t.title, e.t) && same(t.artist, e.a))?.path ?? k, e);
            }
            for (const k in y.artists)
                artists[k] = (artists[k] ?? 0) + y.artists[k];
            for (const k in y.days)
                days[k] = (days[k] ?? 0) + y.days[k];
        }
        const list = (o, by) => Object.keys(o).map(k => Object.assign({ id: k }, o[k])).sort((a, b) => b[by] - a[by] || b.s - a.s);
        const w = list(watch, "s");
        const shows = w.filter(e => e.k === "show");
        const movies = w.filter(e => e.k === "movie").sort((a, b) => b.f - a.f || b.p - a.p || b.s - a.s);
        const sl = list(songs, "p");
        const gl = list(games, "s");
        const dl = Object.keys(days).map(k => ({ day: k, s: days[k] })).sort((a, b) => b.s - a.s);
        const sum = (l) => l.reduce((n, e) => n + e.s, 0);
        return {
            watchSecs: sum(w),
            showSecs: sum(shows),
            movieSecs: sum(movies),
            musicSecs: sum(sl),
            gameSecs: sum(gl),
            openSecs: open,
            episodes: shows.reduce((n, e) => n + e.p, 0),
            moviesSeen: movies.reduce((n, e) => n + e.f, 0),
            songPlays: sl.reduce((n, e) => n + e.p, 0),
            launches: gl.reduce((n, e) => n + e.p, 0),
            activeDays: dl.length,
            busiest: dl[0] ?? null,
            shows: shows,
            movies: movies,
            songs: sl,
            artists: Object.keys(artists).map(k => ({ id: k, t: k, s: artists[k] })).sort((a, b) => b.s - a.s),
            games: gl,
            empty: w.length + sl.length + gl.length === 0
        };
    }

    readonly property var years: {
        const _ = root.revision;
        return [...new Set([].concat(...[root.data.years, ...root.phones].map(y => Object.keys(y))))].sort().reverse();
    }

    function refresh(): void {
        root.countShown();
        phoneFile.reload();
        root.revision++;
    }

    // "3 h 20 min", "45 min", "2 days 4 h".
    function duration(secs: real): string {
        const m = Math.round(secs / 60);
        if (m < 1)
            return secs > 0 ? qsTr("under a minute") : qsTr("0 min");
        if (m < 60)
            return qsTr("%1 min").arg(m);
        const h = Math.floor(m / 60);
        if (h < 48)
            return m % 60 && h < 10 ? qsTr("%1 h %2 min").arg(h).arg(m % 60) : qsTr("%1 h").arg(h);
        return qsTr("%1 days %2 h").arg(Math.floor(h / 24)).arg(h % 24);
    }

    // The recap: in December, this year's is ready (once you've done enough for one).
    readonly property bool recapSeason: new Date().getMonth() === 11
    function recapReady(): bool {
        let secs = 0;
        for (const y of [root.data.years, ...root.phones].map(ys => ys[String(root.thisYear)]).filter(y => y))
            for (const part of [y.watch, y.songs, y.games])
                for (const k in part ?? {})
                    secs += part[k].s;
        return secs >= 1800;
    }

    // Settings: start this profile's numbers over.
    function clear(): void {
        // (When: the phones start theirs over too, the next time they're here.)
        root.data = { v: 1, cleared: Date.now(), years: {} };
        root.video = null;
        root.game = null;
        root.revision++;
        root.write();
    }

    function markRecapSeen(): void {
        root.data.recapSeen = root.thisYear;
        root.write();
    }

    // ------------------------------------------------------------- the file

    function write(): void {
        Quickshell.execDetached(["mkdir", "-p", Profiles.dir]);
        file.setText(JSON.stringify(root.data));
    }

    // Before switching profiles: this profile's numbers go to its own file.
    function flush(): void {
        root.gameStopped();
        root.countShown();
        saveTimer.stop();
        flushFile.path = file.path;
        flushFile.setText(JSON.stringify(root.data));
    }

    Timer {
        id: saveTimer

        interval: 30000
        onTriggered: root.write()
    }

    FileView {
        id: flushFile

        printErrors: false
        // (Also used on quit: done before TV mode closes.)
        blockWrites: true
    }

    FileView {
        id: phoneFile

        path: Profiles.dir + "/link/stats-" + Profiles.active.id + ".json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onPathChanged: root.phoneBooks = {}
        onLoaded: {
            try {
                root.phoneBooks = JSON.parse(text()).books ?? {};
            } catch (e) {}
        }
    }

    FileView {
        id: file

        path: root.path
        printErrors: false
        onPathChanged: {
            root.data = { v: 1, years: {} };
            root.video = null;
            root.revision++;
        }
        onLoaded: {
            try {
                const j = JSON.parse(text());
                if (j && typeof j === "object" && j.years)
                    root.data = j;
            } catch (e) {}
            root.revision++;
        }
    }
}
