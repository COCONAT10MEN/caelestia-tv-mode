pragma Singleton

import QtQuick
import Quickshell

// Where a show's or movie's details came from, in words: shown where you add, check or
// edit things (never while just browsing). Entries carry "src" codes from
// helpers/scan.py; older entries don't, so for those it's worked out from what's there.
Singleton {
    id: root

    function name(code: string): string {
        switch (code) {
        case "tmdb": return "TMDB";
        case "anilist": return "AniList";
        case "jikan": return "MyAnimeList";
        case "tvmaze": return "TVmaze";
        case "introdb": return "IntroDB";
        case "theintrodb": return "TheIntroDB";
        case "skipdb": return "SkipDB";
        case "aniskip": return "AniSkip";
        case "listen": return qsTr("the sound of two episodes");
        case "chapters": return qsTr("the video's chapters");
        case "learned": return qsTr("the other episodes");
        case "files": return qsTr("the file names");
        case "frame": return qsTr("the video");
        case "you": return qsTr("you");
        default: return code.startsWith("plugin:") ? SourcePlugins.name(code.slice(7)) : "";
        }
    }

    // "TheIntroDB + 2 more" for a list of codes.
    function names(codes: var): string {
        const c = codes ?? [];
        return c.length < 3 ? c.map(x => root.name(x)).join(qsTr(" and ")) : qsTr("%1 + %2 more").arg(root.name(c[0])).arg(c.length - 1);
    }

    function isFrame(path: string): bool {
        return (path ?? "").indexOf("/caelestia-tv-mode/media/thumbs/") >= 0;
    }

    // From a source plugin, with its own details: "plugin:<id>" for what has no code.
    function plugin(m: var): string {
        return m?.source === "plugin" && m.info !== "lookup" ? "plugin:" + m.plugin : "";
    }

    // One field of an entry or candidate: "tmdb", "anilist" ... ("" when it has none).
    function of(m: var, field: string): string {
        const s = m?.src?.[field];
        if (s)
            return s;
        if (root.plugin(m))
            return field === "cover" && !m.cover || field === "backdrop" && !m.backdrop ? "" : root.plugin(m);
        if (field === "details")
            return m?.tmdb ? "tmdb" : "files";
        const pic = field === "cover" ? m?.cover : m?.backdrop;
        if (!pic)
            return "";
        if (root.isFrame(pic))
            return "frame";
        return m?.tmdb ? "tmdb" : "you";
    }

    // "From TMDB" for a field (for a row's label).
    function from(m: var, field: string): string {
        const n = root.name(root.of(m, field));
        return n ? qsTr("from %1").arg(n) : "";
    }

    function generic(t: string): bool {
        return !t || /^(Episode|Ep\.?)\s*\d+$/i.test(t);
    }

    // "TMDB 12 · MyAnimeList 13" for counts {code: n}.
    function counts(c: var): string {
        return Object.keys(c).sort((a, b) => c[b] - c[a]).map(k => root.name(k) + " " + c[k]).join(" · ");
    }

    // The seasons and episodes of a show, line by line: [{label, value}].
    function showLines(m: var): var {
        const posters = {}, names = {}, titles = {}, pics = {}, descs = {};
        const p = root.plugin(m);
        const add = (o, k) => {
            if (k)
                o[k] = (o[k] ?? 0) + 1;
        };
        for (const s of m?.seasons ?? []) {
            if (s.poster || s.posterUrl)
                add(posters, s.src?.poster ?? (p || (m.tmdb ? "tmdb" : "")));
            if (s.name)
                add(names, s.src?.name ?? (p || (m.tmdb ? "tmdb" : "")));
            for (const e of s.episodes ?? []) {
                add(titles, e.edited ? "you" : (e.src?.title ?? (p || (root.generic(e.title) ? "files" : m.tmdb ? "tmdb" : "files"))));
                const thumb = e.thumb ?? "";
                add(pics, e.src?.thumb ?? (p && e.thumbUrl ? p : null) ?? (e.stillPath ? "tmdb" : e.thumbUrl ? "" : thumb && !root.isFrame(thumb) && m.tmdb ? "tmdb" : "frame"));
                if (e.description)
                    add(descs, e.src?.description ?? (p || (m.tmdb ? "tmdb" : "")));
            }
        }
        const out = [];
        if (Object.keys(names).length)
            out.push({ label: qsTr("Season names"), value: root.counts(names) });
        if (Object.keys(posters).length)
            out.push({ label: qsTr("Season posters"), value: root.counts(posters) });
        if (Object.keys(titles).length)
            out.push({ label: qsTr("Episode names"), value: root.counts(titles) });
        if (Object.keys(pics).length)
            out.push({ label: qsTr("Episode pictures"), value: root.counts(pics) });
        if (Object.keys(descs).length)
            out.push({ label: qsTr("Episode descriptions"), value: root.counts(descs) });
        return out;
    }

    // Short form for tight spots, grouped by where it came from:
    // "From TMDB: details, cover, backdrop, episode names · From TVmaze: 3 episode pictures".
    function brief(m: var): string {
        const by = {}, order = [];
        const put = (code, what) => {
            if (!code)
                return;
            if (!by[code]) {
                by[code] = [];
                order.push(code);
            }
            by[code].push(what);
        };
        put(root.of(m, "details"), qsTr("details"));
        put(root.of(m, "cover"), qsTr("cover"));
        put(root.of(m, "backdrop"), qsTr("backdrop"));
        for (const l of root.showLines(m)) {
            const parts = l.value.split(" · ");
            for (const p of parts) {
                const i = p.lastIndexOf(" ");
                const n = p.slice(i + 1), who = p.slice(0, i);
                const code = Object.keys({ tmdb: 1, anilist: 1, jikan: 1, tvmaze: 1, files: 1, frame: 1, you: 1, [root.plugin(m) || "-"]: 1 }).find(k => root.name(k) === who) ?? "";
                put(code, parts.length > 1 ? n + " " + l.label.toLowerCase() : l.label.toLowerCase());
            }
        }
        return order.map(k => qsTr("From %1: %2").arg(root.name(k)).arg(by[k].join(", "))).join("\n");
    }

    // Everything about an entry or candidate, one line: "Details: TMDB · Cover: TMDB ...".
    function summary(m: var): string {
        const bits = [];
        const d = root.name(root.of(m, "details"));
        if (d)
            bits.push(qsTr("Details: %1").arg(d));
        const c = root.name(root.of(m, "cover"));
        if (c)
            bits.push(qsTr("Cover: %1").arg(c));
        const b = root.name(root.of(m, "backdrop"));
        if (b)
            bits.push(qsTr("Backdrop: %1").arg(b));
        return bits.concat(root.showLines(m).map(l => l.label + ": " + l.value)).join("\n");
    }
}
