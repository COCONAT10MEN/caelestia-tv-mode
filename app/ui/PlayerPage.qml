pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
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
    property real speed: 1
    property var tracks: []
    property var chapters: []
    property string sid: "no"
    property bool finishedReported: false
    // Languages picked here carry on to the next episode (track numbers may differ).
    property string audioLang: ""
    property string subLang: ""
    property bool subsOff: false

    // Over the picture the text is always light, whatever the theme.
    readonly property color fg: "#eef0f8"

    backdrop: playlist?.art ?? ""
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
        root.mpv.command(["loadfile", String(root.item.source)]);
        Player.started(root.item.id);
        root.poke();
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

    function togglePause(): void {
        if (root.loaded)
            root.mpv.setProperty("pause", !root.paused);
    }

    Component.onDestruction: {
        root.report();
        Player.playing = false;
        Player.closed();
    }

    onPausedChanged: Player.playing = loaded && !paused
    onLoadedChanged: Player.playing = loaded && !paused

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
    readonly property var langNames: ({ en: "English", eng: "English", ja: "Japanese", jpn: "Japanese", es: "Spanish", spa: "Spanish", fr: "French", fre: "French", fra: "French", de: "German", ger: "German", deu: "German", ar: "Arabic", ara: "Arabic", it: "Italian", ita: "Italian", pt: "Portuguese", por: "Portuguese", ko: "Korean", kor: "Korean", zh: "Chinese", chi: "Chinese", zho: "Chinese", ru: "Russian", rus: "Russian", hi: "Hindi", hin: "Hindi", tr: "Turkish", tur: "Turkish", nl: "Dutch", dut: "Dutch", nld: "Dutch", pl: "Polish", pol: "Polish", sv: "Swedish", swe: "Swedish" })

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

    readonly property real introEnd: {
        const c = root.chapters;
        for (let i = 0; i < c.length; i++) {
            if (/^(intro|opening|op|title sequence)\b/i.test(String(c[i].title ?? "").trim())) {
                const end = i + 1 < c.length ? c[i + 1].time : -1;
                if (root.pos >= c[i].time && end > root.pos)
                    return end;
            }
        }
        return -1;
    }
    readonly property bool showSkip: introEnd > 0 && loaded
    readonly property bool showUpNext: nextItem !== null && loaded && duration > 120 && (duration - pos) < Math.min(60, duration * 0.06)
    // The floating button over the picture: Skip intro or Up next.
    readonly property string floater: showSkip ? "skip" : showUpNext ? "upnext" : ""

    // ------------------------------------------------------------------ controls

    property bool overlay: true
    // "float" (Skip intro / Up next), "seek", or "controls" (index into `controls`)
    property string row: "controls"
    property int col: 0
    // An open list: "", "episodes", "subs", "audio", "speed"
    property string menu: ""
    property int menuIndex: 0

    readonly property var controls: {
        const out = [];
        if (root.series)
            out.push({ id: "prev", icon: "skip_previous", label: root.prevItem ? root.epLabel(root.prevItem) : "", enabled: root.prevItem !== null });
        out.push({ id: "back10", icon: "replay_10", enabled: root.loaded });
        out.push({ id: "play", icon: root.paused ? "play_arrow" : "pause", big: true, enabled: root.loaded });
        out.push({ id: "fwd10", icon: "forward_10", enabled: root.loaded });
        if (root.series)
            out.push({ id: "next", icon: "skip_next", label: root.nextItem ? root.epLabel(root.nextItem) : "", enabled: root.nextItem !== null, after: true });
        if (root.series)
            out.push({ id: "episodes", icon: "video_library", pill: true, text: qsTr("Episodes"), enabled: true });
        out.push({ id: "subs", icon: "subtitles", pill: true, text: root.currentSub ? root.trackName(root.currentSub) : qsTr("Subtitles off"), enabled: root.subTracks.length > 0 });
        out.push({ id: "audio", icon: "graphic_eq", pill: true, text: root.currentAudio ? root.trackName(root.currentAudio) : qsTr("Audio"), enabled: root.audioTracks.length > 1 });
        out.push({ id: "speed", icon: "speed", pill: true, text: root.speed === 1 ? "1×" : String(root.speed) + "×", enabled: root.loaded });
        return out;
    }
    readonly property int playCol: Math.max(0, controls.findIndex(c => c.id === "play"))
    readonly property string focusedId: row === "controls" ? (controls[col]?.id ?? "") : row
    Component.onCompleted: col = playCol

    function poke(): void {
        root.overlay = true;
        hideTimer.restart();
    }

    Timer {
        id: hideTimer

        interval: 4500
        onTriggered: if (!root.paused && !root.error && root.menu === "" && !(root.focusedId === "prev" || root.focusedId === "next")) root.overlay = false
    }

    function press(id: string): void {
        switch (id) {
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
        case "play":
        case "seek":
            root.togglePause();
            break;
        case "skip":
            if (root.introEnd > 0)
                root.mpv.command(["seek", String(root.introEnd), "absolute+exact"]);
            break;
        case "upnext":
            root.press("next");
            break;
        case "episodes":
        case "subs":
        case "audio":
        case "speed":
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

    readonly property var menuEntries: {
        switch (root.menu) {
        case "episodes":
            return root.items.map((it, i) => ({ key: i, label: it.title, detail: root.epLabel(it), on: i === root.index, item: it }));
        case "subs":
            return [{ key: "no", label: qsTr("Off"), detail: "", on: root.sid === "no" }].concat(root.subTracks.map(t => ({ key: String(t.id), label: root.trackName(t), detail: root.trackDetail(t), on: String(t.id) === root.sid })));
        case "audio":
            return root.audioTracks.map(t => ({ key: String(t.id), label: root.trackName(t), detail: root.trackDetail(t), on: !!t.selected }));
        case "speed":
            return root.speeds.map(v => ({ key: v, label: root.speedText(v), detail: "", on: v === root.speed }));
        }
        return [];
    }
    readonly property string menuTitle: ({ episodes: qsTr("Episodes"), subs: qsTr("Subtitles"), audio: qsTr("Audio"), speed: qsTr("Playback speed") })[menu] ?? ""

    function openMenu(m: string): void {
        if (m === "subs" && !root.subTracks.length)
            return;
        if (m === "audio" && root.audioTracks.length < 2)
            return;
        root.menu = m;
        root.menuIndex = Math.max(0, root.menuEntries.findIndex(e => e.on));
        root.poke();
    }

    function pick(i: int): void {
        const e = root.menuEntries[i];
        if (!e)
            return;
        const m = root.menu;
        root.menu = "";
        switch (m) {
        case "episodes":
            root.goTo(e.key);
            break;
        case "subs":
            root.mpv.setProperty("sid", e.key);
            root.subsOff = e.key === "no";
            if (!root.subsOff)
                root.subLang = String(root.subTracks.find(t => String(t.id) === e.key)?.lang ?? "");
            break;
        case "audio":
            root.mpv.setProperty("aid", e.key);
            root.audioLang = String(root.audioTracks.find(t => String(t.id) === e.key)?.lang ?? "");
            break;
        case "speed":
            root.mpv.setProperty("speed", e.key);
            break;
        }
        root.poke();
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
        case "back":
        case "left":
            root.menu = "";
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
        if (a === "back") {
            if (wasHidden || root.paused)
                root.quit();
            else
                root.overlay = false;
            return true;
        }
        switch (a) {
        case "x":
            root.openMenu("subs");
            return true;
        case "details":
            root.openMenu(root.series ? "episodes" : "audio");
            return true;
        case "options":
            root.togglePause();
            return true;
        case "prevTab":
            root.press("prev");
            return true;
        case "nextTab":
            root.press("next");
            return true;
        case "prevPage":
            root.seekBy(-60);
            return true;
        case "nextPage":
            root.seekBy(60);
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
        case Qt.Key_E:
            if (root.series)
                root.nav("details");
            return true;
        case Qt.Key_F:
        case Qt.Key_Q:
            root.quit();
            return true;
        }
        return false;
    }

    onFloaterChanged: if (!floater && row === "float") row = "controls"
    onControlsChanged: if (col >= controls.length) col = playCol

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
            m.setProperty("sub-pos", root.overlayShown ? 74 : 100);
            root.load(root.index, true);
        }

        function onFileLoaded(): void {
            root.loaded = true;
            root.buffering = false;
            // Subtitle files found next to the video when it was added.
            for (const sub of root.item?.subs ?? [])
                root.mpv.command(["sub-add", String(sub), "auto"]);
        }

        function onEndFile(reason: string): void {
            if (reason === "error") {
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
            text: /^https?:/.test(String(root.item?.source ?? "")) ? qsTr("Check the link works, and that yt-dlp is installed for sites like YouTube.") : qsTr("The file may have moved or been deleted.")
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
                visible: root.nextItem !== null
                text: qsTr("Next episode · %1").arg(root.epLabel(root.nextItem))
                button: "nextTab"
                icon: "skip_next"
                onClicked: root.press("next")
            }
        }
    }

    // ------------------------------------------------------------------ overlay

    readonly property bool overlayShown: (overlay || paused || menu !== "") && !error

    // Subtitles move up out of the way of the controls.
    onOverlayShownChanged: root.mpv?.setProperty("sub-pos", overlayShown ? 74 : 100)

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
                text: "arrow_back"
                size: 28
                color: Qt.alpha(root.fg, 0.85)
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
                width: parent.width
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

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: bar.on || barArea.containsMouse ? 12 : 8
                        radius: height / 2
                        color: Qt.alpha(root.fg, 0.25)

                        Behavior on height {
                            NumberAnimation {
                                duration: 160
                            }
                        }

                        Rectangle {
                            width: parent.width * bar.frac
                            height: parent.height
                            radius: parent.radius
                            color: Colours.palette.m3primary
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

            // Transport (left) and lists (right)
            Item {
                width: parent.width
                height: 100

                Row {
                    id: transport

                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 18

                    Repeater {
                        model: root.controls.filter(c => !c.pill)

                        Item {
                            id: tb

                            required property var modelData
                            required property int index
                            readonly property int at: root.controls.findIndex(c => c.id === modelData.id)
                            readonly property bool on: root.row === "controls" && root.col === at && root.menu === ""
                            readonly property bool hasLabel: (modelData.label ?? "") !== ""

                            anchors.verticalCenter: parent.verticalCenter
                            width: modelData.big ? 96 : hasLabel ? 64 + label.implicitWidth + 18 : 64
                            height: modelData.big ? 96 : 64
                            opacity: modelData.enabled ? 1 : 0.35

                            Rectangle {
                                anchors.fill: parent
                                radius: height / 2
                                color: tb.modelData.big ? root.fg : Qt.alpha(root.fg, tb.on || tbArea.containsMouse ? 0.24 : 0.12)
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
                                    radius: height / 2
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

                            MouseArea {
                                id: tbArea

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: tb.modelData.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onEntered: {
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
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    Repeater {
                        model: root.controls.filter(c => c.pill)

                        Rectangle {
                            id: pill

                            required property var modelData
                            readonly property int at: root.controls.findIndex(c => c.id === modelData.id)
                            readonly property bool on: (root.row === "controls" && root.col === at && root.menu === "") || root.menu === modelData.id

                            anchors.verticalCenter: parent.verticalCenter
                            width: pillRow.implicitWidth + 44
                            height: 60
                            radius: 30
                            color: root.menu === modelData.id ? Colours.palette.m3secondaryContainer : Qt.alpha(root.fg, pill.on || pillArea.containsMouse ? 0.24 : 0.12)
                            opacity: modelData.enabled ? 1 : 0.4

                            Behavior on color {
                                CAnim {}
                            }

                            FocusRing {
                                anchors.fill: parent
                                radius: height / 2
                                gap: 2
                                shown: pill.on && root.menu === ""
                            }

                            Row {
                                id: pillRow

                                anchors.centerIn: parent
                                spacing: 10

                                Symbol {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: pill.modelData.icon
                                    size: 26
                                    color: root.menu === pill.modelData.id ? Colours.palette.m3onSecondaryContainer : root.fg
                                }

                                TText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: pill.modelData.text
                                    font.pixelSize: 18
                                    font.weight: 500
                                    color: root.menu === pill.modelData.id ? Colours.palette.m3onSecondaryContainer : root.fg
                                }

                                Symbol {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "expand_less"
                                    size: 22
                                    color: root.menu === pill.modelData.id ? Colours.palette.m3onSecondaryContainer : Qt.alpha(root.fg, 0.7)
                                }
                            }

                            MouseArea {
                                id: pillArea

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: pill.modelData.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onEntered: root.poke()
                                onClicked: {
                                    if (!pill.modelData.enabled)
                                        return;
                                    root.row = "controls";
                                    root.col = pill.at;
                                    if (root.menu === pill.modelData.id)
                                        root.menu = "";
                                    else
                                        root.press(pill.modelData.id);
                                    root.poke();
                                }
                            }
                        }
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

            x: 96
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

        Hints {
            anchors.right: parent.right
            anchors.rightMargin: 96
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 34
            opacity: root.menu === "" ? 1 : 0
            hints: [
                { button: "accept", label: root.row === "seek" || root.focusedId === "play" ? (root.paused ? qsTr("Play") : qsTr("Pause")) : qsTr("Select") },
                { button: "x", label: qsTr("Subtitles") },
                { button: "details", label: root.series ? qsTr("Episodes") : qsTr("Audio") },
                { button: "back", label: root.paused ? qsTr("Back") : qsTr("Hide") }
            ]
        }
    }

    // Skip intro / Up next: stays up while it applies, even with the controls hidden
    // (A presses it then).
    Rectangle {
        id: floatBtn

        readonly property bool on: root.floater !== "" && root.menu === "" && (root.row === "float" || !root.overlayShown)

        anchors.right: parent.right
        anchors.rightMargin: 96
        y: 1080 - 96 - 160 - height - 40
        width: root.floater === "upnext" ? upRow.implicitWidth + 28 : skipText.implicitWidth + 64
        height: root.floater === "upnext" ? 110 : 62
        radius: root.floater === "upnext" ? 24 : 31
        color: root.floater === "upnext" ? Qt.alpha(Colours.palette.m3surfaceContainer, 0.94) : root.fg
        opacity: root.floater !== "" && !root.error && root.menu === "" ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 300
            }
        }

        FocusRing {
            anchors.fill: parent
            radius: height / 2
            gap: 2
            shown: floatBtn.on
        }

        TText {
            id: skipText

            anchors.centerIn: parent
            visible: root.floater === "skip"
            text: qsTr("Skip intro")
            color: "#0b0d16"
            font.pixelSize: 21
            font.weight: 600
        }

        Row {
            id: upRow

            x: 14
            anchors.verticalCenter: parent.verticalCenter
            visible: root.floater === "upnext"
            spacing: 18

            ClippingRectangle {
                width: 146
                height: 82
                radius: 14
                color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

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

                    ButtonGlyph {
                        anchors.verticalCenter: parent.verticalCenter
                        button: "accept"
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

    // ------------------------------------------------------------------ lists

    Item {
        anchors.fill: parent
        visible: panel.x < 1920

        // Click outside to close
        MouseArea {
            anchors.fill: parent
            enabled: root.menu !== ""
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: root.menu = ""
        }

        Rectangle {
            id: panel

            readonly property bool wide: root.menu === "episodes"
            property string shownMenu: ""

            x: root.menu !== "" ? 1920 - width - 48 : 1920 + 20
            y: 48
            width: wide ? 820 : 600
            height: 1080 - 96
            radius: 32
            color: Colours.palette.m3surfaceContainer

            Behavior on x {
                Anim {
                    type: Anim.DefaultSpatial
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton)
                        root.menu = "";
                }
                onWheel: wheel => list.flick(0, wheel.angleDelta.y * 8)
            }

            TText {
                x: 40
                y: 36
                text: root.menuTitle
                font.pixelSize: 32
                font.weight: 700
            }

            TText {
                x: 40
                y: 84
                visible: root.menu === "episodes"
                text: root.item?.show ?? ""
                font.pixelSize: 18
                color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
            }

            ListView {
                id: list

                x: 20
                y: root.menu === "episodes" ? 130 : 110
                width: parent.width - 40
                height: parent.height - y - 90
                clip: true
                spacing: 6
                model: root.menuEntries
                currentIndex: root.menuIndex
                highlight: Item {}
                highlightFollowsCurrentItem: true
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: 80
                preferredHighlightEnd: height - 120
                highlightMoveDuration: 220
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: entry

                    required property var modelData
                    required property int index
                    readonly property bool on: root.menuIndex === index
                    readonly property bool ep: root.menu === "episodes"
                    readonly property var hist: ep ? History.get(modelData.item.id) : null
                    readonly property real progress: hist && !hist.watched && (hist.duration ?? 0) > 0 ? Math.min(1, (hist.position ?? 0) / hist.duration) : 0

                    width: list.width
                    height: ep ? 120 : (modelData.detail ? 80 : 64)

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 6
                        radius: 18
                        color: entry.on ? Colours.palette.m3surfaceContainerHighest : "transparent"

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
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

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
                        visible: !entry.ep
                        text: "check"
                        size: 28
                        fill: 1
                        color: Colours.palette.m3primary
                        opacity: entry.modelData.on ? 1 : 0
                    }

                    Column {
                        x: entry.ep ? thumb.x + thumb.width + 22 : 74
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - 40
                        spacing: 4

                        TText {
                            visible: entry.ep
                            text: entry.modelData.on ? qsTr("%1 · NOW PLAYING").arg(entry.modelData.detail) : entry.hist?.watched ? qsTr("%1 · WATCHED").arg(entry.modelData.detail) : entry.modelData.detail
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
                            text: entry.modelData.detail
                            font.pixelSize: 15
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.menuIndex = entry.index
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
                hints: [
                    { button: "accept", label: qsTr("Choose") },
                    { button: "back", label: qsTr("Close") }
                ]
            }
        }
    }
}
