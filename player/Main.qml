pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import TvPlayer

// The TV mode video player (Player.dc.html). Video fills the screen; the overlay
// (title, seek bar, transport, tracks, Skip intro, Up next) shows on any input
// and fades after a few seconds while playing. Controller, keyboard and mouse.
Window {
    id: win

    readonly property var items: playlist.items
    property int index: Math.max(0, Math.min(playlist.index ?? 0, items.length - 1))
    readonly property var item: items[index]
    readonly property var nextItem: index + 1 < items.length ? items[index + 1] : null
    readonly property var prevItem: index > 0 ? items[index - 1] : null
    readonly property bool autoplayNext: playlist.autoplayNext !== false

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
    property string aid: "auto"
    property bool finishedReported: false

    readonly property real s: Math.min(width / 1920, height / 1080)
    readonly property color fg: "#eef0f8"
    property color accent: playlist.accent || "#ffb68f"

    Behavior on accent {
        ColorAnimation {
            duration: 1800
            easing.type: Easing.InOutQuad
        }
    }

    color: "black"
    title: item?.title ?? "Caelestia TV"

    // ------------------------------------------------------------------ playback

    function load(i: int, fromStart: bool): void {
        report();
        win.index = i;
        win.loaded = false;
        win.buffering = true;
        win.error = "";
        win.pos = 0;
        win.duration = 0;
        win.finishedReported = false;
        const start = fromStart ? 0 : Number(win.item.start ?? 0);
        mpv.setProperty("start", start > 5 ? String(start) : "none");
        mpv.setProperty("pause", false);
        mpv.command(["loadfile", String(win.item.source)]);
        Out.write(JSON.stringify({ e: "item", id: win.item.id }));
        win.poke();
    }

    function report(): void {
        if (win.loaded && win.item && win.duration > 0)
            Out.write(JSON.stringify({ e: "pos", id: win.item.id, t: win.pos, d: win.duration }));
    }

    function finished(): void {
        if (win.finishedReported)
            return;
        win.finishedReported = true;
        Out.write(JSON.stringify({ e: "done", id: win.item.id, d: win.duration }));
        if (win.nextItem && win.autoplayNext)
            win.load(win.index + 1, true);
        else
            win.quit();
    }

    function quit(): void {
        if (curtain.closing)
            return;
        report();
        Out.write(JSON.stringify({ e: "exit" }));
        // Fade to black, then go: TV mode comes back from black behind it.
        curtain.closing = true;
        mpv.setProperty("pause", true);
        quitTimer.start();
    }

    Timer {
        id: quitTimer

        interval: 320
        onTriggered: Qt.quit()
    }

    // First frame on screen: tell TV mode it can step aside (it's black there too).
    property bool announced: false

    onFrameSwapped: {
        if (!win.announced) {
            win.announced = true;
            Out.write(JSON.stringify({ e: "ready" }));
            liftFallback.start();
        }
    }

    // A slow start (a stream) still shows the overlay and the spinner after a moment.
    Timer {
        id: liftFallback

        interval: 1600
        onTriggered: curtain.lift()
    }

    function seekBy(sec: real): void {
        if (!win.loaded)
            return;
        mpv.command(["seek", String(sec), "relative+exact"]);
        win.pos = Math.max(0, Math.min(win.duration, win.pos + sec));
    }

    function togglePause(): void {
        mpv.setProperty("pause", !win.paused);
    }

    readonly property var subTracks: tracks.filter(t => t.type === "sub")
    readonly property var audioTracks: tracks.filter(t => t.type === "audio")

    function trackName(t: var): string {
        if (!t)
            return "";
        const lang = t.lang ? (langNames[t.lang] ?? t.lang.toUpperCase()) : "";
        if (t.title && t.title.length < 22)
            return t.title;
        if (lang)
            return lang;
        return t.type === "audio" && win.audioTracks.length < 2 ? qsTr("Original") : qsTr("Track %1").arg(t.id);
    }

    readonly property var langNames: ({ en: "English", eng: "English", ja: "Japanese", jpn: "Japanese", es: "Spanish", spa: "Spanish", fr: "French", fre: "French", fra: "French", de: "German", ger: "German", deu: "German", ar: "Arabic", ara: "Arabic", it: "Italian", ita: "Italian", pt: "Portuguese", por: "Portuguese", ko: "Korean", kor: "Korean", zh: "Chinese", chi: "Chinese", zho: "Chinese", ru: "Russian", rus: "Russian" })

    readonly property string subLabel: {
        const t = win.subTracks.find(x => String(x.id) === win.sid);
        return qsTr("Subtitles · %1").arg(t ? win.trackName(t) : qsTr("Off"));
    }
    readonly property string audioLabel: {
        const t = win.audioTracks.find(x => x.selected);
        return qsTr("Audio · %1").arg(t ? win.trackName(t) : qsTr("Original"));
    }

    function cycleSubs(): void {
        const ids = ["no"].concat(win.subTracks.map(t => String(t.id)));
        mpv.setProperty("sid", ids[(ids.indexOf(win.sid) + 1) % ids.length]);
    }

    function cycleAudio(): void {
        if (win.audioTracks.length > 1)
            mpv.command(["cycle", "audio"]);
    }

    readonly property var speeds: [1, 1.25, 1.5, 2, 0.75]

    function cycleSpeed(): void {
        const i = win.speeds.indexOf(win.speed);
        mpv.setProperty("speed", win.speeds[(i + 1) % win.speeds.length]);
    }

    // Skip intro: shown inside a chapter called Intro / Opening / OP.
    readonly property var introEnd: {
        const c = win.chapters;
        for (let i = 0; i < c.length; i++) {
            if (/^(intro|opening|op|title sequence)\b/i.test(String(c[i].title ?? "").trim())) {
                const end = i + 1 < c.length ? c[i + 1].time : -1;
                if (win.pos >= c[i].time && end > win.pos)
                    return end;
            }
        }
        return -1;
    }
    readonly property bool showSkip: introEnd > 0 && loaded

    function skipIntro(): void {
        if (win.introEnd > 0)
            mpv.command(["seek", String(win.introEnd), "absolute+exact"]);
    }

    readonly property bool showUpNext: nextItem !== null && duration > 120 && (duration - pos) < Math.min(60, duration * 0.06)

    MpvItem {
        id: mpv

        anchors.fill: parent

        Component.onCompleted: {
            observe("time-pos", "double");
            observe("duration", "double");
            observe("pause", "bool");
            observe("paused-for-cache", "bool");
            observe("seeking", "bool");
            observe("eof-reached", "bool");
            observe("speed", "double");
            observe("sid", "string");
            observe("aid", "string");
            observe("track-list", "node");
            observe("chapter-list", "node");
        }

        onReady: win.load(win.index, false)

        onFileLoaded: {
            win.loaded = true;
            win.buffering = false;
            // Subtitle files found next to the video when it was added.
            for (const sub of win.item?.subs ?? [])
                mpv.command(["sub-add", String(sub), "auto"]);
            curtain.lift();
        }

        onEndFile: reason => {
            if (reason === "error") {
                win.error = qsTr("This can't be played right now.");
                win.buffering = false;
            }
        }

        onMpvChanged: (name, value) => {
            switch (name) {
            case "time-pos":
                win.pos = Number(value) || 0;
                break;
            case "duration":
                win.duration = Number(value) || 0;
                break;
            case "pause":
                win.paused = !!value;
                if (win.paused)
                    win.report();
                win.poke();
                break;
            case "paused-for-cache":
            case "seeking":
                win.buffering = !!value && win.loaded;
                break;
            case "eof-reached":
                if (value && win.loaded)
                    win.finished();
                break;
            case "speed":
                win.speed = Number(value) || 1;
                break;
            case "sid":
                win.sid = String(value ?? "no");
                break;
            case "aid":
                win.aid = String(value ?? "auto");
                break;
            case "track-list":
                win.tracks = value ?? [];
                break;
            case "chapter-list":
                win.chapters = value ?? [];
                break;
            }
        }

        onAccentSampled: colour => win.accent = colour
    }

    // Positions go to TV mode every few seconds, so Resume survives a crash.
    Timer {
        interval: 5000
        repeat: true
        running: win.loaded && !win.paused
        onTriggered: win.report()
    }

    // Colours follow the picture, gently.
    Timer {
        interval: 4000
        repeat: true
        triggeredOnStart: true
        running: win.loaded && !win.paused && playlist.dynamicColour !== false
        onTriggered: mpv.sampleAccent()
    }

    // ------------------------------------------------------------------ input

    // Overlay focus: 0 seek bar, 1.. transport and track buttons; -1 = Skip intro.
    property bool overlay: true
    property int focusIndex: 3
    readonly property var buttons: ["prev", "back10", "play", "fwd10", "next", "subs", "audio", "speed"]

    function poke(): void {
        win.overlay = true;
        hideTimer.restart();
    }

    Timer {
        id: hideTimer

        interval: 4500
        onTriggered: if (!win.paused && !win.error) win.overlay = false
    }

    function buttonEnabled(b: string): bool {
        switch (b) {
        case "prev":
            return win.prevItem !== null;
        case "next":
            return win.nextItem !== null;
        case "subs":
            return win.subTracks.length > 0;
        case "audio":
            return win.audioTracks.length > 1;
        }
        return true;
    }

    function press(b: string): void {
        switch (b) {
        case "prev":
            if (win.pos > 10 || !win.prevItem)
                mpv.command(["seek", "0", "absolute"]);
            else
                win.load(win.index - 1, true);
            break;
        case "back10":
            win.seekBy(-10);
            break;
        case "play":
            win.togglePause();
            break;
        case "fwd10":
            win.seekBy(10);
            break;
        case "next":
            if (win.nextItem) {
                Out.write(JSON.stringify({ e: "done", id: win.item.id, d: win.duration, skipped: true }));
                win.finishedReported = true;
                win.load(win.index + 1, true);
            }
            break;
        case "subs":
            win.cycleSubs();
            break;
        case "audio":
            win.cycleAudio();
            break;
        case "speed":
            win.cycleSpeed();
            break;
        case "skip":
            win.skipIntro();
            break;
        case "upnext":
            win.press("next");
            break;
        }
    }

    function moveFocus(d: int): void {
        let i = win.focusIndex;
        do {
            i += d;
        } while (i >= 1 && i < win.buttons.length + 1 && !win.buttonEnabled(win.buttons[i - 1]))
        if (i >= 1 && i <= win.buttons.length)
            win.focusIndex = i;
        else if (i > win.buttons.length && win.showUpNext)
            win.focusIndex = win.buttons.length + 1;
    }

    function act(a: string): void {
        if (a === "homeTap" || a === "homeHold") {
            win.quit();
            return;
        }
        if (win.error) {
            if (a === "back" || a === "accept")
                win.quit();
            return;
        }
        const wasHidden = !win.overlay;
        win.poke();
        if (a === "back") {
            if (wasHidden || win.paused)
                win.quit();
            else
                win.overlay = false;
            return;
        }
        if (wasHidden) {
            // Overlay hidden: quick controls without opening anything.
            if (a === "accept") {
                if (win.showSkip)
                    win.skipIntro();
                else
                    win.togglePause();
            } else if (a === "left") {
                win.seekBy(-10);
            } else if (a === "right") {
                win.seekBy(10);
            }
            return;
        }
        switch (a) {
        case "up":
            if (win.focusIndex === 0 && win.showSkip)
                win.focusIndex = -1;
            else if (win.focusIndex > 0)
                win.focusIndex = 0;
            break;
        case "down":
            if (win.focusIndex <= 0)
                win.focusIndex = 3;
            break;
        case "left":
            if (win.focusIndex === 0)
                win.seekBy(-10);
            else if (win.focusIndex > 1)
                win.moveFocus(-1);
            break;
        case "right":
            if (win.focusIndex === 0)
                win.seekBy(10);
            else if (win.focusIndex > 0)
                win.moveFocus(1);
            break;
        case "accept":
            if (win.focusIndex === -1)
                win.press("skip");
            else if (win.focusIndex === 0)
                win.togglePause();
            else if (win.focusIndex > win.buttons.length)
                win.press("upnext");
            else
                win.press(win.buttons[win.focusIndex - 1]);
            break;
        case "x":
            win.cycleSubs();
            break;
        case "details":
            win.cycleAudio();
            break;
        case "prevTab":
            win.press("prev");
            break;
        case "nextTab":
            win.press("next");
            break;
        case "prevPage":
            win.seekBy(-60);
            break;
        case "nextPage":
            win.seekBy(60);
            break;
        case "options":
            win.togglePause();
            break;
        }
    }

    onShowSkipChanged: if (!showSkip && focusIndex === -1) focusIndex = 3
    onShowUpNextChanged: if (!showUpNext && focusIndex > buttons.length) focusIndex = 5

    LineProcess {
        id: pad

        onLine: text => {
            let m;
            try {
                m = JSON.parse(text);
            } catch (e) {
                return;
            }
            if (m.e === "nav" || m.e === "btn")
                win.act(m.k);
            else if (m.e === "home" && (m.k === "tap" || m.k === "hold"))
                win.act(m.k === "tap" ? "homeTap" : "homeHold");
        }

        Component.onCompleted: if (gamepadHelper) start("python3", ["-I", gamepadHelper])
    }

    Stdin {
        onLine: text => {
            if (text === "quit")
                win.quit();
            else if (text.startsWith("act "))
                win.act(text.slice(4));
        }
    }

    Item {
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            const map = {
                [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down",
                [Qt.Key_Return]: "accept", [Qt.Key_Enter]: "accept", [Qt.Key_Escape]: "back", [Qt.Key_Backspace]: "back",
                [Qt.Key_S]: "x", [Qt.Key_A]: "details", [Qt.Key_N]: "nextTab", [Qt.Key_P]: "prevTab",
                [Qt.Key_PageUp]: "prevPage", [Qt.Key_PageDown]: "nextPage", [Qt.Key_Home]: "homeTap"
            };
            if (event.key === Qt.Key_Space || event.key === Qt.Key_K) {
                win.togglePause();
                win.poke();
                event.accepted = true;
            } else if (event.key === Qt.Key_F || event.key === Qt.Key_Q) {
                win.quit();
            } else if (map[event.key]) {
                win.act(map[event.key]);
                event.accepted = true;
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: win.overlay ? Qt.ArrowCursor : Qt.BlankCursor
        onPositionChanged: win.poke()
        onClicked: {
            if (win.overlay)
                win.togglePause();
            win.poke();
        }
        onDoubleClicked: win.quit()
    }

    // ------------------------------------------------------------------ overlay

    component Label: Text {
        color: win.fg
        font.family: "Rubik"
        renderType: Text.CurveRendering
    }

    component Icon: Text {
        property real size: 30
        property bool filled: true

        color: win.fg
        font.family: "Material Symbols Rounded"
        font.pixelSize: size
        font.variableAxes: ({ FILL: filled ? 1 : 0, wght: 500, opsz: 48 })
        renderType: Text.CurveRendering
    }

    component Ring: Rectangle {
        property bool on

        anchors.fill: parent
        anchors.margins: -6
        radius: height / 2
        color: "transparent"
        border.width: 4
        border.color: win.accent
        opacity: on ? 1 : 0
        scale: on ? 1 : 0.92

        Behavior on opacity {
            NumberAnimation {
                duration: 160
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: 260
                easing.type: Easing.OutBack
            }
        }
    }

    function fmt(sec: real): string {
        sec = Math.max(0, Math.floor(sec));
        const h = Math.floor(sec / 3600), m = Math.floor(sec / 60) % 60, x = sec % 60;
        const mm = h > 0 ? String(m).padStart(2, "0") : String(m);
        return (h > 0 ? h + ":" : "") + mm + ":" + String(x).padStart(2, "0");
    }

    Item {
        id: canvas

        width: 1920
        height: 1080
        scale: win.s
        transformOrigin: Item.TopLeft
        x: (win.width - 1920 * win.s) / 2
        y: (win.height - 1080 * win.s) / 2

        // Loading
        Item {
            anchors.centerIn: parent
            width: 120
            height: 120
            visible: win.buffering && !win.error

            Repeater {
                model: 3

                Rectangle {
                    required property int index

                    x: 18 + index * 34
                    y: 50
                    width: 18
                    height: 18
                    radius: 9
                    color: win.fg

                    SequentialAnimation on opacity {
                        loops: Animation.Infinite
                        PauseAnimation {
                            duration: index * 160
                        }
                        NumberAnimation {
                            from: 0.25
                            to: 1
                            duration: 380
                        }
                        NumberAnimation {
                            from: 1
                            to: 0.25
                            duration: 380
                        }
                        PauseAnimation {
                            duration: (2 - index) * 160
                        }
                    }
                }
            }
        }

        // Error
        Column {
            anchors.centerIn: parent
            spacing: 18
            visible: win.error !== ""

            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "error"
                size: 72
                color: win.accent
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: win.error
                font.pixelSize: 40
                font.weight: 600
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 1200
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: /^https?:/.test(String(win.item?.source ?? "")) ? qsTr("Check the link works, and that yt-dlp is installed for sites like YouTube.") : qsTr("The file may have moved or been deleted.")
                font.pixelSize: 22
                opacity: 0.7
            }
        }

        Item {
            anchors.fill: parent
            opacity: win.overlay || win.paused ? 1 : 0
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

            Column {
                x: 96
                y: 56
                spacing: 8

                Label {
                    visible: text !== ""
                    text: win.item?.subtitle ?? ""
                    font.pixelSize: 20
                    opacity: 0.75
                }

                Label {
                    width: 1300
                    elide: Text.ElideRight
                    text: win.item?.title ?? ""
                    font.pixelSize: 44
                    font.weight: 700
                    font.letterSpacing: -0.88
                }
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 96
                y: 64
                spacing: 12

                Rectangle {
                    width: 30
                    height: 30
                    radius: 15
                    color: "transparent"
                    border.width: 2
                    border.color: win.fg
                    opacity: 0.85

                    Label {
                        anchors.centerIn: parent
                        text: "B"
                        font.pixelSize: 13
                        font.weight: 700
                    }
                }

                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Back")
                    font.pixelSize: 19
                    opacity: 0.85
                }
            }
        }

        // Skip intro: stays up while inside the intro, even with the overlay hidden.
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 96
            y: 600
            width: skipText.implicitWidth + 64
            height: 62
            radius: 31
            color: Qt.rgba(0.933, 0.941, 0.973, 0.92)
            opacity: win.showSkip ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                NumberAnimation {
                    duration: 300
                }
            }

            Ring {
                on: win.focusIndex === -1 || (!win.overlay && win.showSkip)
            }

            Label {
                id: skipText

                anchors.centerIn: parent
                text: qsTr("Skip intro")
                color: "#0b0d16"
                font.pixelSize: 21
                font.weight: 600
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: win.skipIntro()
            }
        }

        Column {
            x: 96
            width: 1920 - 192
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 56
            spacing: 26
            opacity: win.overlay || win.paused ? 1 : 0
            visible: opacity > 0 && !win.error

            Behavior on opacity {
                NumberAnimation {
                    duration: 320
                    easing.type: Easing.OutCubic
                }
            }

            // Seek bar
            Row {
                width: parent.width
                spacing: 24

                Label {
                    id: elapsed

                    anchors.verticalCenter: parent.verticalCenter
                    text: win.fmt(win.pos)
                    font.pixelSize: 20
                    font.features: ({ tnum: 1 })
                }

                Item {
                    id: bar

                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - elapsed.width - remaining.width - 48
                    height: 24

                    readonly property real frac: win.duration > 0 ? Math.min(1, win.pos / win.duration) : 0

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: win.focusIndex === 0 ? 12 : 8
                        radius: height / 2
                        color: Qt.rgba(0.933, 0.941, 0.973, 0.25)

                        Behavior on height {
                            NumberAnimation {
                                duration: 160
                            }
                        }

                        Rectangle {
                            width: parent.width * bar.frac
                            height: parent.height
                            radius: parent.radius
                            color: win.accent
                        }
                    }

                    Rectangle {
                        x: bar.width * bar.frac - width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 24
                        height: 24
                        radius: 12
                        color: "white"
                        border.width: win.focusIndex === 0 ? 6 : 0
                        border.color: Qt.alpha(win.accent, 0.45)
                        scale: win.focusIndex === 0 ? 1.25 : 1

                        Behavior on scale {
                            NumberAnimation {
                                duration: 200
                                easing.type: Easing.OutBack
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -12
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (win.duration > 0)
                                mpv.command(["seek", String(Math.max(0, Math.min(1, (mouse.x - 12) / bar.width)) * win.duration), "absolute"]);
                            win.poke();
                        }
                    }
                }

                Label {
                    id: remaining

                    anchors.verticalCenter: parent.verticalCenter
                    text: "−" + win.fmt(win.duration - win.pos)
                    font.pixelSize: 20
                    font.features: ({ tnum: 1 })
                    opacity: 0.75
                }
            }

            // Transport, tracks and Up next
            Item {
                width: parent.width
                height: 100

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 18

                    Repeater {
                        model: [
                            { id: "prev", icon: "skip_previous" },
                            { id: "back10", icon: "replay_10" },
                            { id: "play", icon: "" },
                            { id: "fwd10", icon: "forward_10" },
                            { id: "next", icon: "skip_next" }
                        ]

                        Item {
                            id: tb

                            required property var modelData
                            required property int index
                            readonly property bool big: modelData.id === "play"
                            readonly property bool on: win.focusIndex === index + 1

                            anchors.verticalCenter: parent.verticalCenter
                            width: big ? 96 : 64
                            height: width
                            opacity: win.buttonEnabled(modelData.id) ? 1 : 0.35

                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: tb.big ? win.fg : Qt.rgba(0.933, 0.941, 0.973, tb.on ? 0.22 : 0.12)
                                scale: tb.on ? 1.1 : 1

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: 260
                                        easing.type: Easing.OutBack
                                    }
                                }

                                Ring {
                                    on: tb.on
                                }
                            }

                            Icon {
                                anchors.centerIn: parent
                                text: tb.big ? (win.paused ? "play_arrow" : "pause") : tb.modelData.icon
                                size: tb.big ? 48 : 32
                                color: tb.big ? "#0b0d16" : win.fg
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    win.focusIndex = tb.index + 1;
                                    win.press(tb.modelData.id);
                                    win.poke();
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
                        model: [
                            { id: "subs", text: win.subLabel },
                            { id: "audio", text: win.audioLabel },
                            { id: "speed", text: (win.speed === 1 ? "1" : String(win.speed)) + "×" }
                        ]

                        Rectangle {
                            id: pill

                            required property var modelData
                            required property int index
                            readonly property bool on: win.focusIndex === index + 6

                            anchors.verticalCenter: parent.verticalCenter
                            width: pillText.implicitWidth + 48
                            height: 56
                            radius: 28
                            color: Qt.rgba(0.933, 0.941, 0.973, on ? 0.22 : 0.12)
                            opacity: win.buttonEnabled(modelData.id) ? 1 : 0.4

                            Ring {
                                on: pill.on
                            }

                            Label {
                                id: pillText

                                anchors.centerIn: parent
                                text: pill.modelData.text
                                font.pixelSize: 18
                                font.weight: 500
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    win.focusIndex = pill.index + 6;
                                    win.press(pill.modelData.id);
                                    win.poke();
                                }
                            }
                        }
                    }

                    Rectangle {
                        id: upNext

                        anchors.verticalCenter: parent.verticalCenter
                        visible: win.showUpNext
                        width: upRow.implicitWidth + 32
                        height: 99
                        radius: 24
                        color: Qt.rgba(28 / 255, 30 / 255, 44 / 255, 0.85)

                        Ring {
                            on: win.focusIndex === win.buttons.length + 1
                        }

                        Row {
                            id: upRow

                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 16

                            Rectangle {
                                width: 140
                                height: 79
                                radius: 14
                                clip: true
                                color: "#1a1418"

                                Image {
                                    anchors.fill: parent
                                    source: win.nextItem?.thumb ?? ""
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize.width: 280
                                    asynchronous: true
                                }
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4

                                Label {
                                    text: (qsTr("Up next") + (win.nextItem?.badge ? " · " + win.nextItem.badge : "")).toUpperCase()
                                    font.pixelSize: 14
                                    font.weight: 600
                                    font.letterSpacing: 1.4
                                    opacity: 0.65
                                }

                                Label {
                                    width: Math.min(implicitWidth, 320)
                                    elide: Text.ElideRight
                                    text: win.nextItem?.title ?? ""
                                    font.pixelSize: 20
                                    font.weight: 600
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.press("upnext")
                        }
                    }
                }
            }
        }
    }

    // Black over everything while opening and closing, so the hand-over from and back
    // to TV mode has no cut.
    Rectangle {
        id: curtain

        property bool closing: false
        property bool lifted: false

        function lift(): void {
            curtain.lifted = true;
        }

        anchors.fill: parent
        z: 1000
        color: "black"
        opacity: closing || !lifted ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: curtain.closing ? 280 : 600
                easing.type: curtain.closing ? Easing.InQuad : Easing.OutCubic
            }
        }
    }
}
