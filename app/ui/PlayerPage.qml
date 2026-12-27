pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.services
import qs.components

// The video player, inside TV mode. The picture fills the screen; the controls (title,
// seek bar, previous / next episode, Episodes, Subtitles, Audio, Speed) show on any
// input and fade after a few seconds while playing. Episodes, Subtitles, Audio and Speed
// open a list to pick from; previous / next say which episode they go to.
//   A select (pause with the controls hidden) · ◀ ▶ seek 10 s · LB/RB previous/next
//   episode · LT/RT seek 1 min · X subtitles · Y episodes · B hide controls / back
TvPage {
    id: root

    // { items: [{ id, title, subtitle, badge, season, number, show, source, subs, thumb,
    //   start }], index, art, autoplayNext }
    property var playlist: ({ items: [], index: 0 })
    // TvRoot: no button bar of its own and black all round while this is up.
    readonly property bool bare: true

    readonly property var items: playlist?.items ?? []
    property int index: Math.max(0, Math.min(playlist?.index ?? 0, items.length - 1))
    readonly property var item: items[index] ?? null
    readonly property var nextItem: index + 1 < items.length ? items[index + 1] : null
    readonly property var prevItem: index > 0 ? items[index - 1] : null
    readonly property bool series: items.length > 1

    property real pos: 0
    property real duration: 0
    property bool paused: false
    property bool buffering: true
    property bool loaded: false
    property string error: ""
    // Why, under the error: the source's own words, or a hint for links and files.
    property string errorDetail: ""
    // Subtitles an online source sent with the video (added once it has loaded).
    property var streamSubs: []
    // Resolutions the source offers ([{ label, url }]); "" = its own pick (Auto).
    property var streamQualities: []
    property string streamUrl: ""
    readonly property string resKey: "res:" + (item?.plugin ?? "")
    readonly property string resLabel: streamQualities.some(q => q.label === allPrefs[resKey]) ? allPrefs[resKey] : ""
    property real speed: 1
    property var tracks: []
    property var chapters: []
    property string sid: "no"
    property bool finishedReported: false
    // Languages picked here carry on to the next episode (track numbers may differ).
    property string audioLang: ""
    property string subLang: ""
    property bool subsOff: false

    // Settings kept per show (or movie): intro skip, languages, timing, subtitle size.
    readonly property string showId: playlist?.showId ?? item?.id ?? ""
    readonly property var prefs: {
        const _ = PlayerPrefs.data;
        return PlayerPrefs.show(root.showId);
    }
    readonly property var allPrefs: {
        const _ = PlayerPrefs.data;
        return PlayerPrefs.all();
    }
    readonly property real introSkip: Number(prefs.introSkip ?? 0)
    // Intro skip, per show: "off", "auto" (Skip intro where TV mode found the
    // intro, see Skips) or "custom" (a Skip button for your own length).
    readonly property string introMode: prefs.introMode ?? (introSkip > 0 ? "custom" : "auto")
    // Credits skip, per show, the same way: "off", "auto" (where the closing
    // credits were found) or "custom": your own, as when they start before the end
    // (outroAt seconds before it) and how long they run (outroLen).
    readonly property real outroAt: Number(prefs.outroAt ?? 0)
    readonly property real outroLen: Math.min(Number(prefs.outroLen ?? 0), outroAt)
    readonly property string outroMode: prefs.outroMode ?? (outroAt > 0 ? "custom" : "auto")
    readonly property real subScale: Number(prefs.subScale ?? allPrefs.subScale ?? 1)
    readonly property real subDelay: Number(prefs.subDelay ?? 0)
    readonly property real audioDelay: Number(prefs.audioDelay ?? 0)
    readonly property bool fillScreen: !!prefs.fill
    readonly property bool night: !!allPrefs.night
    // The one volume (the menu's too); mpv itself stays at 100.
    readonly property int volume: Volume.level
    readonly property bool muted: Volume.muted
    // Measuring the intro or the credits (measuring): when it started (-1: not measuring).
    property real measureFrom: -1
    property string measuring: "intro"
    // Sleep timer: minutes left, or -1 "at the end of this episode", 0 off.
    property int sleepMode: 0

    onSubScaleChanged: mpv?.setProperty("sub-scale", subScale)
    onSubDelayChanged: mpv?.setProperty("sub-delay", subDelay)
    onAudioDelayChanged: mpv?.setProperty("audio-delay", audioDelay)
    onFillScreenChanged: mpv?.setProperty("panscan", fillScreen ? 1.0 : 0.0)
    onNightChanged: mpv?.setProperty("af", night ? "lavfi=[dynaudnorm=f=250:g=15:p=0.9]" : "")

    function applySettings(): void {
        const m = root.mpv;
        if (!m)
            return;
        m.setProperty("sub-scale", root.subScale);
        m.setProperty("sub-delay", root.subDelay);
        m.setProperty("audio-delay", root.audioDelay);
        m.setProperty("panscan", root.fillScreen ? 1.0 : 0.0);
        m.setProperty("af", root.night ? "lavfi=[dynaudnorm=f=250:g=15:p=0.9]" : "");
        m.setProperty("volume", 100);
        root.applySink();
    }

    // Straight to the TV's output (see Launcher.sink), not via the PC's default.
    function applySink(): void {
        if (root.mpv && !Quickshell.env("TV_PLAYER_AO"))
            root.mpv.setProperty("audio-device", Launcher.sink ? "pulse/" + Launcher.sink : "auto");
    }

    Connections {
        target: Launcher

        function onSinkChanged(): void {
            root.applySink();
        }
    }

    // A short note over the picture ("Volume 80%", "Subtitles +0.3 s").
    property string osdText: ""

    function osd(t: string): void {
        root.osdText = t;
        osdTimer.restart();
    }

    Timer {
        id: osdTimer

        interval: 1400
        onTriggered: root.osdText = ""
    }

    function fmtDur(sec: real): string {
        sec = Math.round(sec);
        const m = Math.floor(sec / 60), x = sec % 60;
        return m > 0 ? (x ? qsTr("%1 min %2 s").arg(m).arg(x) : qsTr("%1 min").arg(m)) : qsTr("%1 s").arg(x);
    }

    function signedSec(v: real): string {
        const r = Math.round(v * 100) / 100;
        return r === 0 ? qsTr("In sync") : (r > 0 ? "+" : "−") + Math.abs(r).toFixed(r % 1 === 0 ? 0 : (Math.abs(r * 10) % 1 === 0 ? 1 : 2)) + " s";
    }

    // Over the picture the text is always light, whatever the theme.
    readonly property color fg: "#eef0f8"

    backdrop: item?.art || (playlist?.art ?? "")
    scrim: "none"
    backLabel: ""
    hints: []

    readonly property var mpv: video.item

    // ------------------------------------------------------------------ playback

    // From the playlist's own start (Resume / Play from start) for the first episode;
    // later ones carry on where you left them, or from the top once watched.
    function load(i: int, useItemStart: bool): void {
        if (!root.mpv || i < 0 || i >= root.items.length)
            return;
        root.report();
        root.index = i;
        root.loaded = false;
        root.buffering = true;
        root.error = "";
        root.pos = 0;
        root.duration = 0;
        root.finishedReported = false;
        let start = 0;
        if (useItemStart) {
            start = Number(root.item.start ?? 0);
        } else {
            const h = History.get(root.item.id);
            start = h && !h.watched ? Number(h.position ?? 0) : 0;
        }
        root.mpv.setProperty("start", start > 5 ? String(start) : "none");
        root.measureFrom = -1;
        if (root.audioLang) {
            root.mpv.setProperty("alang", root.audioLang);
            root.mpv.setProperty("aid", "auto");
        }
        if (root.subsOff) {
            root.mpv.setProperty("sid", "no");
        } else if (root.subLang) {
            root.mpv.setProperty("slang", root.subLang);
            root.mpv.setProperty("sid", "auto");
        }
        root.mpv.setProperty("pause", false);
        root.errorDetail = "";
        root.streamSubs = [];
        root.streamQualities = [];
        // (Lists go through commands: a JS array handed to setProperty crashes libmpv's thread.)
        root.mpv.command(["change-list", "http-header-fields", "clr", ""]);
        root.phoneTried = "";
        if (!root.item.source && root.item.plugin) {
            root.streamOrPhone(root.item, root.item.plugin);
        } else {
            root.mpv.command(["loadfile", String(root.item.source)]);
        }
        Player.started(root.item.id);
        root.poke();
    }

    // Another video in this same player (Link: a phone picked one while this was on).
    function swap(list: var): void {
        root.report();
        // (Reported: what loads next is another video.)
        root.loaded = false;
        root.menu = "";
        list.autoplayNext = TvConfig.data.autoplayNext;
        root.playlist = list;
        root.index = Math.max(0, Math.min(list.index ?? 0, list.items.length - 1));
        Player.current = root.item;
        Stats.videoStart(list);
        if (!root.mpv)
            return;
        root.useLanguages();
        root.applySettings();
        root.load(root.index, true);
    }

    // This show's languages.
    function useLanguages(): void {
        root.audioLang = root.prefs.audioLang ?? "";
        root.subLang = root.prefs.subLang ?? "";
        root.subsOff = !!root.prefs.subsOff;
    }

    // The source says where to play it from, now (also when a download's file is gone).
    property string fellBack: ""
    // A phone at home that has the file comes before streaming; the plugin takes over if the phone can't send it.
    property string phoneTried: ""
    function streamOrPhone(it: var, plugin: string): void {
        const phone = Link.fromPhone(it.id);
        if (!phone)
            return root.streamFrom(it, plugin);
        root.phoneTried = it.id;
        root.mpv.command(["loadfile", phone]);
    }
    function streamFrom(it: var, plugin: string): void {
        SourcePlugins.stream(plugin, it.remoteKind, it.remote, (s, err) => {
            if (!root || root.leaving || root.item !== it)
                return;
            if (!s) {
                root.error = err.title;
                root.errorDetail = err.message;
                root.buffering = false;
                return;
            }
            for (const k of Object.keys(s.headers))
                root.mpv.command(["change-list", "http-header-fields", "append", k + ": " + s.headers[k]]);
            root.streamSubs = s.subtitles;
            root.streamUrl = s.url;
            root.streamQualities = s.qualities ?? [];
            const q = root.streamQualities.find(x => x.label === root.resLabel);
            root.mpv.command(["loadfile", String(q ? q.url : s.url)]);
        }, it.id);
    }

    function report(): void {
        if (root.loaded && root.item && root.duration > 0)
            Player.position(root.item.id, root.pos, root.duration);
    }

    function finished(): void {
        if (root.finishedReported)
            return;
        root.finishedReported = true;
        Player.finished(root.item.id, root.duration);
        // Sleep timer "end of this episode": stop here.
        if (root.sleepMode < 0) {
            root.sleepMode = 0;
            root.quit();
            return;
        }
        if (root.nextItem && root.playlist.autoplayNext !== false)
            root.load(root.index + 1, false);
        else
            root.quit();
    }

    function quit(): void {
        if (root.leaving)
            return;
        root.report();
        root.mpv?.setProperty("pause", true);
        root.closed();
    }

    function goTo(i: int): void {
        if (i === root.index || i < 0 || i >= root.items.length)
            return;
        // Skipping ahead past the end counts the one you left as watched only if you
        // were near the end anyway (finished() handles a real end).
        root.load(i, false);
    }

    function seekBy(sec: real): void {
        if (!root.loaded)
            return;
        root.mpv.command(["seek", String(sec), "relative+exact"]);
        root.pos = Math.max(0, Math.min(root.duration, root.pos + sec));
    }

    function seekTo(frac: real): void {
        if (root.loaded && root.duration > 0)
            root.mpv.command(["seek", String(Math.max(0, Math.min(1, frac)) * root.duration), "absolute"]);
    }

    function seekAt(sec: real): void {
        if (!root.loaded)
            return;
        root.pos = Math.max(0, root.duration > 0 ? Math.min(root.duration, sec) : sec);
        root.mpv.command(["seek", String(root.pos), "absolute+exact"]);
    }

    // Play / pause pressed: its circle squares up and springs back.
    signal playPressed

    function togglePause(): void {
        if (root.loaded) {
            root.mpv.setProperty("pause", !root.paused);
            root.playPressed();
        }
    }

    Component.onDestruction: {
        Skips.rest();
        root.report();
        Player.playing = false;
        if (Player.page === root)
            Player.page = null;
        Player.closed();
    }

    onPausedChanged: Player.playing = loaded && !paused
    onLoadedChanged: Player.playing = loaded && !paused
    readonly property bool measured: loaded && duration > 0
    onMeasuredChanged: if (measured) findSkips()

    Connections {
        target: Player

        function onQuitRequested(): void {
            root.quit();
        }
    }

    Connections {
        target: TvState

        function onLeavingChanged(): void {
            if (TvState.leaving) {
                root.report();
                root.mpv?.setProperty("pause", true);
            }
        }
    }

    // ------------------------------------------------------------------ tracks

    readonly property var subTracks: tracks.filter(t => t.type === "sub")
    readonly property var audioTracks: tracks.filter(t => t.type === "audio")
    readonly property var langNames: ({ en: "English", eng: "English", ja: "Japanese", jpn: "Japanese", es: "Spanish", spa: "Spanish", fr: "French", fre: "French", fra: "French", de: "German", ger: "German", deu: "German", ar: "Arabic", ara: "Arabic", it: "Italian", ita: "Italian", pt: "Portuguese", por: "Portuguese", ko: "Korean", kor: "Korean", zh: "Chinese", chi: "Chinese", zho: "Chinese", ru: "Russian", rus: "Russian", hi: "Hindi", hin: "Hindi", tr: "Turkish", tur: "Turkish", nl: "Dutch", dut: "Dutch", nld: "Dutch", pl: "Polish", pol: "Polish", sv: "Swedish", swe: "Swedish", id: "Indonesian", ind: "Indonesian", ms: "Malay", may: "Malay", msa: "Malay", th: "Thai", tha: "Thai", vi: "Vietnamese", vie: "Vietnamese", cs: "Czech", cze: "Czech", ces: "Czech", da: "Danish", dan: "Danish", fi: "Finnish", fin: "Finnish", no: "Norwegian", nor: "Norwegian", nob: "Norwegian", el: "Greek", gre: "Greek", ell: "Greek", he: "Hebrew", heb: "Hebrew", hu: "Hungarian", hun: "Hungarian", ro: "Romanian", rum: "Romanian", ron: "Romanian", uk: "Ukrainian", ukr: "Ukrainian", fil: "Filipino" })

    function langOf(t: var): string {
        return t?.lang ? (root.langNames[String(t.lang).toLowerCase()] ?? String(t.lang).toUpperCase()) : "";
    }

    function trackName(t: var): string {
        if (!t)
            return "";
        const lang = root.langOf(t);
        if (lang)
            return lang;
        if (t.title && String(t.title).length < 30)
            return String(t.title);
        return t.type === "audio" && root.audioTracks.length < 2 ? qsTr("Original") : qsTr("Track %1").arg(t.id);
    }

    // The smaller line under a track: its own title, channels, forced, from a file ...
    function trackDetail(t: var): string {
        const out = [];
        const name = root.trackName(t);
        if (t.title && String(t.title) !== name)
            out.push(String(t.title));
        const ch = Number(t["demux-channel-count"] ?? 0);
        if (t.type === "audio" && ch > 0)
            out.push(ch === 6 ? "5.1" : ch === 8 ? "7.1" : ch === 2 ? qsTr("Stereo") : ch === 1 ? qsTr("Mono") : qsTr("%1 channels").arg(ch));
        if (t.forced)
            out.push(qsTr("Forced"));
        if (t["hearing-impaired"])
            out.push(qsTr("SDH"));
        if (t.commentary)
            out.push(qsTr("Commentary"));
        if (t.external)
            out.push(qsTr("From a file"));
        // Several subtitles in one language that the file doesn't name: told apart.
        const same = t.type === "sub" ? root.subTracks.filter(x => root.trackName(x) === name) : [];
        if (!out.length && same.length > 1)
            out.push(qsTr("%1 of %2").arg(same.findIndex(x => x.id === t.id) + 1).arg(same.length), /pgs|dvd|dvb/.test(t.codec ?? "") ? qsTr("Pictures, like on the disc") : qsTr("Text"));
        return [...new Set(out)].join(" · ");
    }

    readonly property var currentSub: subTracks.find(t => String(t.id) === sid) ?? null
    readonly property var currentAudio: audioTracks.find(t => t.selected) ?? null
    readonly property var speeds: [0.5, 0.75, 1, 1.25, 1.5, 2]

    function speedText(v: real): string {
        return v === 1 ? qsTr("Normal") : String(v) + "×";
    }

    // "S1 E4", or the item's own badge.
    function epLabel(it: var): string {
        if (!it)
            return "";
        if (it.season !== undefined && it.number !== undefined)
            return qsTr("S%1 E%2").arg(it.season).arg(it.number);
        return it.badge ?? "";
    }

    // ------------------------------------------------------------------ skip / up next

    // Synced skips: where the video's own chapters mark them, else what TV mode found
    // (Skips: the surest, or the one you picked), else where this season's others have it.
    function chapterAt(names: var): var {
        const c = root.chapters;
        const i = c.findIndex(x => names.test(String(x.title ?? "").trim()));
        const end = i < 0 ? 0 : i + 1 < c.length ? c[i + 1].time : root.duration;
        return i >= 0 && end > c[i].time ? { start: c[i].time, end: end, length: 0, by: ["chapters"], score: 1 } : null;
    }
    function skipAt(kind: string, names: var): var {
        const _ = Skips.data;
        const id = root.item?.id ?? "";
        const picked = Skips.data[id]?.pick?.[kind];
        const c = (picked ? null : root.chapterAt(names)) ?? Skips.best(id, kind) ?? Skips.learned(root.item?.ask?.show ?? root.showId, root.item?.ask?.own ?? 0, id, kind, root.duration);
        if (!c || kind !== "outro" || !(root.duration > 0))
            return c;
        // Credits taken on a longer or shorter cut sit as far from this one's end.
        const shift = c.length > 0 ? root.duration - c.length : 0;
        return c.start + shift < root.duration ? Object.assign({}, c, { start: c.start + shift, end: Math.min(c.end + shift, root.duration) }) : null;
    }
    readonly property var introAt: skipAt("intro", /^(intro|opening|op|title sequence)\b/i)
    readonly property var outroSynced: skipAt("outro", /^(outro|ending|ed|credits|end credits|closing credits)\b/i)
    // Looked up once it plays (its length is known then), with the ones around it.
    function findSkips(): void {
        const it = root.item;
        if (!it?.ask || !(root.duration > 0))
            return;
        const i = root.index;
        Skips.want(it.ask, root.duration, [i + 1, i - 1, i + 2, i - 2, i + 3].map(k => root.items[k]?.ask).filter(x => x));
    }

    readonly property real introEnd: introAt && pos >= introAt.start && pos < introAt.end ? introAt.end : -1
    // The closing credits: where they end while you're in them (the end of the video when
    // they run to it), else -1.
    readonly property var outroNow: outroMode !== "custom" ? outroSynced : duration > 0 && outroAt > 0 ? { start: duration - outroAt, end: duration - outroAt + outroLen } : null
    readonly property real outroEnd: outroNow && pos >= outroNow.start && pos < outroNow.end ? outroNow.end : -1
    // Whether this one has an intro / credits to skip at all (their bar buttons stay put
    // and light up when they apply).
    readonly property bool hasIntro: introMode === "custom" ? introSkip > 0 : introMode === "auto" && !!introAt
    readonly property bool hasOutro: outroMode !== "off" && !!outroNow
    // "From TheIntroDB, AniSkip · 95% sure", for its row in Settings.
    function skipFrom(kind: string): string {
        const c = kind === "intro" ? root.introAt : root.outroSynced;
        if (!c)
            return Skips.busy.includes(root.item?.id) ? qsTr("Looking for it…") : Skips.data[root.item?.id]?.pick?.[kind] === "none" ? qsTr("You turned off what was found") : Skips.missing && root.series && TvConfig.data.skipListen !== false ? qsTr("Not online. Install %1 to find it by listening").arg(Skips.missing) : qsTr("Not found for this one yet");
        return qsTr("%1 – %2 · from %3").arg(Music.time(c.start)).arg(Music.time(c.end)).arg(Sources.names(c.by)) + (c.by[0] === "chapters" ? "" : qsTr(", %1% sure").arg(Math.round(c.score * 100)));
    }
    // More than one to choose from: a row to pick another.
    function pickRow(kind: string, label: string): var {
        const id = root.item?.id ?? "", list = Skips.choices(id, kind);
        const on = kind === "intro" ? root.introMode : root.outroMode;
        if (on !== "auto" || !list.length)
            return [];
        const none = Skips.data[id]?.pick?.[kind] === "none";
        return [{ key: kind + "Pick", label: label, value: none ? qsTr("Don't use any") : list.length === 1 ? qsTr("Use it") : qsTr("%1 of %2").arg(list.indexOf(Skips.best(id, kind)) + 1).arg(list.length), detail: qsTr("If it skips at the wrong time, try another"), adjust: true }];
    }
    // Only with this show's intro skip synced (Settings in the player).
    readonly property bool showSkip: introMode === "auto" && introEnd > 0 && loaded
    readonly property bool showOutro: outroMode !== "off" && outroEnd > 0 && loaded
    // The last minute, only while nobody knows where the credits are: else they'd be skipped too early.
    readonly property bool showUpNext: nextItem !== null && loaded && duration > 120 && (duration - pos) < Math.min(60, duration * 0.06) && !(hasOutro && pos < outroNow.start)
    // The floating button over the picture: Skip intro (left), Skip credits or Up next (right).
    readonly property string floater: showSkip ? "skip" : showOutro && nextItem ? "upnext" : showOutro ? "outro" : showUpNext ? "upnext" : ""

    // ------------------------------------------------------------------ controls

    property bool overlay: true
    // "float" (Skip intro / Up next), "seek", or "controls" (index into `controls`)
    property string row: "controls"
    property int col: 0
    // An open list: "", "episodes", "subs", "audio", "speed"
    property string menu: ""
    property int menuIndex: 0
    // Where the open menu's button is (in the page), for its pop-out to grow from.
    property rect menuFrom: Qt.rect(1920 - 200, 1080 - 200, 60, 60)

    // Three groups along the bottom, balanced: the round buttons split evenly between
    // the left and the right, playback in the middle (the main thing). Focus runs left
    // to right. Each button carries the controller button that reaches it directly.
    readonly property var controls: {
        const side = [];
        if (root.series)
            side.push({ id: "episodes", icon: "video_library", caption: qsTr("Episodes"), enabled: true });
        if (root.chapters.length > 1)
            side.push({ id: "chapters", icon: "bookmarks", caption: qsTr("Chapters"), enabled: true });
        side.push({ id: "audio", icon: "graphic_eq", caption: root.currentAudio ? root.trackName(root.currentAudio) : qsTr("Audio"), enabled: root.audioTracks.length > 1 });
        if (root.streamQualities.length)
            side.push({ id: "res", icon: "high_quality", caption: root.resLabel || qsTr("Auto"), enabled: true });
        side.push({ id: "volume", icon: root.muted || root.volume === 0 ? "volume_off" : "volume_up", caption: root.muted ? qsTr("Muted") : root.volume + "%", enabled: true });
        side.push({ id: "speed", icon: "speed", caption: root.speed === 1 ? qsTr("Speed") : String(root.speed) + "×", enabled: root.loaded });
        side.push({ id: "subs", icon: "subtitles", caption: root.currentSub ? root.trackName(root.currentSub) : qsTr("Subtitles off"), enabled: true });
        side.push({ id: "settings", icon: "tune", caption: qsTr("Settings"), enabled: true });
        const half = Math.ceil(side.length / 2);
        const out = side.slice(0, half).map(c => Object.assign({ group: "left" }, c));
        if (root.hasIntro)
            out.push({ id: "skipN", group: "center", icon: "fast_forward", skip: true, label: root.introMode === "custom" ? qsTr("Skip %1").arg(Music.time(root.introSkip)) : qsTr("Intro"), enabled: root.loaded && (root.introMode === "custom" || root.introEnd > 0) });
        if (root.series)
            out.push({ id: "prev", group: "center", icon: "skip_previous", label: root.prevItem ? root.epLabel(root.prevItem) : "", enabled: root.prevItem !== null, hint: "prevTab" });
        out.push({ id: "back10", group: "center", icon: "replay_10", enabled: root.loaded });
        out.push({ id: "play", group: "center", icon: root.paused ? "play_arrow" : "pause", big: true, enabled: root.loaded, hint: "accept" });
        out.push({ id: "fwd10", group: "center", icon: "forward_10", enabled: root.loaded });
        if (root.series)
            out.push({ id: "next", group: "center", icon: "skip_next", label: root.nextItem ? root.epLabel(root.nextItem) : "", enabled: root.nextItem !== null, after: true, hint: "nextTab" });
        // With a next episode, its button already skips the credits (the Up next card does too).
        if (root.hasOutro && !root.nextItem)
            out.push({ id: "outro", group: "center", icon: "fast_forward", skip: true, label: qsTr("Credits"), enabled: root.outroEnd > 0, after: true });
        return out.concat(side.slice(half).map(c => Object.assign({ group: "right" }, c)));
    }
    readonly property int playCol: Math.max(0, controls.findIndex(c => c.id === "play"))
    readonly property string focusedId: row === "controls" ? (controls[col]?.id ?? "") : row
    Component.onCompleted: {
        col = playCol;
        Player.page = root;
    }

    function poke(): void {
        root.overlay = true;
        hideTimer.restart();
    }

    Timer {
        id: hideTimer

        interval: 4500
        onTriggered: if (!root.paused && !root.error && root.menu === "" && !(root.focusedId === "prev" || root.focusedId === "next") && root.measureFrom < 0) root.overlay = false
    }

    function press(id: string): void {
        switch (id) {
        case "hide":
            // Hidden until the mouse, a key or the controller is used.
            hideTimer.stop();
            root.overlay = false;
            break;
        case "prev":
            if (root.prevItem)
                root.goTo(root.index - 1);
            break;
        case "next":
            if (root.nextItem) {
                // Skipped on purpose: counts as finished if you were near the end.
                if (root.duration > 0 && root.pos / root.duration > 0.9)
                    Player.finished(root.item.id, root.duration);
                root.finishedReported = true;
                root.goTo(root.index + 1);
            }
            break;
        case "back10":
            root.seekBy(-10);
            break;
        case "fwd10":
            root.seekBy(10);
            break;
        case "skipN":
            // Synced: the intro that was found.
            if (root.introMode !== "custom") {
                root.press("skip");
                break;
            }
            // This show's intro length, from wherever you are.
            if (root.introSkip > 0) {
                root.seekBy(root.introSkip);
                root.osd(qsTr("Skipped %1").arg(root.fmtDur(root.introSkip)));
            }
            break;
        case "play":
        case "seek":
            root.togglePause();
            break;
        case "skip":
            if (root.introEnd > 0)
                root.mpv.command(["seek", String(root.introEnd), "absolute+exact"]);
            break;
        case "outro":
            // Credits to the end: on to the next one (or the end).
            if (root.outroEnd > 0) {
                if (root.nextItem)
                    root.press("next");
                else
                    root.mpv.command(["seek", String(Math.min(root.outroEnd, root.duration - 1)), "absolute+exact"]);
            }
            break;
        case "upnext":
            root.press("next");
            break;
        case "episodes":
        case "chapters":
        case "subs":
        case "audio":
        case "speed":
        case "res":
        case "volume":
        case "settings":
            root.openMenu(id);
            break;
        }
    }

    function moveCol(d: int): void {
        for (let i = root.col + d; i >= 0 && i < root.controls.length; i += d)
            if (root.controls[i].enabled) {
                root.col = i;
                return;
            }
    }

    // ------------------------------------------------------------------ menus

    readonly property int chapterNow: {
        let k = -1;
        for (let i = 0; i < root.chapters.length; i++)
            if (root.chapters[i].time <= root.pos + 0.5)
                k = i;
        return k;
    }

    readonly property var menuEntries: {
        switch (root.menu) {
        case "episodes":
            return root.items.map((it, i) => ({ key: i, label: it.title, detail: root.epLabel(it), on: i === root.index, item: it }));
        case "chapters":
            return root.chapters.map((c, i) => ({ key: c.time, label: c.title || qsTr("Chapter %1").arg(i + 1), detail: Music.time(c.time), on: i === root.chapterNow }));
        case "subs":
            return [{ key: "file", label: qsTr("Add a subtitle file…"), detail: qsTr("Any kind: SRT, ASS, VTT, TTML, SUB, SUP, zipped …"), icon: "folder_open" }, { key: "no", label: qsTr("Off"), detail: "", on: root.sid === "no" }].concat(root.subTracks.map(t => ({ key: String(t.id), label: root.trackName(t), detail: root.trackDetail(t), on: String(t.id) === root.sid })));
        case "audio":
            return root.audioTracks.map(t => ({ key: String(t.id), label: root.trackName(t), detail: root.trackDetail(t), on: !!t.selected }));
        case "res":
            return [""].concat(root.streamQualities.map(q => q.label)).map(l => ({ key: l, label: l || qsTr("Auto"), detail: l ? "" : qsTr("The source picks"), on: l === root.resLabel }));
        case "speed":
            return root.speeds.map(v => ({ key: v, label: root.speedText(v), detail: "", on: v === root.speed }));
        case "volume":
            return [
                { key: "volume", label: qsTr("Volume"), value: root.muted ? qsTr("Muted") : root.volume + "%", detail: qsTr("Left / right, the same as in your menu"), adjust: true },
                { key: "mute", label: root.muted ? qsTr("Unmute") : qsTr("Mute"), icon: root.muted ? "volume_up" : "volume_off" }
            ];
        case "settings":
            return [
                { key: "intro", label: root.series ? qsTr("Intro skip for this show") : qsTr("Intro skip for this video"), value: root.introMode === "off" ? qsTr("Off") : root.introMode === "auto" ? qsTr("Synced") : qsTr("Your own: %1").arg(root.fmtDur(root.introSkip)), detail: root.introMode === "off" ? qsTr("No skip buttons") : root.introMode === "auto" ? root.skipFrom("intro") : qsTr("A Skip button jumps this far · left / right changes it"), adjust: true },
            ].concat(root.pickRow("intro", qsTr("Intro found"))).concat([
                { key: "measure", label: root.measureFrom >= 0 && root.measuring === "intro" ? qsTr("Now press A when the intro ends") : qsTr("Measure the intro"), detail: root.measureFrom >= 0 && root.measuring === "intro" ? qsTr("Started at %1").arg(Music.time(root.measureFrom)) : qsTr("Press A when it starts, then again when it ends"), icon: "timer" },
                { key: "outro", label: root.series ? qsTr("Credits skip for this show") : qsTr("Credits skip for this video"), value: root.outroMode === "off" ? qsTr("Off") : root.outroMode === "auto" ? qsTr("Synced") : qsTr("Your own: %1").arg(root.fmtDur(root.outroLen)), detail: root.outroMode === "off" ? qsTr("No Skip credits") : root.outroMode === "auto" ? root.skipFrom("outro") : (root.outroLen < root.outroAt ? qsTr("From %1 before the end").arg(root.fmtDur(root.outroAt)) : qsTr("To the end")) + qsTr(" · left / right changes it"), adjust: true },
            ]).concat(root.pickRow("outro", qsTr("Credits found"))).concat([
                { key: "measureOutro", label: root.measureFrom >= 0 && root.measuring === "outro" ? qsTr("Now press A when the credits end") : qsTr("Measure the credits"), detail: root.measureFrom >= 0 && root.measuring === "outro" ? qsTr("Started at %1").arg(Music.time(root.measureFrom)) : qsTr("Press A when they start, then again when they end"), icon: "timer" }
            ]).concat(root.streamQualities.length ? [{ key: "res", label: qsTr("Resolution"), value: root.resLabel || qsTr("Auto"), detail: qsTr("What the source offers"), adjust: true }] : []).concat([
                { key: "subScale", label: qsTr("Subtitle size"), value: Math.round(root.subScale * 100) + "%", adjust: true },
                { key: "subDelay", label: qsTr("Subtitle timing"), value: root.signedSec(root.subDelay), detail: qsTr("If the words come early or late"), adjust: true },
                { key: "audioDelay", label: qsTr("Audio timing"), value: root.signedSec(root.audioDelay), detail: qsTr("If voices don't match lips"), adjust: true },
                { key: "volume", label: qsTr("Volume"), value: root.muted ? qsTr("Muted") : Math.round(root.volume) + "%", adjust: true },
                { key: "night", label: qsTr("Night mode"), value: root.night ? qsTr("On") : qsTr("Off"), detail: qsTr("Quiet parts louder, loud parts quieter"), adjust: true },
                { key: "fill", label: qsTr("Picture"), value: root.fillScreen ? qsTr("Fill the screen") : qsTr("Fit"), detail: qsTr("Fill crops the black bars"), adjust: true },
                { key: "sleep", label: qsTr("Sleep timer"), value: root.sleepMode === 0 ? qsTr("Off") : root.sleepMode < 0 ? qsTr("End of this episode") : qsTr("%1 min").arg(Math.ceil(root.sleepLeft / 60)), adjust: true }
            ]);
        }
        return [];
    }
    readonly property string menuTitle: ({ episodes: qsTr("Episodes"), chapters: qsTr("Chapters"), subs: qsTr("Subtitles"), audio: qsTr("Audio"), speed: qsTr("Playback speed"), res: qsTr("Resolution"), volume: qsTr("Volume"), settings: qsTr("Settings") })[menu] ?? ""

    function openMenu(m: string): void {
        if (m === "audio" && root.audioTracks.length < 2)
            return;
        root.menu = m;
        root.menuIndex = m === "settings" || m === "volume" ? 0 : Math.max(0, root.menuEntries.findIndex(e => e.on));
        root.poke();
    }

    // Remembered per plugin; the video reloads where it was.
    function setRes(label: string): void {
        if (label === root.resLabel)
            return;
        PlayerPrefs.setAll({ [root.resKey]: label });
        const q = root.streamQualities.find(x => x.label === label);
        root.mpv.setProperty("start", String(Math.max(0, root.pos)));
        root.mpv.command(["loadfile", String(q ? q.url : root.streamUrl)]);
    }

    // Left / right on a Settings row.
    function adjust(key: string, d: int): void {
        switch (key) {
        case "introPick":
        case "outroPick":
            Skips.cyclePick(root.item?.id ?? "", key.slice(0, 5), d);
            break;
        case "res": {
            // Remembered per plugin; the video reloads where it was.
            const labels = [""].concat(root.streamQualities.map(q => q.label));
            root.setRes(labels[(labels.indexOf(root.resLabel) + d + labels.length) % labels.length]);
            break;
        }
        case "outro": {
            // Off <-> Synced <-> your own: credits running to the end, in 5 s steps.
            const m = root.outroMode;
            if (m === "custom") {
                const v = Math.min(900, root.outroLen + d * 5);
                PlayerPrefs.setShow(root.showId, v > 0 ? { outroLen: v, outroAt: Math.max(v, root.outroAt + (root.outroLen >= root.outroAt ? d * 5 : 0)) } : { outroMode: "auto", outroAt: 0, outroLen: 0 });
            } else if (d > 0) {
                PlayerPrefs.setShow(root.showId, m === "off" ? { outroMode: "auto" } : { outroMode: "custom", outroAt: Math.max(60, root.outroAt), outroLen: Math.max(60, root.outroLen) });
            } else if (m === "auto") {
                PlayerPrefs.setShow(root.showId, { outroMode: "off" });
            }
            break;
        }
        case "intro": {
            // Off <-> Synced <-> your own length, in 5 s steps.
            const m = root.introMode;
            if (m === "custom") {
                const v = Math.min(600, root.introSkip + d * 5);
                PlayerPrefs.setShow(root.showId, v > 0 ? { introSkip: v } : { introMode: "auto" });
            } else if (d > 0) {
                PlayerPrefs.setShow(root.showId, m === "off" ? { introMode: "auto" } : { introMode: "custom", introSkip: Math.max(5, root.introSkip) });
            } else if (m === "auto") {
                PlayerPrefs.setShow(root.showId, { introMode: "off" });
            }
            break;
        }
        case "subScale": {
            const v = Math.max(0.5, Math.min(2.5, Math.round((root.subScale + d * 0.1) * 10) / 10));
            PlayerPrefs.setShow(root.showId, { subScale: v });
            PlayerPrefs.setAll({ subScale: v });
            break;
        }
        case "subDelay":
            PlayerPrefs.setShow(root.showId, { subDelay: Math.round((root.subDelay + d * 0.1) * 10) / 10 });
            break;
        case "audioDelay":
            PlayerPrefs.setShow(root.showId, { audioDelay: Math.round((root.audioDelay + d * 0.05) * 100) / 100 });
            break;
        case "volume":
            root.setVolume(d);
            break;
        case "mute":
            root.toggleMute();
            break;
        case "night":
            PlayerPrefs.setAll({ night: !root.night });
            break;
        case "fill":
            PlayerPrefs.setShow(root.showId, { fill: !root.fillScreen });
            break;
        case "sleep": {
            const steps = [0, 15, 30, 45, 60, 90, -1];
            const cur = root.sleepMode < 0 ? -1 : root.sleepMode;
            const i = Math.max(0, steps.indexOf(cur));
            root.setSleep(steps[(i + d + steps.length) % steps.length]);
            break;
        }
        }
    }

    // A step louder (1) or quieter (-1). (The new level is read back a moment later.)
    // (The pop-up volume bar shows the level, and the warning past 125 %.)
    function setVolume(d: int): void {
        Volume.step(d);
    }

    function toggleMute(): void {
        Volume.toggleMute();
    }

    // ------------------------------------------------------------------ sleep timer

    property int sleepLeft: 0

    function setSleep(m: int): void {
        root.sleepMode = m;
        root.sleepLeft = m > 0 ? m * 60 : 0;
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.sleepMode > 0 && root.loaded && !root.paused
        onTriggered: {
            root.sleepLeft--;
            if (root.sleepLeft <= 0) {
                root.sleepMode = 0;
                root.mpv.setProperty("pause", true);
                root.osd(qsTr("Sleep timer: paused"));
            }
        }
    }

    // ------------------------------------------------------------------ subtitle files

    signal pickSubtitle(string folder)

    readonly property string folder: {
        const src = String(root.item?.source ?? "").replace(/^file:\/\//, "");
        return src.startsWith("/") ? src.slice(0, src.lastIndexOf("/")) : (Quickshell.env("HOME") + "/Downloads");
    }

    // A file picked in the file picker: made playable (any format), added and shown.
    function addSubtitle(path: string): void {
        if (!path)
            return;
        root.subSource = path;
        subPrep.command = ["python3", "-I", Player.pluginDir + "/helpers/subs.py", "prepare", path, (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/caelestia-tv-mode/subs"];
        subPrep.running = true;
        root.osd(qsTr("Adding subtitles…"));
    }

    property string subSource: ""

    Process {
        id: subPrep

        stdout: StdioCollector {
            onStreamFinished: {
                let r;
                try {
                    r = JSON.parse(text);
                } catch (e) {
                    r = { error: "?" };
                }
                if (r.path) {
                    // Named after the file that was picked (a .ttml shows as such, not .srt).
                    const title = root.subSource.split("/").pop();
                    root.mpv.command(["sub-add", r.path, "select", title]);
                    root.subsOff = false;
                    // Comes back next time this episode plays.
                    const extra = (PlayerPrefs.show(root.item.id).extraSubs ?? []).filter(x => (x.path ?? x) !== r.path).concat([{ path: r.path, title: title }]);
                    PlayerPrefs.setShow(root.item.id, { extraSubs: extra });
                    root.osd(qsTr("Subtitles added"));
                } else {
                    root.osd(qsTr("Couldn't read that subtitle file"));
                }
            }
        }
    }

    // The second A of a measure: the intro's length, or where the credits are.
    function endMeasure(): void {
        const len = Math.max(5, Math.round(root.pos - root.measureFrom));
        if (root.measuring === "outro") {
            // Kept as time before the end: the next episode's credits are there too.
            const at = Math.max(len, Math.round(root.duration - root.measureFrom));
            PlayerPrefs.setShow(root.showId, { outroMode: "custom", outroAt: at, outroLen: len });
            root.osd(qsTr("Credits skip set: %1, %2 before the end").arg(root.fmtDur(len)).arg(root.fmtDur(at)));
        } else {
            PlayerPrefs.setShow(root.showId, { introMode: "custom", introSkip: len });
            root.osd(qsTr("Intro skip set to %1").arg(root.fmtDur(len)));
        }
        root.measureFrom = -1;
    }

    function pick(i: int): void {
        const e = root.menuEntries[i];
        if (!e)
            return;
        const m = root.menu;
        if (m === "settings" || m === "volume") {
            if (e.key === "measure" || e.key === "measureOutro") {
                const what = e.key === "measure" ? "intro" : "outro";
                if (root.measureFrom >= 0 && root.measuring === what) {
                    root.endMeasure();
                } else {
                    root.measuring = what;
                    root.measureFrom = root.pos;
                    root.menu = "";
                    root.osd(what === "intro" ? qsTr("Intro start marked: press A when it ends") : qsTr("Credits start marked: press A when they end"));
                }
            } else {
                root.adjust(e.key, 1);
            }
            return;
        }
        root.menu = "";
        switch (m) {
        case "episodes":
            root.goTo(e.key);
            break;
        case "chapters":
            root.mpv.command(["seek", String(e.key), "absolute+exact"]);
            break;
        case "subs":
            if (e.key === "file") {
                root.mpv.setProperty("pause", true);
                root.pickSubtitle(root.folder);
                break;
            }
            root.pickSub(e.key);
            break;
        case "audio":
            root.pickAudio(e.key);
            break;
        case "speed":
            root.mpv.setProperty("speed", e.key);
            break;
        case "res":
            root.setRes(e.key);
            break;
        }
        root.poke();
    }

    // A track by its number ("no": no subtitles), kept for the whole show.
    function pickSub(id: string): void {
        root.mpv.setProperty("sid", id);
        root.subsOff = id === "no";
        if (!root.subsOff)
            root.subLang = String(root.subTracks.find(t => String(t.id) === id)?.lang ?? "");
        PlayerPrefs.setShow(root.showId, { subsOff: root.subsOff, subLang: root.subLang });
    }

    function pickAudio(id: string): void {
        root.mpv.setProperty("aid", id);
        root.audioLang = String(root.audioTracks.find(t => String(t.id) === id)?.lang ?? "");
        PlayerPrefs.setShow(root.showId, { audioLang: root.audioLang });
    }

    function menuNav(a: string): void {
        const n = root.menuEntries.length;
        switch (a) {
        case "up":
            root.menuIndex = Math.max(0, root.menuIndex - 1);
            break;
        case "down":
            root.menuIndex = Math.min(n - 1, root.menuIndex + 1);
            break;
        case "prevPage":
            root.menuIndex = Math.max(0, root.menuIndex - 5);
            break;
        case "nextPage":
            root.menuIndex = Math.min(n - 1, root.menuIndex + 5);
            break;
        case "accept":
            root.pick(root.menuIndex);
            break;
        case "left":
        case "right":
            if ((root.menu === "settings" || root.menu === "volume") && root.menuEntries[root.menuIndex]?.adjust)
                root.adjust(root.menuEntries[root.menuIndex].key, a === "right" ? 1 : -1);
            else if (a === "left")
                root.menu = "";
            break;
        case "back":
            root.menu = "";
            break;
        case "options":
            if (root.menu === "settings")
                root.menu = "";
            else
                root.openMenu("settings");
            break;
        case "view":
            if (root.menu === "speed")
                root.menu = "";
            else
                root.openMenu("speed");
            break;
        case "x":
            if (root.menu === "subs")
                root.menu = "";
            else
                root.openMenu("subs");
            break;
        case "details":
            if (root.menu === "episodes" || root.menu === "audio")
                root.menu = "";
            else
                root.openMenu(root.series ? "episodes" : "audio");
            break;
        }
    }

    // ------------------------------------------------------------------ input

    function nav(a: string): bool {
        if (a === "homeTap")
            return false;
        if (root.error) {
            if (a === "back" || a === "accept")
                root.quit();
            else if (a === "x")
                root.load(root.index, false);
            else if (a === "nextTab" && root.nextItem)
                root.press("next");
            return true;
        }
        const wasHidden = !root.overlay;
        root.poke();
        if (root.menu !== "") {
            root.menuNav(a);
            return true;
        }
        if (root.measureFrom >= 0 && a === "accept") {
            root.endMeasure();
            return true;
        }
        // Back leaves, as "Back to TV mode" says (H / View hides the controls).
        if (a === "back") {
            root.quit();
            return true;
        }
        switch (a) {
        case "search":
            // R3 / S: the pop-up (Skip intro, Skip credits, Up next) in one press, wherever
            // the focus is; or your own intro length.
            if (root.floater !== "")
                root.press(root.floater);
            else if (root.introMode === "custom" && root.introSkip > 0)
                root.press("skipN");
            return true;
        case "x":
            root.openMenu("subs");
            return true;
        case "details":
            root.openMenu(root.series ? "episodes" : "audio");
            return true;
        case "options":
            root.openMenu("settings");
            return true;
        case "prevTab":
            root.press("prev");
            return true;
        case "nextTab":
            root.press("next");
            return true;
        case "prevPage":
            root.seekBy(-10);
            return true;
        case "nextPage":
            root.seekBy(10);
            return true;
        case "view":
            // Hide or show the controls (shown again by poke() above when hidden).
            if (!wasHidden)
                root.press("hide");
            return true;
        }
        if (wasHidden) {
            // Controls hidden: quick ones without moving focus.
            if (a === "accept") {
                if (root.floater)
                    root.press(root.floater);
                else
                    root.togglePause();
            } else if (a === "left") {
                root.seekBy(-10);
            } else if (a === "right") {
                root.seekBy(10);
            }
            return true;
        }
        switch (a) {
        case "up":
            if (root.row === "controls")
                root.row = "seek";
            else if (root.row === "seek" && root.floater)
                root.row = "float";
            return true;
        case "down":
            if (root.row === "float")
                root.row = "seek";
            else if (root.row === "seek") {
                root.row = "controls";
                root.col = root.playCol;
            }
            return true;
        case "left":
            if (root.row === "seek")
                root.seekBy(-10);
            else if (root.row === "controls")
                root.moveCol(-1);
            return true;
        case "right":
            if (root.row === "seek")
                root.seekBy(10);
            else if (root.row === "controls")
                root.moveCol(1);
            return true;
        case "accept":
            if (root.row === "float")
                root.press(root.floater);
            else if (root.row === "seek")
                root.togglePause();
            else if (root.controls[root.col]?.enabled)
                root.press(root.controls[root.col].id);
            return true;
        }
        return true;
    }

    // Keys of their own (TvRoot asks first): Space / K pause, J / L seek, N / P episodes,
    // C subtitles, F / Q leave.
    function key(event: var): bool {
        switch (event.key) {
        case Qt.Key_Space:
        case Qt.Key_K:
        case Qt.Key_MediaPlay:
        case Qt.Key_MediaTogglePlayPause:
            root.togglePause();
            root.poke();
            return true;
        case Qt.Key_J:
            root.seekBy(-10);
            root.poke();
            return true;
        case Qt.Key_L:
            root.seekBy(10);
            root.poke();
            return true;
        case Qt.Key_N:
        case Qt.Key_MediaNext:
            root.press("next");
            root.poke();
            return true;
        case Qt.Key_P:
        case Qt.Key_MediaPrevious:
            root.press("prev");
            root.poke();
            return true;
        case Qt.Key_C:
            root.nav("x");
            return true;
        case Qt.Key_H:
            root.nav("view");
            return true;
        case Qt.Key_S:
            root.press(root.floater !== "" ? root.floater : "skipN");
            root.poke();
            return true;
        case Qt.Key_M:
            root.toggleMute();
            return true;
        case Qt.Key_Plus:
        case Qt.Key_Equal:
        case Qt.Key_0:
        case Qt.Key_VolumeUp:
            root.setVolume(1);
            return true;
        case Qt.Key_Minus:
        case Qt.Key_9:
        case Qt.Key_VolumeDown:
            root.setVolume(-1);
            return true;
        case Qt.Key_E:
            if (root.series)
                root.nav("details");
            return true;
        case Qt.Key_F:
            root.quit();
            return true;
        }
        return false;
    }

    onFloaterChanged: if (!floater && row === "float") row = "controls"
    // Keep the focus on the same button when buttons come and go (chapters, tracks).
    property string colId: "play"
    onColChanged: colId = controls[col]?.id ?? colId
    onControlsChanged: {
        const i = controls.findIndex(c => c.id === colId);
        col = i >= 0 ? i : playCol;
    }

    // ------------------------------------------------------------------ the picture

    Rectangle {
        anchors.fill: parent
        color: "black"
    }

    // The video at the screen's real pixel size (the page is laid out at 1080p and
    // scaled, the video is drawn at full resolution and scaled back to fit).
    Loader {
        id: video

        width: 1920 * TvState.uiScale
        height: 1080 * TvState.uiScale
        scale: 1 / Math.max(0.01, TvState.uiScale)
        transformOrigin: Item.TopLeft
        source: "PlayerVideo.qml"
        // Starting it holds the screen still for a moment: once the page has faded in.
        active: false
    }

    Timer {
        interval: 340
        running: true
        onTriggered: video.active = true
    }

    Connections {
        target: root.mpv
        ignoreUnknownSignals: true

        function onReady(): void {
            const m = root.mpv;
            for (const [name, type] of [["time-pos", "double"], ["duration", "double"], ["pause", "bool"], ["paused-for-cache", "bool"], ["seeking", "bool"], ["eof-reached", "bool"], ["speed", "double"], ["sid", "string"], ["track-list", "node"], ["chapter-list", "node"]])
                m.observe(name, type);
            const ao = Quickshell.env("TV_PLAYER_AO");
            if (ao)
                m.setProperty("ao", ao);
            // This show's languages and settings.
            root.useLanguages();
            root.applySettings();
            m.setProperty("sub-pos", root.overlayShown ? 74 : 100);
            root.load(root.index, true);
        }

        function onFileLoaded(): void {
            root.loaded = true;
            root.buffering = false;
            // Subtitle files found next to the video when it was added.
            for (const sub of root.item?.subs ?? [])
                root.mpv.command(["sub-add", String(sub), "auto"]);
            for (const sub of root.streamSubs)
                root.mpv.command(["sub-add", String(sub.url), "auto", sub.lang || qsTr("Subtitles"), sub.lang || ""]);
            // Ones picked from a file before.
            for (const sub of PlayerPrefs.show(root.item?.id ?? "").extraSubs ?? [])
                root.mpv.command(["sub-add", String(sub.path ?? sub), "auto"].concat(sub.title ? [sub.title] : []));
        }

        function onEndFile(reason: string): void {
            if (reason === "error") {
                const it = root.item;
                if (it && root.phoneTried === it.id) {
                    root.phoneTried = "";
                    root.streamFrom(it, it.plugin || it.backup);
                    return;
                }
                // A download whose file was moved or deleted: stream it from its source.
                if (it?.backup && it.remote && root.fellBack !== it.id) {
                    root.fellBack = it.id;
                    root.streamOrPhone(it, it.backup);
                    return;
                }
                root.error = qsTr("This can't be played right now.");
                root.buffering = false;
                root.loaded = false;
            }
        }

        function onMpvChanged(name: string, value: var): void {
            switch (name) {
            case "time-pos":
                root.pos = Number(value) || 0;
                break;
            case "duration":
                root.duration = Number(value) || 0;
                break;
            case "pause":
                root.paused = !!value;
                if (root.paused)
                    root.report();
                root.poke();
                break;
            case "paused-for-cache":
            case "seeking":
                root.buffering = !!value && root.loaded;
                break;
            case "eof-reached":
                if (value && root.loaded)
                    root.finished();
                break;
            case "speed":
                root.speed = Number(value) || 1;
                break;
            case "sid":
                root.sid = String(value ?? "no");
                break;
            case "track-list":
                root.tracks = value ?? [];
                break;
            case "chapter-list":
                root.chapters = value ?? [];
                break;
            }
        }
    }

    // Positions go to History every few seconds, so Resume survives anything.
    Timer {
        interval: 5000
        repeat: true
        running: root.loaded && !root.paused
        onTriggered: root.report()
    }

    // Mouse: moving shows the controls, a click pauses, right click goes back.
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: root.overlay || root.menu !== "" ? Qt.ArrowCursor : Qt.BlankCursor
        onPositionChanged: root.poke()
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                root.nav("back");
                return;
            }
            if (root.menu !== "")
                root.menu = "";
            else
                root.togglePause();
            root.poke();
        }
        onWheel: wheel => {
            root.seekBy(wheel.angleDelta.y > 0 ? 10 : -10);
            root.poke();
        }
    }

    LoadingDots {
        anchors.centerIn: parent
        visible: root.buffering && !root.error
    }

    // Can't play
    Column {
        anchors.centerIn: parent
        spacing: 18
        visible: root.error !== ""

        Symbol {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "error"
            size: 72
            fill: 1
            color: Colours.palette.m3primary
        }

        TText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.error
            font.pixelSize: 40
            font.weight: 600
            color: root.fg
        }

        TText {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 1200
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.errorDetail !== "" ? root.errorDetail : root.item?.on ? Link.why(root.item.on) || qsTr("%1 didn't send it. Is it still on and at home?").arg(Link.where(root.item.on).name) : root.item?.plugin ? qsTr("%1 couldn't play it. Try again in a bit.").arg(SourcePlugins.name(root.item.plugin)) : /^https?:/.test(String(root.item?.source ?? "")) ? qsTr("Check the link works, and that yt-dlp is installed for sites like YouTube.") : qsTr("The file may have moved or been deleted.")
            font.pixelSize: 22
            color: Qt.alpha(root.fg, 0.7)
        }

        Item {
            width: 1
            height: 16
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 14

            PillButton {
                text: qsTr("Back")
                button: "back"
                focused: true
                onClicked: root.quit()
            }

            PillButton {
                text: qsTr("Try again")
                button: "x"
                icon: "refresh"
                onClicked: root.load(root.index, false)
            }

            PillButton {
                visible: root.nextItem !== null
                text: qsTr("Next episode · %1").arg(root.epLabel(root.nextItem))
                button: "nextTab"
                icon: "skip_next"
                onClicked: root.press("next")
            }
        }
    }

    // ------------------------------------------------------------------ overlay

    // A round button that opens out sideways into a pill with what it is (or its current
    // value) while it's focused or its menu is open; the ones beside it make room.
    component SideButton: Item {
        id: sb

        required property var modelData
        readonly property int at: root.controls.findIndex(c => c.id === modelData.id)
        readonly property bool open: root.menu === modelData.id
        readonly property bool on: (root.row === "controls" && root.col === at && root.menu === "") || open

        width: pill.width
        height: 60
        opacity: modelData.enabled ? 1 : 0.4

        // Its menu pops out of it (followed while it opens out and its row makes room).
        function place(): void {
            const p = pill.mapToItem(root, 0, 0);
            root.menuFrom = Qt.rect(p.x, p.y, pill.width, pill.height);
        }

        onOpenChanged: if (open) place()
        onXChanged: if (open) place()
        onWidthChanged: if (open) place()
        Component.onCompleted: if (open) Qt.callLater(place)

        Rectangle {
            id: pill

            width: sb.on ? 60 + cap.width + 22 : 60
            height: 60
            radius: 30
            // Open: its pop-out (ButtonMenuShape) draws this same fill round it and on.
            color: sb.open ? "transparent" : Qt.alpha(root.fg, sb.on || sbArea.containsMouse ? 0.24 : 0.12)
            clip: true

            Behavior on width {
                Anim {
                    type: Anim.DefaultSpatial
                }
            }

            Behavior on color {
                CAnim {}
            }

            Symbol {
                x: 30 - width / 2
                anchors.verticalCenter: parent.verticalCenter
                text: sb.modelData.icon
                fill: 1
                size: 28
                color: root.fg
            }

            TText {
                id: cap

                x: 56
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 170)
                elide: Text.ElideRight
                text: sb.modelData.caption ?? ""
                font.pixelSize: 18
                font.weight: 600
                color: root.fg
                opacity: sb.on ? 1 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: 200
                    }
                }
            }
        }

        FocusRing {
            anchors.fill: pill
            radius: height / 2
            gap: 2
            shown: sb.on && !sb.open
        }

        // The controller button that opens it, on the button itself.
        ButtonGlyph {
            visible: (sb.modelData.hint ?? "") !== "" && TvConfig.data.showHints
            x: 60 - width * 0.7
            y: -height * 0.3
            button: sb.modelData.hint ?? "accept"
            keyText: sb.modelData.key ?? ""
            size: 24
            filled: true
            tint: root.fg
            onTint: "#0b0d16"
        }

        MouseArea {
            id: sbArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: sb.modelData.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onEntered: root.poke()
            onClicked: {
                if (!sb.modelData.enabled)
                    return;
                root.row = "controls";
                root.col = sb.at;
                if (sb.open)
                    root.menu = "";
                else
                    root.press(sb.modelData.id);
                root.poke();
            }
        }
    }

    readonly property bool overlayShown: (overlay || paused || menu !== "") && !error

    // Subtitles move up out of the way of the controls.
    onOverlayShownChanged: root.mpv?.setProperty("sub-pos", overlayShown ? 74 : 100)

    // A menu open: the picture behind it blurs as it opens, so what's in it reads.
    ButtonMenuFrost {
        anchors.fill: parent
        behind: video
        btn: popout.from
        up: true
        t: popout.shown
        endX: popout.fullX
        endW: popout.fullW
        endH: popout.fullH
        curve: popout.gap
    }

    // A menu open: the picture steps back under the controls, so the menu reads.
    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 0.5 * popout.shown
        visible: opacity > 0
    }

    Item {
        id: chrome

        anchors.fill: parent
        opacity: root.overlayShown ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 320
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: Qt.rgba(0, 0, 0, 0.75)
                }
                GradientStop {
                    position: 0.22
                    color: "transparent"
                }
                GradientStop {
                    position: 0.55
                    color: "transparent"
                }
                GradientStop {
                    position: 1
                    color: Qt.rgba(0, 0, 0, 0.9)
                }
            }
        }

        // Title
        Column {
            x: 96
            y: 56
            spacing: 8

            TText {
                visible: text !== ""
                text: root.item?.subtitle ?? ""
                font.pixelSize: 20
                color: Qt.alpha(root.fg, 0.75)
            }

            TText {
                width: 1300
                elide: Text.ElideRight
                text: root.item?.title ?? ""
                font.pixelSize: 44
                font.weight: 700
                font.letterSpacing: -0.88
                color: root.fg
            }
        }

        // B Back, top right
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 96
            y: 64
            spacing: 12

            Symbol {
                anchors.verticalCenter: parent.verticalCenter
                visible: !backGlyph.visible
                text: "arrow_back"
                size: 28
                color: Qt.alpha(root.fg, 0.85)
            }

            ButtonGlyph {
                id: backGlyph

                anchors.verticalCenter: parent.verticalCenter
                visible: TvConfig.data.showHints
                button: "back"
                size: 28
                filled: false
                tint: Qt.alpha(root.fg, 0.85)
            }

            TText {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Back to TV mode")
                font.pixelSize: 19
                color: Qt.alpha(root.fg, 0.85)
            }
        }

        MouseArea {
            anchors.right: parent.right
            anchors.rightMargin: 86
            y: 54
            width: 280
            height: 50
            cursorShape: Qt.PointingHandCursor
            onClicked: root.quit()
        }

        Column {
            id: bottom

            x: 96
            width: 1920 - 192
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 96
            spacing: 30

            // Seek bar
            Row {
                id: seekRow

                // An open menu covers its height: it makes way to the menu's side.
                readonly property bool menuLeft: popout.fullX + popout.fullW / 2 < 960
                readonly property real cut: menuLeft ? popout.fullX + popout.fullW + 32 - 96 : 1920 - 96 - popout.fullX + 32

                x: menuLeft ? cut * popout.shown : 0
                width: parent.width - cut * popout.shown
                spacing: 24

                TText {
                    id: elapsed

                    anchors.verticalCenter: parent.verticalCenter
                    text: Music.time(root.pos)
                    font.pixelSize: 20
                    font.features: ({ tnum: 1 })
                    color: root.fg
                }

                Item {
                    id: bar

                    readonly property real frac: root.duration > 0 ? Math.min(1, root.pos / root.duration) : 0
                    readonly property bool on: root.row === "seek" && root.menu === ""

                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - elapsed.width - remaining.width - 48
                    height: 24

                    // Played so far: a wave while it plays, a flat line while paused
                    // (Material 3 Expressive); what's left is a flat, faint track.
                    property real thick: bar.on || barArea.containsMouse ? 12 : 8
                    property real amp: root.paused || !root.loaded ? 0 : 1
                    property real phase: 0

                    Behavior on thick {
                        NumberAnimation {
                            duration: 160
                        }
                    }
                    Behavior on amp {
                        NumberAnimation {
                            duration: 420
                            easing.type: Easing.OutCubic
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: bar.width * bar.frac
                        width: Math.max(0, parent.width - x)
                        height: bar.thick
                        radius: height / 2
                        color: Qt.alpha(root.fg, 0.25)
                    }

                    WaveLine {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(1, bar.width * bar.frac)
                        height: 24
                        colour: Colours.palette.m3primary
                        thick: bar.thick
                        amp: 3.2 * bar.amp
                        phase: bar.phase
                        wavelength: 44
                        // Flattens near the ends so the caps sit on the line.
                        taper: 20
                    }

                    FrameAnimation {
                        running: bar.amp > 0 && chrome.visible && TvState.onScreen
                        onTriggered: {
                            bar.phase = (bar.phase + frameTime * 5) % (2 * Math.PI);
                        }
                    }

                    // Chapter marks
                    Repeater {
                        model: root.duration > 0 ? root.chapters.slice(1) : []

                        Rectangle {
                            required property var modelData

                            x: bar.width * Math.min(1, modelData.time / root.duration) - 1
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3
                            height: 14
                            radius: 1.5
                            color: Qt.alpha(root.fg, 0.7)
                        }
                    }

                    // Where a click would go
                    Rectangle {
                        visible: barArea.containsMouse
                        x: Math.max(0, Math.min(bar.width, barArea.mouseX)) - 1
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2
                        height: 22
                        color: root.fg
                        opacity: 0.8
                    }

                    TText {
                        visible: barArea.containsMouse && root.duration > 0
                        x: Math.max(0, Math.min(bar.width - width, barArea.mouseX - width / 2))
                        y: -40
                        text: Music.time(Math.max(0, Math.min(1, barArea.mouseX / bar.width)) * root.duration)
                        font.pixelSize: 18
                        font.weight: 600
                        color: root.fg
                    }

                    Rectangle {
                        x: bar.width * bar.frac - width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 24
                        height: 24
                        radius: 12
                        color: "white"
                        border.width: bar.on ? 6 : 0
                        border.color: Qt.alpha(Colours.palette.m3primary, 0.5)
                        scale: bar.on ? 1.25 : 1

                        Behavior on scale {
                            Anim {
                                type: Anim.FastSpatial
                            }
                        }
                    }

                    MouseArea {
                        id: barArea

                        anchors.fill: parent
                        anchors.topMargin: -12
                        anchors.bottomMargin: -12
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            root.seekTo(mouse.x / bar.width);
                            root.poke();
                        }
                        onPositionChanged: root.poke()
                    }
                }

                TText {
                    id: remaining

                    anchors.verticalCenter: parent.verticalCenter
                    text: "−" + Music.time(Math.max(0, root.duration - root.pos))
                    font.pixelSize: 20
                    font.features: ({ tnum: 1 })
                    color: Qt.alpha(root.fg, 0.75)
                }
            }

            // Lists (left) · playback (middle) · tracks and settings (right)
            Item {
                width: parent.width
                height: 96

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: transport.verticalCenter
                    spacing: 14

                    Repeater {
                        model: root.controls.filter(c => c.group === "left")

                        SideButton {}
                    }
                }

                Row {
                    id: transport

                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 18

                    Repeater {
                        model: root.controls.filter(c => c.group === "center")

                        Item {
                            id: tb

                            required property var modelData
                            readonly property int at: root.controls.findIndex(c => c.id === modelData.id)
                            readonly property bool on: root.row === "controls" && root.col === at && root.menu === ""
                            readonly property bool hasLabel: (modelData.label ?? "") !== ""

                            anchors.verticalCenter: parent.verticalCenter
                            width: modelData.big ? 96 : hasLabel ? 64 + label.implicitWidth + 18 : 64
                            height: modelData.big ? 96 : 64
                            opacity: modelData.enabled ? 1 : 0.35

                            // Play / pause: a circle that squares up when pressed, then
                            // springs back round.
                            property real squareness: 0

                            Connections {
                                target: root
                                enabled: !!tb.modelData.big

                                function onPlayPressed(): void {
                                    squash.restart();
                                }
                            }

                            SequentialAnimation {
                                id: squash

                                NumberAnimation {
                                    target: tb
                                    property: "squareness"
                                    to: 1
                                    duration: 140
                                    easing.type: Easing.OutCubic
                                }
                                NumberAnimation {
                                    target: tb
                                    property: "squareness"
                                    to: 0
                                    duration: 520
                                    easing.type: Easing.OutBack
                                    easing.overshoot: 2.2
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: Math.max(0, height / 2 - tb.squareness * height * 0.24)
                                color: tb.modelData.big ? root.fg : tb.modelData.skip ? Qt.alpha(Colours.palette.m3primary, tb.on || tbArea.containsMouse ? 0.5 : 0.32) : Qt.alpha(root.fg, tb.on || tbArea.containsMouse ? 0.24 : 0.12)
                                scale: tb.on ? 1.08 : 1

                                Behavior on scale {
                                    Anim {
                                        type: Anim.FastSpatial
                                    }
                                }

                                Behavior on color {
                                    CAnim {}
                                }

                                FocusRing {
                                    anchors.fill: parent
                                    radius: parent.radius + 6
                                    gap: 2
                                    shown: tb.on
                                }
                            }

                            Row {
                                anchors.centerIn: parent
                                layoutDirection: tb.modelData.after ? Qt.RightToLeft : Qt.LeftToRight
                                spacing: 6

                                Symbol {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tb.modelData.icon
                                    fill: 1
                                    size: tb.modelData.big ? 50 : 34
                                    color: tb.modelData.big ? "#0b0d16" : root.fg
                                }

                                TText {
                                    id: label

                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: tb.hasLabel
                                    text: tb.modelData.label ?? ""
                                    font.pixelSize: 18
                                    font.weight: 600
                                    color: root.fg
                                }
                            }

                            ButtonGlyph {
                                visible: (tb.modelData.hint ?? "") !== "" && tb.modelData.enabled && TvConfig.data.showHints
                                x: tb.modelData.after ? parent.width - width * 0.75 : -width * 0.25
                                y: -height * 0.35
                                button: tb.modelData.hint ?? "accept"
                                size: 24
                                filled: true
                                tint: root.fg
                                onTint: "#0b0d16"
                            }

                            MouseArea {
                                id: tbArea

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: tb.modelData.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onEntered: if (TvConfig.data.hoverFocus) {
                                    if (tb.modelData.enabled) {
                                        root.row = "controls";
                                        root.col = tb.at;
                                    }
                                    root.poke();
                                }
                                onClicked: {
                                    if (!tb.modelData.enabled)
                                        return;
                                    root.row = "controls";
                                    root.col = tb.at;
                                    root.press(tb.modelData.id);
                                    root.poke();
                                }
                            }
                        }
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: transport.verticalCenter
                    spacing: 14

                    Repeater {
                        model: root.controls.filter(c => c.group === "right")

                        SideButton {}
                    }
                }
            }
        }

        // Where previous / next go: shown while one is focused or under the mouse.
        Rectangle {
            id: epCard

            readonly property string which: root.menu === "" && (root.focusedId === "prev" || root.focusedId === "next") ? root.focusedId : ""
            readonly property var target: which === "prev" ? root.prevItem : which === "next" ? root.nextItem : null
            property var shown: null
            property string shownWhich: ""

            onTargetChanged: if (target) {
                shown = target;
                shownWhich = which;
            }

            x: (1920 - width) / 2
            y: bottom.y - height - 34
            width: cardRow.implicitWidth + 28
            height: 150
            radius: 24
            color: Qt.alpha(Colours.palette.m3surfaceContainer, 0.94)
            opacity: target ? 1 : 0
            visible: opacity > 0 && shown !== null

            Behavior on opacity {
                NumberAnimation {
                    duration: 200
                }
            }

            Row {
                id: cardRow

                x: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 20

                ClippingRectangle {
                    width: 216
                    height: 122
                    radius: 14
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                    Image {
                        anchors.fill: parent
                        source: epCard.shown?.thumb ?? ""
                        sourceSize.width: Math.ceil(216 * root.pixelScale)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    TText {
                        text: epCard.shownWhich === "prev" ? qsTr("PREVIOUS EPISODE") : qsTr("NEXT EPISODE")
                        font.pixelSize: 14
                        font.weight: 700
                        font.letterSpacing: 1.4
                        color: Colours.palette.m3primary
                    }

                    // From this one to that one
                    Row {
                        spacing: 10

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.epLabel(root.item)
                            font.pixelSize: 20
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                        }

                        Symbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "arrow_forward"
                            size: 22
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.epLabel(epCard.shown)
                            font.pixelSize: 20
                            font.weight: 700
                        }
                    }

                    TText {
                        width: Math.min(implicitWidth, 560)
                        elide: Text.ElideRight
                        text: epCard.shown?.title ?? ""
                        font.pixelSize: 24
                        font.weight: 600
                    }
                }
            }
        }

    }

    // Skip intro / Up next: stays up while it applies, even with the controls hidden
    // (A presses it then).
    Rectangle {
        id: floatBtn

        readonly property bool on: root.floater !== "" && root.menu === "" && (root.row === "float" || !root.overlayShown)
        // What it shows, kept while it fades out (so it doesn't jump sides as it goes).
        property string kind: "skip"

        Binding on kind {
            value: root.floater
            when: root.floater !== ""
            restoreMode: Binding.RestoreNone
        }

        x: kind === "skip" ? 96 : 1920 - 96 - width
        y: 1080 - 96 - 160 - height - 40
        width: kind === "upnext" ? upRow.implicitWidth + 28 : skipRow.implicitWidth + 44
        height: kind === "upnext" ? 110 : 62
        radius: kind === "upnext" ? 24 : 31
        color: kind === "upnext" ? Qt.alpha(Colours.palette.m3surfaceContainer, 0.94) : root.fg
        opacity: root.floater !== "" && !root.error && root.menu === "" ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 300
            }
        }

        FocusRing {
            anchors.fill: parent
            radius: floatBtn.radius
            gap: 2
            shown: floatBtn.on
        }

        Row {
            id: skipRow

            anchors.centerIn: parent
            spacing: 12
            visible: floatBtn.kind !== "upnext"

            // Its shortcut: R3 / RS on a controller, S on a keyboard.
            ButtonGlyph {
                anchors.verticalCenter: parent.verticalCenter
                button: "search"
                keyText: "S"
                filled: false
                tint: "#0b0d16"
            }

            TText {
                anchors.verticalCenter: parent.verticalCenter
                text: floatBtn.kind === "outro" ? qsTr("Skip credits") : qsTr("Skip intro")
                color: "#0b0d16"
                font.pixelSize: 21
                font.weight: 600
            }
        }

        Row {
            id: upRow

            x: 14
            anchors.verticalCenter: parent.verticalCenter
            visible: floatBtn.kind === "upnext"
            spacing: 18

            ClippingRectangle {
                width: 146
                height: 82
                radius: 14
                color: "#1a1418"

                // No picture of its own: the show's, soft and dark, with its number.
                Image {
                    anchors.fill: parent
                    visible: !root.nextItem?.thumb && status === Image.Ready
                    source: root.nextItem?.thumb ? "" : (u => u ? (u.startsWith("/") ? "file://" + u : u) : "")(root.nextItem?.art || root.playlist?.art || "")
                    sourceSize.width: 146
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blur: 1
                        blurMax: 24
                        brightness: -0.35
                    }
                }

                TText {
                    anchors.centerIn: parent
                    visible: !root.nextItem?.thumb
                    text: root.nextItem?.number ?? ""
                    font.pixelSize: 36
                    font.weight: 700
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.35)
                }

                Image {
                    anchors.fill: parent
                    source: root.nextItem?.thumb ?? ""
                    sourceSize.width: Math.ceil(146 * root.pixelScale)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                TText {
                    text: qsTr("UP NEXT · %1").arg(root.epLabel(root.nextItem))
                    font.pixelSize: 14
                    font.weight: 700
                    font.letterSpacing: 1.4
                    color: Colours.palette.m3primary
                }

                TText {
                    width: Math.min(implicitWidth, 340)
                    elide: Text.ElideRight
                    text: root.nextItem?.title ?? ""
                    font.pixelSize: 21
                    font.weight: 600
                }

                Row {
                    spacing: 8

                    // Its own shortcut, like Skip intro's: R3 / RS, or S.
                    ButtonGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        button: "search"
                        keyText: "S"
                        size: 24
                    }

                    TText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Play now")
                        font.pixelSize: 16
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.press(root.floater);
                root.poke();
            }
        }
    }

    // Volume, timing ... for a moment, top centre.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 150
        width: osdLabel.implicitWidth + 56
        height: 60
        radius: 30
        color: Qt.alpha(Colours.palette.m3surfaceContainer, 0.92)
        opacity: root.osdText !== "" ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 180
            }
        }

        TText {
            id: osdLabel

            anchors.centerIn: parent
            text: root.osdText
            font.pixelSize: 21
            font.weight: 600
        }
    }

    // ------------------------------------------------------------------ lists

    Item {
        id: popout

        anchors.fill: parent
        visible: popout.shown > 0.001

        // 0 closed .. 1 open: the menu grows up out of its button.
        property real shown: root.menu !== "" ? 1 : 0
        // Kept while it closes, so it shrinks back into the same button.
        property rect from: root.menuFrom
        property bool wide: false
        property real fullH: 600
        // The open menu's button icon, drawn again over its fill.
        property string icon: ""
        property var ctl: null
        // Only whole rows show: the list is as tall as the rows that fit (all one height in a
        // menu), and moves a row at a time to keep the pick in view.
        readonly property real pitch: kind === "episodes" ? 120 : entries.some(e => e.detail) ? 80 : 64
        readonly property real listTop: kind === "episodes" ? 130 : 110
        // (Up to just under the title, top left.)
        readonly property int fit: Math.max(1, Math.floor((from.y - gap - 160 - listTop - 12 - 90) / pitch))
        readonly property int shownRows: Math.min(entries.length, fit)
        property int first: 0

        function keep(): void {
            popout.first = Math.max(0, Math.min(popout.first, root.menuIndex), root.menuIndex - popout.shownRows + 1);
        }

        Connections {
            target: root

            function onMenuIndexChanged(): void {
                popout.keep();
            }
            // Opened: the pick in the middle where it can be.
            function onMenuChanged(): void {
                if (root.menu !== "")
                    Qt.callLater(() => popout.first = Math.max(0, Math.min(root.menuIndex - Math.floor((popout.shownRows - 1) / 2), popout.entries.length - popout.shownRows)));
            }
        }
        // What's in it, kept while it closes (so it never empties as it shrinks).
        property string kind: ""
        property string title: ""
        property var entries: []
        // The contents come in once it has grown, and go before it shrinks.
        property real contentShown: root.menu !== "" && popout.shown > 0.97 ? 1 : 0

        Behavior on contentShown {
            NumberAnimation {
                duration: 170
                easing.type: Easing.OutCubic
            }
        }

        Binding {
            target: popout
            property: "kind"
            value: root.menu
            when: root.menu !== ""
            restoreMode: Binding.RestoreNone
        }

        Binding {
            target: popout
            property: "title"
            value: root.menuTitle
            when: root.menu !== ""
            restoreMode: Binding.RestoreNone
        }

        Binding {
            target: popout
            property: "entries"
            value: root.menuEntries
            when: root.menu !== ""
            restoreMode: Binding.RestoreNone
        }
        readonly property real cx: from.x + from.width / 2
        // The curve from the button out into the pop-out (also its gap from the controls).
        readonly property real gap: 18
        readonly property real fullW: wide ? 820 : 600
        // Centred over the button, kept on screen, with room for the stem's curves.
        readonly property real fullX: Math.max(48, Math.min(1920 - 24 - fullW, cx - fullW / 2))
        // The whole thing comes out of the button's middle: the stem lengthens as the
        // pop-out grows.

        Behavior on shown {
            NumberAnimation {
                duration: popout.shown < 0.5 ? 520 : 320
                easing.type: Easing.BezierSpline
                easing.bezierCurve: popout.shown < 0.5 ? [0.05, 0.7, 0.1, 1, 1, 1] : [0.3, 0, 0.8, 0.15, 1, 1]
            }
        }

        Binding {
            target: popout
            property: "icon"
            value: root.controls.find(c => c.id === root.menu)?.icon ?? ""
            when: root.menu !== ""
            restoreMode: Binding.RestoreNone
        }

        Binding {
            target: popout
            property: "ctl"
            value: root.controls.find(c => c.id === root.menu) ?? null
            when: root.menu !== ""
            restoreMode: Binding.RestoreNone
        }

        Binding {
            target: popout
            property: "from"
            value: root.menuFrom
            when: root.menu !== ""
            restoreMode: Binding.RestoreNone
        }

        Binding {
            target: popout
            property: "wide"
            value: root.menu === "episodes" || root.menu === "settings"
            when: root.menu !== ""
            restoreMode: Binding.RestoreNone
        }

        // As tall as what's in it, up to the top of the screen.
        Binding {
            target: popout
            property: "fullH"
            value: popout.listTop + popout.shownRows * popout.pitch + 12 + 90
            when: root.menu !== "" && popout.entries.length > 0
            restoreMode: Binding.RestoreNone
        }

        function lerp(a: real, b: real): real {
            return a + (b - a) * popout.shown;
        }

        // Click outside to close; nothing behind reacts to the mouse meanwhile.
        MouseArea {
            anchors.fill: parent
            enabled: root.menu !== ""
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: root.menu = ""
        }

        // The button opens up into the pop-out in its own fill, as Caelestia's bar opens
        // into its pop-outs (its own fill is off meanwhile).
        ButtonMenuShape {
            id: shape

            anchors.fill: parent
            btn: popout.from
            fill: Qt.alpha(root.fg, 0.24)
            up: true
            t: popout.shown
            endX: popout.fullX
            endW: popout.fullW
            endH: popout.fullH
            curve: popout.gap
        }

        // The button's icon and controller hint, over the fill as they are on the button.
        Item {
            x: popout.from.x
            y: popout.from.y
            width: popout.from.width
            height: popout.from.height

            Symbol {
                x: 30 - width / 2
                anchors.verticalCenter: parent.verticalCenter
                text: popout.icon
                fill: 1
                size: 28
                color: root.fg
            }

            TText {
                x: 56
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, Math.max(0, parent.width - 56 - 22))
                elide: Text.ElideRight
                text: popout.ctl?.caption ?? ""
                font.pixelSize: 18
                font.weight: 600
                color: root.fg
            }

            ButtonGlyph {
                visible: (popout.ctl?.hint ?? "") !== "" && TvConfig.data.showHints
                x: 60 - width * 0.7
                y: -height * 0.3
                button: popout.ctl?.hint ?? "accept"
                keyText: popout.ctl?.key ?? ""
                size: 24
                filled: true
                tint: root.fg
                onTint: "#0b0d16"
            }
        }

        Rectangle {
            id: panel

            readonly property bool wide: popout.wide

            x: shape.panelX
            y: shape.panelY
            width: shape.panelW
            height: shape.panelH
            color: "transparent"
            clip: true
            visible: height > 0.5

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton)
                        root.menu = "";
                }
                // The wheel moves the pick a row at a time, so a row is never left half in view.
                onWheel: wheel => root.menuIndex = Math.max(0, Math.min(popout.entries.length - 1, root.menuIndex + (wheel.angleDelta.y > 0 ? -1 : 1)))
            }

            // At its full size, still on screen while the pop-out grows round it.
            Item {
                id: menuContent

                x: popout.fullX - panel.x
                y: panel.height - popout.fullH
                width: popout.fullW
                height: popout.fullH
                opacity: popout.contentShown

                TText {
                    x: 40
                    y: 36
                    text: popout.title
                    font.pixelSize: 32
                    font.weight: 700
                }

                TText {
                    x: 40
                    y: 84
                    visible: popout.kind === "episodes"
                    text: root.item?.show ?? ""
                    font.pixelSize: 18
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                }

                ListView {
                    id: list

                    x: 20
                    y: popout.listTop
                    width: parent.width - 40
                    height: popout.shownRows * popout.pitch + topMargin + bottomMargin
                    clip: true
                    topMargin: 6
                    bottomMargin: 6
                    // A count, not the rows: a change updates them in place instead of rebuilding
                    // the list, which jumped back to the top.
                    model: popout.entries.length
                    interactive: false
                    contentY: popout.first * popout.pitch - topMargin

                    Behavior on contentY {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }

                    delegate: Item {
                        id: entry

                        readonly property var modelData: popout.entries[index] ?? ({})
                        required property int index
                        readonly property bool on: root.menuIndex === index
                        readonly property bool ep: popout.kind === "episodes" && !!modelData.item
                        readonly property var hist: ep ? History.get(modelData.item.id) : null
                        readonly property real progress: hist && !hist.watched && (hist.duration ?? 0) > 0 ? Math.min(1, (hist.position ?? 0) / hist.duration) : 0

                        width: list.width
                        height: popout.pitch

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 6
                            radius: 18
                            color: entry.on ? Qt.alpha(root.fg, 0.1) : "transparent"

                            Behavior on color {
                                CAnim {}
                            }
                        }

                        FocusRing {
                            anchors.fill: parent
                            anchors.margins: 2
                            radius: 22
                            shown: entry.on
                        }

                        // Episodes: picture, "S1 E3", title, how far you got
                        ClippingRectangle {
                            id: thumb

                            x: 22
                            anchors.verticalCenter: parent.verticalCenter
                            visible: entry.ep
                            width: 160
                            height: 90
                            radius: 12
                            color: "#1a1418"

                            // No picture of its own: the show's, soft and dark, with its number
                            // (as on the show's page).
                            Image {
                                anchors.fill: parent
                                visible: entry.ep && !entry.modelData.item.thumb && status === Image.Ready
                                source: !entry.ep || entry.modelData.item.thumb ? "" : (u => u ? (u.startsWith("/") ? "file://" + u : u) : "")(entry.modelData.item.art || root.playlist?.art || "")
                                sourceSize.width: 160
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                layer.enabled: visible
                                layer.effect: MultiEffect {
                                    blurEnabled: true
                                    blur: 1
                                    blurMax: 24
                                    brightness: -0.35
                                }
                            }

                            TText {
                                anchors.centerIn: parent
                                visible: entry.ep && !entry.modelData.item.thumb
                                text: entry.ep ? (entry.modelData.item.number ?? "") : ""
                                font.pixelSize: 40
                                font.weight: 700
                                color: Qt.alpha(Colours.palette.m3onSurface, 0.35)
                            }

                            Image {
                                anchors.fill: parent
                                source: entry.ep ? (entry.modelData.item.thumb ?? "") : ""
                                sourceSize.width: Math.ceil(160 * root.pixelScale)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }

                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width * entry.progress
                                height: 5
                                visible: entry.progress > 0
                                color: Colours.palette.m3primary
                            }
                        }

                        Symbol {
                            x: 26
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !entry.ep && popout.kind !== "settings" || (entry.modelData.icon ?? "") !== ""
                            text: entry.modelData.icon ?? "check"
                            size: 28
                            fill: 1
                            color: Colours.palette.m3primary
                            opacity: entry.modelData.on || (entry.modelData.icon ?? "") !== "" ? 1 : 0
                        }

                        // Settings: the value, with ◀ ▶ to change it
                        Row {
                            id: valueRow

                            anchors.right: parent.right
                            anchors.rightMargin: 24
                            anchors.verticalCenter: parent.verticalCenter
                            visible: entry.modelData.value !== undefined
                            spacing: 4

                            Symbol {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !!entry.modelData.adjust
                                text: "chevron_left"
                                size: 26
                                color: Qt.alpha(Colours.palette.m3onSurface, entry.on ? 0.9 : 0.4)

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.adjust(entry.modelData.key, -1)
                                }
                            }

                            TText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: entry.modelData.value ?? ""
                                font.pixelSize: 19
                                font.weight: 600
                                color: Colours.palette.m3primary
                            }

                            Symbol {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !!entry.modelData.adjust
                                text: "chevron_right"
                                size: 26
                                color: Qt.alpha(Colours.palette.m3onSurface, entry.on ? 0.9 : 0.4)

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.adjust(entry.modelData.key, 1)
                                }
                            }
                        }

                        Column {
                            x: entry.ep ? thumb.x + thumb.width + 22 : (popout.kind === "settings" && (entry.modelData.icon ?? "") === "" ? 30 : 74)
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - x - 40 - (valueRow.visible ? valueRow.width + 16 : 0)
                            spacing: 4

                            TText {
                                visible: entry.ep
                                text: entry.modelData.on ? qsTr("%1 · NOW PLAYING").arg(entry.modelData.detail) : entry.hist?.watched ? qsTr("%1 · WATCHED").arg(entry.modelData.detail) : (entry.modelData.detail ?? "")
                                font.pixelSize: 14
                                font.weight: 700
                                font.letterSpacing: 1.2
                                color: entry.modelData.on ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.6)
                            }

                            TText {
                                width: parent.width
                                elide: Text.ElideRight
                                text: entry.modelData.label
                                font.pixelSize: entry.ep ? 21 : 22
                                font.weight: entry.modelData.on ? 700 : 500
                                color: entry.modelData.on && !entry.ep ? Colours.palette.m3primary : Colours.palette.m3onSurface
                            }

                            TText {
                                width: parent.width
                                elide: Text.ElideRight
                                visible: !entry.ep && text !== ""
                                text: entry.modelData.detail ?? ""
                                font.pixelSize: 15
                                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: if (TvConfig.data.hoverFocus) root.menuIndex = entry.index
                            onClicked: root.pick(entry.index)
                        }
                    }
                }

                Hints {
                    anchors.right: parent.right
                    anchors.rightMargin: 40
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 32
                    showHome: false
                    hints: popout.kind === "settings" && popout.entries[root.menuIndex]?.adjust ? [
                        { button: "left", label: qsTr("Less") },
                        { button: "right", label: qsTr("More") },
                        { button: "back", label: qsTr("Close") }
                    ] : [
                        { button: "accept", label: qsTr("Choose") },
                        { button: "back", label: qsTr("Close") }
                    ]
                }
            }
        }
    }
}
