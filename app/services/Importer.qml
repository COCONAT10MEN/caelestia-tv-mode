pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Adding movies and shows (helpers/scan.py). Two ways in:
//  * You pick a folder (Watch → New): it is read, matched with TMDB, and shown to you to
//    check before anything is added (ImportPage).
//  * The default Movies / TV shows folders (Settings): new files there are picked up by
//    themselves. What TMDB is sure about is added straight away, new episodes join their
//    show, and anything less certain waits in Media.review for you to check.
Singleton {
    id: root

    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""
    readonly property string key: TvConfig.data.metadataKey ?? ""

    // ---------------------------------------------------------------- manual import
    // idle | scanning | review | adding
    property string state: "idle"
    property string kind: "show"
    property var candidates: []
    property string progressText: ""
    property int done: 0
    property int total: 0
    property string error: ""
    property string mergeInto: ""
    property bool emptyResult: false

    // ---------------------------------------------------------------- folders
    property bool autoScanning: false
    property string autoText: ""
    property int autoAdded: 0

    readonly property var helper: ["python3", "-I", root.pluginDir + "/helpers/scan.py"]

    function scan(kind: string, paths: var, mergeInto: string): void {
        root.kind = kind;
        root.mergeInto = mergeInto ?? "";
        root.candidates = [];
        root.error = "";
        root.emptyResult = false;
        root.done = 0;
        root.total = 0;
        root.progressText = qsTr("Looking through the folder…");
        root.state = "scanning";
        const req = { kind: kind, paths: paths, key: root.key, known: mergeInto ? [] : [], ignore: [] };
        // Episodes already in the show we are adding to are skipped.
        if (mergeInto) {
            const show = Media.find(mergeInto);
            req.known = show ? Media.episodes(show).map(e => e.path).filter(p => p) : [];
        }
        scanProc.request = req;
        scanProc.go();
    }

    // Opens what the folders found for you to check.
    function openReview(): void {
        root.kind = "auto";
        root.mergeInto = "";
        root.candidates = JSON.parse(JSON.stringify(Media.review));
        root.error = "";
        root.state = "review";
    }

    function cancel(): void {
        root.state = "idle";
        scanProc.running = false;
        finalizeProc.running = false;
        root.candidates = [];
    }

    function setCandidate(i: int, c: var): void {
        const list = root.candidates.slice();
        list[i] = c;
        root.candidates = list;
    }

    function toggle(i: int): void {
        const c = Object.assign({}, root.candidates[i]);
        c.include = !c.include;
        root.setCandidate(i, c);
    }

    // Every poster and backdrop TMDB has for it (Edit -> Cover / Backdrop):
    // done({ posters: [{ url, thumb }], backdrops: [...] }), or done(null) when it can't.
    function art(m: var, done: var): void {
        const s = (m.seasons ?? []).length === 1 ? m.seasons[0] : null;
        const p = oneShot.createObject(root, { command: root.helper.concat(["art"]), request: { kind: m.kind ?? "movie", tmdb: m.tmdb ?? 0, title: m.title ?? "", year: m.year ?? 0, ids: m.ids ?? null, season: m.artSeason || s?.tmdbSeason || 0, key: root.key } });
        p.finished.connect(j => done(j));
        p.running = true;
    }

    // A show combined into another one of the same name on TMDB (Beyblade Burst + Burst
    // Evolution) comes with that show's backdrop, not its own: its season gets one that's
    // really about it, looked for once per match. Yours, once picked, stays.
    property var backdropsTried: []
    Connections {
        target: Media

        function onLibraryChanged(): void {
            backdropSoon.restart();
        }
    }

    Timer {
        id: backdropSoon

        interval: 1200
        onTriggered: root.fillSeasonBackdrop()
    }

    function fillSeasonBackdrop(): void {
        for (const m of Media.library.filter(x => x.parts)) {
            for (const s of m.seasons) {
                const p = Media.find(s.part), raw = Media.rawSeason(m.id, s.number), key = s.part + ":" + s.own + ":" + s.tmdbSeason;
                if (!p?.tmdb || p.tmdb !== m.tmdb || p.id === m.id || !s.tmdbSeason || !raw || raw.backdrop || raw.backdropFor === s.tmdbSeason || Media.isMine(p, "backdrop") || root.backdropsTried.includes(key))
                    continue;
                root.backdropsTried = root.backdropsTried.concat([key]);
                const job = oneShot.createObject(root, { command: root.helper.concat(["backdrop"]), request: { kind: "show", tmdb: p.tmdb, title: p.title, year: p.year ?? 0, season: s.tmdbSeason, key: root.key } });
                job.finished.connect(j => {
                    const now = Media.find(p.id)?.seasons?.find(x => x.number === s.own);
                    // (A source that didn't answer: tried again next time TV mode starts.)
                    if (j && !j.failed?.length && now?.tmdbSeason === s.tmdbSeason && !now.backdropped)
                        Media.update(p.id, { seasons: Media.find(p.id).seasons.map(x => x === now ? Object.assign({}, x, { backdropFor: s.tmdbSeason }, j.path ? { backdrop: j.path, src: Object.assign({}, x.src ?? {}, { backdrop: j.src }) } : {}) : x) });
                    backdropSoon.restart();
                });
                job.running = true;
                return;
            }
        }
    }

    // A picked online picture, saved with the rest of the artwork: done(path, "" if it failed).
    function savePicture(url: string, done: var): void {
        const p = oneShot.createObject(root, { command: root.helper.concat(["save"]), request: { url: url } });
        p.finished.connect(j => done(j?.path ?? ""));
        p.running = true;
    }

    // TMDB search for "Change match": done(results)
    function search(kind: string, query: string, year: int, done: var): void {
        const p = oneShot.createObject(root, { command: root.helper.concat(["search"]), request: { kind: kind, query: query, year: year, key: root.key } });
        p.finished.connect(j => done(j?.results ?? []));
        p.running = true;
    }

    // A TMDB show's seasons: done([{ number, name, year, episodes, poster, overview }])
    function parts(tmdb: int, done: var): void {
        const p = oneShot.createObject(root, { command: root.helper.concat(["parts"]), request: { tmdb: tmdb, key: root.key } });
        p.finished.connect(j => done(j?.parts ?? [], j?.title ?? ""));
        p.running = true;
    }

    // Re-match one candidate with what was picked in "Change match" ({source, id,
    // accuracy} from TMDB, AniList or TVmaze; null: keep it as the files name it).
    // done(candidate)
    function rematch(c: var, pick: var, done: var): void {
        const p = oneShot.createObject(root, { command: root.helper.concat(["match"]), request: { item: c, pick: pick ?? null, key: root.key } });
        p.finished.connect(j => done(j?.item ?? null));
        p.running = true;
    }

    // A library entry matched again (or un-matched: tmdbId 0), rebuilt and put back in
    // place with its history kept. done() when finished.
    function rebuild(entry: var, pick: var, done: var): void {
        const c = {
            kind: entry.kind, title: entry.title, year: entry.year ?? 0,
            guess: { title: entry.title, year: entry.year ?? 0 }, notes: [], include: true,
            path: entry.path ?? "", runtime: entry.runtime ?? 0, root: entry.root ?? "",
            first: entry.kind === "show" ? (Media.episodes(entry)[0]?.path ?? "") : "",
            frame: entry.backdrop ?? "", backdrop: entry.backdrop ?? "", cover: entry.cover ?? "",
            seasons: (entry.seasons ?? []).map(s => ({ number: s.number, episodes: s.episodes.map(e => ({ number: e.number, title: e.title, fileTitle: e.title, path: e.path, subs: e.subs ?? [] })) }))
        };
        root.rematch(c, pick, matched => {
            if (!matched) {
                done?.();
                return;
            }
            const p = oneShot.createObject(root, { command: root.helper.concat(["finalize"]), request: { items: [matched], key: root.key } });
            p.finished.connect(j => {
                const e = j?.entries?.[0];
                if (e) {
                    Media.replace(entry.id, e);
                    Skips.forget(entry.id);
                }
                done?.();
            });
            p.running = true;
        });
    }

    // Adds the checked candidates. From a manual import or the review list.
    function confirm(): void {
        const chosen = root.candidates.filter(c => c.include);
        const fromReview = root.kind === "auto";
        if (fromReview) {
            // Unticked ones won't be offered again; all of them leave the review list.
            const skipped = root.candidates.filter(c => !c.include);
            const paths = [];
            for (const c of skipped) {
                if (c.path)
                    paths.push(c.path);
                for (const s of c.seasons ?? [])
                    for (const e of s.episodes)
                        if (e.path)
                            paths.push(e.path);
            }
            Media.ignore(paths);
            const keys = new Set(root.candidates.map(c => c.key));
            Media.setReview(Media.review.filter(c => !keys.has(c.key)));
        }
        if (!chosen.length) {
            root.state = "idle";
            return;
        }
        root.state = "adding";
        root.done = 0;
        root.total = 0;
        root.progressText = qsTr("Adding to your library…");
        finalizeProc.request = { items: chosen, key: root.key };
        finalizeProc.mergeInto = root.mergeInto;
        finalizeProc.go();
    }

    // ---------------------------------------------------------------- folders

    // Not while a video or a game runs (reading files and making thumbnails could make
    // it stutter): it runs when TV mode is back instead.
    property bool autoPending: false

    function autoScan(): void {
        if (root.autoScanning || !root.pluginDir || !Media.loaded)
            return;
        if (Player.running || TvState.steppedAside) {
            root.autoPending = true;
            return;
        }
        root.autoPending = false;
        const movies = TvConfig.data.moviesFolder ?? "";
        const shows = TvConfig.data.showsFolder ?? "";
        const jobs = [];
        if (shows)
            jobs.push({ kind: "show", paths: [shows], exclude: movies ? [movies] : [] });
        if (movies)
            jobs.push({ kind: "movie", paths: [movies], exclude: shows && shows.startsWith(movies + "/") ? [shows] : [] });
        if (!jobs.length)
            return;
        root.autoScanning = true;
        root.autoText = qsTr("Looking for new videos…");
        autoProc.jobs = jobs;
        autoProc.next();
    }

    // What came back from a folder scan: sure things and new episodes go in, the rest
    // waits for you.
    function takeAuto(items: var): void {
        const sure = [];
        const later = [];
        for (const c of items) {
            const existing = c.kind === "show" ? Media.sameShow({ kind: "show", id: "", tmdb: c.tmdb, title: c.title }) : null;
            if (existing || c.confidence === "sure")
                sure.push(c);
            else
                later.push(c);
        }
        if (later.length) {
            const have = new Set(Media.review.map(c => c.key));
            Media.setReview(Media.review.concat(later.filter(c => !have.has(c.key))));
        }
        if (sure.length) {
            autoFinalize.request = { items: sure, key: root.key };
            autoFinalize.go();
        }
    }

    // ---------------------------------------------------------------- repair

    // Shows added by older versions could end up with every season in one, numbered
    // twice over. Such a show's folder is read again and its episodes put where they
    // belong (ids kept, so where you stopped is kept; ones you moved by hand stay put).
    // Files in it that look like movies are offered under "to check".
    property var repaired: []

    function needsRepair(m: var): bool {
        if (m.kind !== "show" || m.source === "link" || m.source === "plugin")
            return false;
        return (m.seasons ?? []).some(s => {
            const seen = new Set();
            for (const e of s.episodes) {
                if (e.edited || !e.path)
                    continue;
                if (seen.has(e.number))
                    return true;
                seen.add(e.number);
            }
            return false;
        });
    }

    function repairNext(): void {
        if (repairScan.running || repairFinalize.running || root.autoScanning || Player.running || TvState.steppedAside || !Media.loaded)
            return;
        const show = Media.items.find(m => !root.repaired.includes(m.id) && root.needsRepair(m));
        if (!show)
            return;
        root.repaired = root.repaired.concat([show.id]);
        const paths = Media.episodes(show).map(e => e.path).filter(p => p);
        let dir = paths[0].replace(/\/[^/]*$/, "");
        while (dir && !paths.every(p => p.startsWith(dir + "/")))
            dir = dir.replace(/\/[^/]*$/, "");
        if (!dir || dir === Quickshell.env("HOME")) {
            Qt.callLater(root.repairNext);
            return;
        }
        repairScan.showId = show.id;
        repairScan.paths = paths;
        repairScan.request = { kind: "show", paths: [dir], key: root.key, known: [], ignore: [] };
        repairScan.go();
    }

    component Helper: Process {
        id: proc

        property var request
        signal line(var j)

        function go(): void {
            proc.stdinEnabled = true;
            proc.running = true;
        }

        stdinEnabled: true
        onStarted: {
            write(JSON.stringify(proc.request) + "\n");
            stdinEnabled = false;
        }
        stdout: SplitParser {
            onRead: data => {
                let j;
                try {
                    j = JSON.parse(data);
                } catch (e) {
                    return;
                }
                proc.line(j);
            }
        }
    }

    Helper {
        id: scanProc

        command: root.helper.concat(["scan"])
        onLine: j => {
            if (j.e === "progress") {
                root.progressText = j.text;
                root.done = j.done ?? 0;
                root.total = j.total ?? 0;
            } else if (j.e === "result") {
                root.candidates = j.items ?? [];
                root.emptyResult = (j.items ?? []).length === 0;
                root.state = "review";
            }
        }
        onExited: (code, status) => {
            if (root.state === "scanning") {
                root.error = qsTr("Couldn't read that folder.");
                root.state = "review";
            }
        }
    }

    Helper {
        id: finalizeProc

        property string mergeInto

        command: root.helper.concat(["finalize"])
        onLine: j => {
            if (j.e === "progress") {
                root.progressText = j.text;
                root.done = j.done ?? 0;
                root.total = j.total ?? 0;
            } else if (j.e === "done") {
                for (const entry of j.entries ?? []) {
                    if (finalizeProc.mergeInto)
                        Media.merge(finalizeProc.mergeInto, entry);
                    else
                        Media.addEntry(entry);
                }
                root.candidates = [];
                root.state = "idle";
            }
        }
        onExited: if (root.state === "adding") root.state = "idle"
    }

    Helper {
        id: autoProc

        property var jobs: []
        property var found: []

        function next(): void {
            if (!autoProc.jobs.length) {
                root.autoScanning = false;
                root.autoText = "";
                root.takeAuto(autoProc.found);
                autoProc.found = [];
                Qt.callLater(root.repairNext);
                return;
            }
            const job = autoProc.jobs[0];
            autoProc.jobs = autoProc.jobs.slice(1);
            // Already in the library or waiting to be checked: not looked at again. Files
            // changed in the last two minutes may still be copying; the next look gets them.
            const waiting = [];
            for (const c of Media.review) {
                if (c.path)
                    waiting.push(c.path);
                for (const s of c.seasons ?? [])
                    for (const e of s.episodes)
                        if (e.path)
                            waiting.push(e.path);
            }
            autoProc.request = Object.assign({ key: root.key, known: Media.knownPaths().concat(waiting), ignore: Media.ignored, settle: 120 }, job);
            autoProc.go();
        }

        command: root.helper.concat(["scan"])
        onLine: j => {
            if (j.e === "progress" && j.total)
                root.autoText = j.text;
            else if (j.e === "moved")
                Media.relocate(j.moves);
            else if (j.e === "result")
                autoProc.found = autoProc.found.concat(j.items ?? []);
        }
        onExited: Qt.callLater(autoProc.next)
    }

    Helper {
        id: repairScan

        property string showId
        property var paths: []

        command: root.helper.concat(["scan"])
        onLine: j => {
            if (j.e !== "result")
                return;
            const mine = new Set(repairScan.paths);
            const overlap = c => (c.seasons ?? []).reduce((n, s) => n + s.episodes.filter(e => mine.has(e.path)).length, 0);
            const shows = (j.items ?? []).filter(c => c.kind === "show").sort((a, b) => overlap(b) - overlap(a));
            if (shows.length && overlap(shows[0]) >= mine.size / 2) {
                repairFinalize.showId = repairScan.showId;
                repairFinalize.request = { items: [shows[0]], key: root.key };
                repairFinalize.go();
            }
            const movies = (j.items ?? []).filter(c => c.kind === "movie" && mine.has(c.path));
            if (movies.length) {
                const have = new Set(Media.review.map(c => c.path).filter(p => p));
                Media.setReview(Media.review.concat(movies.filter(c => !have.has(c.path))));
            }
        }
        onExited: if (!repairFinalize.running) Qt.callLater(root.repairNext)
    }

    Helper {
        id: repairFinalize

        property string showId

        command: root.helper.concat(["finalize"])
        onLine: j => {
            if (j.e === "done")
                for (const entry of j.entries ?? [])
                    Media.merge(repairFinalize.showId, entry);
        }
        onExited: Qt.callLater(root.repairNext)
    }

    Helper {
        id: autoFinalize

        command: root.helper.concat(["finalize"])
        onLine: j => {
            if (j.e === "done") {
                for (const entry of j.entries ?? [])
                    Media.addEntry(entry);
                root.autoAdded += (j.entries ?? []).length;
            }
        }
    }

    Component {
        id: oneShot

        Process {
            id: p

            property var request
            property var result: null
            signal finished(var j)

            stdinEnabled: true
            onStarted: {
                write(JSON.stringify(p.request) + "\n");
                stdinEnabled = false;
            }
            stdout: StdioCollector {
                onStreamFinished: {
                    let j = null;
                    try {
                        j = JSON.parse(text.trim().split("\n").pop());
                    } catch (e) {}
                    p.finished(j);
                    p.destroy();
                }
            }
        }
    }

    // On start, when the folders change, and every 15 minutes.
    Connections {
        target: Media

        function onLoadedChanged(): void {
            if (Media.loaded)
                startDelay.restart();
        }
    }

    Connections {
        target: TvConfig.data

        function onMoviesFolderChanged(): void {
            startDelay.restart();
        }

        function onShowsFolderChanged(): void {
            startDelay.restart();
        }
    }

    Connections {
        target: TvState

        function onSteppedAsideChanged(): void {
            if (!TvState.steppedAside && !Player.running && (root.autoPending || Media.items.some(m => !root.repaired.includes(m.id) && root.needsRepair(m))))
                startDelay.restart();
        }
    }

    Timer {
        id: startDelay

        interval: 2500
        onTriggered: {
            root.autoScan();
            root.repairNext();
            root.fillSeasonArt();
        }
    }

    // Catching up shows already in the library, once each (seasonArt marks it done):
    // season names and posters, missing episode names and descriptions, real pictures
    // for episodes that only have a frame from the video, and for a show TMDB never
    // matched its cover, backdrop and description. TMDB first, then AniList, MyAnimeList
    // and TVmaze; what they give is only used when the show clearly matches. Where each
    // piece came from is kept ("src"), and your own edits stay.
    property bool seasonArtBusy: false

    function isFrame(path: string): bool {
        return !path || path.indexOf("/caelestia-tv-mode/media/thumbs/") >= 0;
    }

    function fillSeasonArt(): void {
        if (root.seasonArtBusy || !root.pluginDir)
            return;
        const shows = Media.items.filter(m => m.kind === "show" && m.source !== "link" && (m.seasonArt ?? 0) < 3).slice(0, 8).map(m => {
            const have = {}, frames = {};
            for (const s of m.seasons ?? []) {
                have[s.number] = (s.episodes ?? []).map(e => e.number);
                frames[s.number] = (s.episodes ?? []).filter(e => !e.edited && root.isFrame(e.thumb ?? "")).map(e => e.number);
            }
            return {
                id: m.id,
                tmdb: m.tmdb ?? null,
                ids: m.ids ?? null,
                title: m.title,
                year: m.year ?? 0,
                have: have,
                frames: frames,
                placed: (m.seasons ?? []).filter(s => s.tmdbSeason).map(s => String(s.number)),
                needShow: !m.tmdb && (!m.cover || root.isFrame(m.cover) || !m.description)
            };
        });
        if (shows.length === 0)
            return;
        root.seasonArtBusy = true;
        const p = oneShot.createObject(root, { command: root.helper.concat(["seasons"]), request: { shows: shows, key: root.key } });
        p.finished.connect(j => {
            root.seasonArtBusy = false;
            if (!j?.shows)
                return;
            for (const id in j.shows) {
                const m = Media.find(id);
                if (!m)
                    continue;
                const found = j.shows[id].seasons ?? {};
                const seasons = (m.seasons ?? []).map(s => {
                    const f = found[String(s.number)] ?? {};
                    const fs = f.src ?? {};
                    const t = Object.assign({}, s);
                    const tsrc = Object.assign({}, s.src ?? {});
                    if (f.name && !t.name) {
                        t.name = f.name;
                        tsrc.name = fs.name;
                    }
                    if (f.poster && !t.poster) {
                        t.poster = f.poster;
                        tsrc.poster = fs.poster;
                    }
                    t.src = tsrc;
                    t.episodes = (s.episodes ?? []).map(e => {
                        if (e.edited)
                            return e;
                        const k = String(e.number);
                        const title = f.titles?.[k];
                        const desc = f.descs?.[k];
                        const pic = f.thumbs?.[k];
                        const generic = !e.title || /^(Episode|Ep\.?)\s*\d+$/i.test(e.title);
                        const n = Object.assign({}, e, { src: Object.assign({}, e.src ?? {}) });
                        if (title && generic) {
                            n.title = title;
                            n.src.title = fs.titles?.[k];
                        }
                        if (desc && !e.description) {
                            n.description = desc;
                            n.src.description = fs.descs?.[k];
                        }
                        if (pic && root.isFrame(e.thumb ?? "")) {
                            n.thumb = pic;
                            n.src.thumb = fs.thumbs?.[k];
                        }
                        return n;
                    });
                    return t;
                });
                const fields = { seasons: seasons, seasonArt: 3 };
                const info = j.shows[id].show ?? {};
                const src = Object.assign({}, m.src ?? {});
                if (info.cover && (!m.cover || root.isFrame(m.cover))) {
                    fields.cover = info.cover;
                    src.cover = info.src;
                }
                if (info.backdrop && root.isFrame(m.backdrop ?? "")) {
                    fields.backdrop = info.backdrop;
                    src.backdrop = info.src;
                }
                if (info.description && !m.description) {
                    fields.description = info.description;
                    src.details = info.src;
                }
                if (info.genres?.length && !(m.genres ?? []).length)
                    fields.genres = info.genres;
                fields.src = src;
                Media.refresh(id, fields);
            }
            // The next few, if there are more.
            Qt.callLater(root.fillSeasonArt);
        });
        p.running = true;
    }

    // (Paused while a game has the screen: no folder scans under it.)
    Timer {
        running: TvState.onScreen
        repeat: true
        interval: 15 * 60 * 1000
        onTriggered: root.autoScan()
    }
}
