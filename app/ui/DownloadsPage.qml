import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.components

// Everything downloading, laid out like Steam's Downloads, in a pop-up like Settings:
// what's downloading now (big, with its size, speed and time left), what's up next
// (TV mode's queue in order, and Steam's queued or paused games), and what finished
// before, with where it went. All of it by controller:
//   downloading: A pauses it (again: it goes on), X stops it (press twice)
//   up next:     A makes it next, X removes it (a failed one: A tries again)
//   Steam:       A pauses / resumes it or makes it next, X removes it (press twice while
//                it downloads). Not linked yet: A restarts Steam once to link it (press
//                twice). Control off in Settings: A opens Steam's own Downloads.
//   completed:   A removes it from the list, Y deletes its file, X clears the list (both
//                press twice)
TvPage {
    id: root

    readonly property bool overlay: true
    // A big panel: the screen under it (header, bar) fades rather than being cut by its edges.
    readonly property bool coversScreen: true
    readonly property bool isDownloads: true
    property real shown: 0
    property int index: 0
    // A press that needs a second one ("stop:<key>", "clear", "remove:<appid>", "restart").
    property string confirm: ""

    // Section headers and rows, in one list: [{ kind: head|empty|item, section, it }]
    readonly property var rows: {
        const r = [];
        const add = (section, title, list) => {
            if (!list.length && section !== "active")
                return;
            r.push({ kind: "head", section: section, text: title, count: list.length });
            if (!list.length)
                r.push({ kind: "empty", section: section });
            for (const it of list)
                r.push({ kind: "item", section: section, it: it });
        };
        add("active", qsTr("Downloading"), Downloads.active);
        add("waiting", qsTr("Up next"), Downloads.waiting);
        add("done", qsTr("Completed"), Downloads.history.map((h, i) => Object.assign({}, h, { at: i })));
        return r;
    }
    readonly property var current: root.rows[root.index] ?? null
    readonly property var it: root.current?.kind === "item" ? root.current.it : null
    readonly property real speed: Downloads.active.reduce((a, x) => a + (x.speed ?? 0), 0)

    function selectable(i: int): bool {
        return root.rows[i]?.kind === "item";
    }

    function step(from: int, d: int): int {
        for (let i = from; i >= 0 && i < root.rows.length; i += d)
            if (root.selectable(i))
                return i;
        return -1;
    }

    // Keep the focus on a row (or the nearest one) as rows come and go.
    // The one you're on takes the focus along when it moves (paused, made next, done).
    onRowsChanged: {
        const same = root.held ? root.rows.findIndex(r => root.idOf(r) === root.held) : -1;
        if (same >= 0) {
            root.index = same;
        } else if (!root.selectable(root.index)) {
            const i = root.step(Math.min(root.index, root.rows.length - 1), -1);
            root.index = i >= 0 ? i : Math.max(0, root.step(0, 1));
        }
        root.held = root.idOf(root.current);
    }
    property string held: ""
    function idOf(r: var): string {
        return r?.it ? String(r.it.key ?? r.it.time ?? r.it.appid ?? "") : "";
    }
    onIndexChanged: {
        root.confirm = "";
        root.held = root.idOf(root.rows[root.index]);
    }
    onConfirmChanged: if (root.confirm !== "") Sounds.play("warn")

    readonly property var src: root.morphFrom ?? { x: 960 - 200, y: 540 - 40, width: 400, height: 80, radius: 40 }
    readonly property var dest: ({ x: (1920 - 1560) / 2, y: 70, width: 1560, height: 940 })

    function lerp(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 320
    hints: {
        const it = root.it;
        const h = [];
        if (root.current?.section === "done")
            h.push({ button: "accept", label: it?.path ? qsTr("Off the list") : qsTr("Remove") }, ...(it?.path ? [{ button: "details", label: root.confirm === "file:" + it.path ? qsTr("Press again to delete") : qsTr("Delete the video") }] : []), { button: "x", label: root.confirm === "clear" ? qsTr("Press again to clear") : qsTr("Clear list") });
        else if (it?.type === "steam" && !TvConfig.data.steamControl)
            h.push({ button: "accept", label: qsTr("Open in Steam") });
        else if (it?.type === "steam" && !Downloads.steamLinked)
            h.push({ button: "accept", label: root.confirm === "restart" ? qsTr("Press again to restart Steam") : qsTr("Restart Steam to control it") });
        else if (it?.type === "steam")
            h.push({ button: "accept", label: it.state === "downloading" ? qsTr("Pause") : it.state === "paused" ? qsTr("Resume") : qsTr("Download next") },
                   { button: "x", label: root.confirm === "remove:" + it.appid ? qsTr("Press again to remove") : qsTr("Remove") });
        else if (it?.state === "paused")
            h.push({ button: "accept", label: qsTr("Go on") }, { button: "x", label: qsTr("Remove") });
        else if (it?.state === "downloading")
            h.push(...(it.pausable ? [{ button: "accept", label: qsTr("Pause") }] : []), { button: "x", label: root.confirm === "stop:" + it.key ? qsTr("Press again to stop") : qsTr("Stop") });
        else if (it?.state === "queued")
            h.push({ button: "accept", label: qsTr("Download next") }, { button: "x", label: qsTr("Remove") });
        else if (it?.state === "failed")
            h.push({ button: "accept", label: qsTr("Try again") }, { button: "x", label: qsTr("Remove") });
        return h.concat([{ button: "back", label: qsTr("Close") }]);
    }

    Component.onCompleted: {
        root.index = Math.max(0, root.step(0, 1));
        root.shown = 1;
        Downloads.watching = true;
        Downloads.refresh();
    }
    Component.onDestruction: Downloads.watching = false
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 320 : 560
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    function ago(t: real): string {
        const s = Math.max(0, (Date.now() - t) / 1000);
        if (s < 3600)
            return qsTr("%1 min ago").arg(Math.max(1, Math.floor(s / 60)));
        if (s < 86400)
            return qsTr("%1 h ago").arg(Math.floor(s / 3600));
        if (s < 86400 * 7)
            return qsTr("%1 d ago").arg(Math.floor(s / 86400));
        return Qt.formatDate(new Date(t), "d MMM yyyy");
    }

    function art(u: string): string {
        return u ? (u.startsWith("/") ? "file://" + u : u) : "";
    }

    function progress(it: var): real {
        if (!it || it.state === undefined)
            return 0;
        if (it.type === "steam")
            return it.total > 0 ? it.done / it.total : 0;
        return it.progress ?? 0;
    }

    // "1.2 GB of 3.4 GB · 12 MB/s · 4 min left"
    function sizes(it: var): string {
        if (!it)
            return "";
        if (it.type === "steam" && it.state === "queued")
            return it.total > 0 ? qsTr("%1 to download").arg(Downloads.size(it.total - it.done)) : qsTr("Waiting in Steam");
        if (it.state === "queued")
            return qsTr("Waiting its turn");
        if (it.state === "failed")
            return it.error?.title ?? qsTr("Couldn't download");
        const parts = [];
        if (it.done > 0)
            parts.push(it.total > 0 ? qsTr("%1 of %2").arg(Downloads.size(it.done)).arg(Downloads.size(it.total)) : Downloads.size(it.done));
        else if (it.state !== "paused")
            parts.push(qsTr("Starting…"));
        if (it.state === "paused")
            return parts.concat([qsTr("Paused")]).join(" · ");
        if (it.speed > 0)
            parts.push(qsTr("%1/s").arg(Downloads.size(it.speed)));
        const left = Downloads.left(it.done, it.total, it.speed);
        if (left)
            parts.push(left);
        return parts.join(" · ");
    }

    function subline(it: var, done: bool): string {
        if (done) {
            const what = it.type === "steam" ? (it.kind === "install" ? qsTr("Steam · Installed") : qsTr("Steam · Updated")) : (it.source || qsTr("TV mode"));
            return [what, it.size > 0 ? Downloads.size(it.size) : "", root.ago(it.time)].filter(x => x).join(" · ");
        }
        if (it.type === "steam")
            return qsTr("Steam") + " · " + (it.kind === "install" ? qsTr("Installing") : qsTr("Update"));
        return [it.label, it.source].filter(x => x).join(" · ");
    }

    function activate(): void {
        const it = root.it;
        if (!it)
            return;
        if (root.current.section === "done")
            Downloads.forget(it.at);
        else if (it.type === "steam")
            root.steamAct(it);
        else if (it.state === "downloading")
            SourcePlugins.pause(it.key);
        else if (it.state === "paused")
            SourcePlugins.resume(it.key);
        else if (it.state === "queued")
            SourcePlugins.moveToTop(it.key);
        else if (it.state === "failed")
            SourcePlugins.retry(it.key);
    }

    // A on a Steam game: pause / resume / make it next, through Steam itself.
    function steamAct(it: var): void {
        if (!TvConfig.data.steamControl) {
            Launcher.openSteam({ id: "steam:" + it.appid, appid: it.appid }, "downloads");
        } else if (!Downloads.steamLinked) {
            if (root.confirm !== "restart") {
                root.confirm = "restart";
                return;
            }
            root.confirm = "";
            Downloads.steamCtl(["enable"], () => Downloads.steamCtl(["restart"], null));
        } else if (it.state === "downloading") {
            Downloads.steamPause = "you";
            Downloads.steamCtl(["pause"], j => root.steamDone(j, it));
        } else {
            if (Downloads.steamPause === "you")
                Downloads.steamPause = "";
            // "first" also lets Steam go: while TV mode's own download runs, hold it again,
            // so it's next rather than at the same time.
            Downloads.steamCtl(["first", String(it.appid)], j => {
                root.steamDone(j, it);
                if (Downloads.steamPause === "tv")
                    Downloads.steamCtl(["pause"], null);
                else
                    Downloads.balance();
            });
        }
    }

    // Steam's answer: read the queue again, or open Steam's own page if Steam has
    // changed how its downloads work.
    function steamDone(j: var, it: var): void {
        if (j.ok)
            Downloads.refresh();
        else if (j.error && j.error !== "notConnected")
            Launcher.openSteam({ id: "steam:" + it.appid, appid: it.appid }, "downloads");
    }

    function remove(): void {
        const it = root.it;
        if (root.current?.section === "done") {
            if (root.confirm === "clear") {
                root.confirm = "";
                Downloads.clearHistory();
            } else {
                root.confirm = "clear";
            }
            return;
        }
        if (it?.type === "steam") {
            if (!TvConfig.data.steamControl || !Downloads.steamLinked)
                return;
            if (it.state === "downloading" && root.confirm !== "remove:" + it.appid) {
                root.confirm = "remove:" + it.appid;
                return;
            }
            root.confirm = "";
            Downloads.steamCtl(["remove", String(it.appid)], j => root.steamDone(j, it));
            return;
        }
        if (it?.type !== "own")
            return;
        if (it.state !== "downloading") {
            SourcePlugins.cancelOne(it.key);
        } else if (root.confirm === "stop:" + it.key) {
            root.confirm = "";
            SourcePlugins.cancelOne(it.key);
        } else {
            root.confirm = "stop:" + it.key;
        }
    }

    function nav(a: string): bool {
        switch (a) {
        case "up": {
            const i = root.step(root.index - 1, -1);
            if (i >= 0)
                root.index = i;
            else
                list.positionViewAtBeginning();
            return true;
        }
        case "down": {
            const i = root.step(root.index + 1, 1);
            if (i >= 0)
                root.index = i;
            return true;
        }
        case "accept":
            root.activate();
            return true;
        case "x":
            root.remove();
            return true;
        case "details":
            if (root.current?.section === "done" && root.it?.path) {
                if (root.confirm === "file:" + root.it.path) {
                    root.confirm = "";
                    Downloads.deleteFile(root.it.at);
                } else {
                    root.confirm = "file:" + root.it.path;
                }
            }
            return true;
        case "left":
        case "right":
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45 * root.shown)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    Rectangle {
        id: panel

        x: root.lerp(root.src.x, root.dest.x, root.shown)
        y: root.lerp(root.src.y, root.dest.y, root.shown)
        width: root.lerp(root.src.width, root.dest.width, root.shown)
        height: root.lerp(root.src.height, root.dest.height, root.shown)
        radius: root.lerp(root.src.radius ?? 36, 44, root.shown)
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1))
        clip: true

        MouseArea {
            anchors.fill: parent
        }

        Item {
            width: root.dest.width
            height: root.dest.height
            opacity: Math.max(0, root.shown * 1.8 - 0.8)

            TText {
                id: heading

                x: 68
                y: 40
                text: qsTr("Downloads")
                font.pixelSize: 44
                font.weight: 700
            }

            // The whole picture at a glance, as Steam's header.
            TText {
                x: 68
                y: heading.y + heading.height + 2
                width: root.dest.width - 2 * 68 - hintsTop.width - 20
                elide: Text.ElideRight
                text: {
                    const n = Downloads.waiting.length;
                    const parts = [];
                    if (root.speed > 0)
                        parts.push(qsTr("Downloading at %1/s").arg(Downloads.size(root.speed)));
                    else if (Downloads.active[0]?.state === "paused")
                        parts.push(qsTr("Paused"));
                    else if (Downloads.active.length)
                        parts.push(qsTr("Downloading"));
                    else
                        parts.push(qsTr("Nothing downloading"));
                    if (n)
                        parts.push(n === 1 ? qsTr("1 up next") : qsTr("%1 up next").arg(n));
                    if (Downloads.used > 0)
                        parts.push(qsTr("%1 on this PC").arg(Downloads.size(Downloads.used)));
                    if (!TvConfig.data.moviesFolder || !TvConfig.data.showsFolder)
                        parts.push(qsTr("Saved to %1").arg(SourcePlugins.downloadsDir.replace(Quickshell.env("HOME"), "~")));
                    else
                        parts.push(qsTr("Saved to your Movies and TV shows folders"));
                    return parts.join(" · ");
                }
                font.pixelSize: 19
                color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
            }

            Hints {
                id: hintsTop

                anchors.right: parent.right
                anchors.rightMargin: 52
                y: 56
                showHome: false
                hints: root.hints
            }

            ScrollFade {
                view: list
                base: panel.color
                atTop: true
            }

            ScrollFade {
                view: list
                base: panel.color
            }

            ListView {
                id: list

                x: 56
                y: 150
                width: root.dest.width - 112
                height: root.dest.height - y - 24
                clip: true
                interactive: false
                topMargin: 6
                bottomMargin: 40
                spacing: 10
                // A count, not the rows: a change updates them in place (progress ticks
                // all the time) instead of rebuilding the list back at the top.
                model: root.rows.length
                currentIndex: root.index
                highlight: Item {}
                highlightFollowsCurrentItem: true
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: 120
                preferredHighlightEnd: height - 140
                highlightMoveDuration: 280

                Connections {
                    target: root

                    function onRowsChanged(): void {
                        const y = list.contentY;
                        Qt.callLater(() => list.contentY = Math.max(list.originY - list.topMargin, Math.min(y, list.originY + list.contentHeight - list.height + list.bottomMargin)));
                    }
                }

                delegate: Item {
                    id: row

                    required property int index
                    readonly property var modelData: root.rows[index] ?? ({})
                    readonly property var it: modelData.it ?? null
                    readonly property bool on: root.index === index
                    // The first one downloading: big, as Steam's.
                    readonly property bool hero: modelData.kind === "item" && modelData.section === "active" && index === 1
                    readonly property bool done: modelData.section === "done"
                    // Text over the hero's picture is always light.
                    readonly property color ink: hero ? "#ffffff" : Colours.palette.m3onSurface

                    width: list.width
                    height: modelData.kind === "head" ? 58 : modelData.kind === "empty" ? 120 : hero ? 360 : 124

                    // A section's name and how many.
                    Row {
                        visible: row.modelData.kind === "head"
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 10
                        x: 12
                        spacing: 12

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.text ?? ""
                            font.pixelSize: 24
                            font.weight: 700
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: (row.modelData.count ?? 0) > 0
                            text: row.modelData.count ?? ""
                            font.pixelSize: 19
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.55)
                        }
                    }

                    // Nothing downloading now.
                    Rectangle {
                        visible: row.modelData.kind === "empty"
                        anchors.fill: parent
                        radius: 26
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.04)

                        Row {
                            anchors.centerIn: parent
                            spacing: 14

                            Symbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "download_done"
                                size: 34
                                color: Qt.alpha(Colours.palette.m3onSurface, 0.45)
                            }

                            TText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("Nothing downloading right now. Download a show or movie from its page.")
                                font.pixelSize: 20
                                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                            }
                        }
                    }

                    // (Inside the row, with room around the card: the list's clip doesn't cut it.)
                    FocusRing {
                        anchors.fill: card
                        radius: card.radius
                        gap: 2
                        shown: row.on && row.modelData.kind === "item" && Input.mode !== "mouse"
                    }

                    ClippingRectangle {
                        id: card

                        visible: row.modelData.kind === "item"
                        anchors.fill: parent
                        anchors.margins: 6
                        radius: row.hero ? 30 : 24
                        color: row.hero ? "#15121a" : row.on ? Qt.alpha(Colours.palette.m3primary, 0.14) : Qt.alpha(row.ink, 0.035)

                        // The one downloading now: its picture fills the card and the details
                        // sit on it, darkened from the left and the bottom (as Steam's).
                        Image {
                            anchors.fill: parent
                            visible: row.hero
                            source: row.hero && row.it ? root.art(row.it.backdrop || row.it.cover || "") : ""
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: 1600
                            asynchronous: true
                            opacity: status === Image.Ready ? 1 : 0

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: 300
                                }
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            visible: row.hero
                            gradient: Gradient {
                                orientation: Gradient.Horizontal

                                GradientStop {
                                    position: 0
                                    color: Qt.rgba(0, 0, 0, 0.85)
                                }
                                GradientStop {
                                    position: 0.6
                                    color: Qt.rgba(0, 0, 0, 0.4)
                                }
                                GradientStop {
                                    position: 1
                                    color: Qt.rgba(0, 0, 0, 0.1)
                                }
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            visible: row.hero
                            gradient: Gradient {
                                GradientStop {
                                    position: 0.45
                                    color: "transparent"
                                }
                                GradientStop {
                                    position: 1
                                    color: Qt.rgba(0, 0, 0, 0.65)
                                }
                            }
                        }

                        // A thumbnail (the hero's picture is its background).
                        ClippingRectangle {
                            id: pic

                            visible: !row.hero
                            x: 14
                            y: 14
                            width: row.hero ? 0 : 150
                            height: parent.height - 2 * y
                            radius: 14
                            color: "#1a1418"

                            Image {
                                anchors.fill: parent
                                source: row.it ? root.art(row.it.backdrop || row.it.cover || "") : ""
                                fillMode: Image.PreserveAspectCrop
                                sourceSize.width: row.hero ? 640 : 220
                                asynchronous: true
                                opacity: status === Image.Ready ? 1 : 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: 220
                                    }
                                }
                            }

                            Symbol {
                                anchors.centerIn: parent
                                visible: !(row.it?.backdrop || row.it?.cover)
                                text: row.it?.type === "steam" ? "sports_esports" : "movie"
                                size: row.hero ? 64 : 34
                                color: Qt.alpha(row.ink, 0.35)
                            }
                        }

                        Column {
                            x: row.hero ? 48 : pic.x + pic.width + 22
                            width: row.hero ? Math.min(900, parent.width - 96) : parent.width - x - side.width - 48
                            y: row.hero ? parent.height - height - 40 : (parent.height - height) / 2
                            spacing: row.hero ? 10 : 4

                            TText {
                                visible: row.hero
                                text: row.it?.state === "paused" ? qsTr("PAUSED") : qsTr("DOWNLOADING NOW")
                                font.pixelSize: 15
                                font.weight: 700
                                font.letterSpacing: 1.6
                                color: Colours.palette.m3primary
                            }

                            TText {
                                width: parent.width
                                elide: Text.ElideRight
                                text: row.it?.title ?? ""
                                font.pixelSize: row.hero ? 46 : 23
                                font.weight: 700
                                color: row.ink
                            }

                            TText {
                                width: parent.width
                                elide: Text.ElideRight
                                text: row.it ? root.subline(row.it, row.done) : ""
                                font.pixelSize: row.hero ? 21 : 17
                                color: Qt.alpha(row.ink, 0.7)
                            }

                            // Where a finished one went.
                            TText {
                                visible: row.done && !!row.it?.path
                                width: parent.width
                                elide: Text.ElideMiddle
                                text: (row.it?.path ?? "").replace(Quickshell.env("HOME"), "~")
                                font.pixelSize: 15
                                color: Qt.alpha(row.ink, 0.5)
                            }

                            Item {
                                visible: row.hero
                                width: 1
                                height: 8
                            }

                            // Progress, sizes, speed and time left (not for one still waiting).
                            Rectangle {
                                visible: !row.done && (row.it?.state === "downloading" || row.it?.state === "paused" || root.progress(row.it) > 0)
                                width: parent.width
                                height: row.hero ? 12 : 6
                                radius: height / 2
                                color: Qt.alpha(row.ink, 0.12)

                                Rectangle {
                                    width: root.progress(row.it) > 0 ? Math.max(parent.height, parent.width * Math.min(1, root.progress(row.it))) : 0
                                    height: parent.height
                                    radius: parent.radius
                                    color: row.it?.state === "failed" ? Colours.palette.m3error : row.it?.state === "downloading" ? Colours.palette.m3primary : Qt.alpha(row.ink, 0.4)

                                    Behavior on width {
                                        NumberAnimation {
                                            duration: 600
                                            easing.type: Easing.OutCubic
                                        }
                                    }
                                }
                            }

                            Item {
                                visible: !row.done
                                width: parent.width
                                height: sizeText.implicitHeight

                                TText {
                                    id: sizeText

                                    width: parent.width - pct.implicitWidth - 20
                                    elide: Text.ElideRight
                                    text: root.sizes(row.it)
                                    font.pixelSize: row.hero ? 21 : 16
                                    color: row.it?.state === "failed" ? Colours.palette.m3error : Qt.alpha(row.ink, 0.75)
                                }

                                TText {
                                    id: pct

                                    anchors.right: parent.right
                                    visible: root.progress(row.it) > 0
                                    text: Math.floor(root.progress(row.it) * 100) + "%"
                                    font.pixelSize: row.hero ? 24 : 16
                                    font.weight: 700
                                    color: row.ink
                                }
                            }
                        }

                        // A small row's state, on its right.
                        Rectangle {
                            id: side

                            visible: !row.hero
                            anchors.right: parent.right
                            anchors.rightMargin: 24
                            anchors.verticalCenter: parent.verticalCenter
                            width: sideRow.implicitWidth + 28
                            height: 40
                            radius: 20
                            color: row.it?.state === "failed" ? Colours.palette.m3errorContainer : Qt.alpha(row.ink, 0.07)

                            Row {
                                id: sideRow

                                anchors.centerIn: parent
                                spacing: 8

                                Symbol {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: row.done ? "download_done" : row.it?.state === "failed" ? "error" : row.it?.state === "paused" ? "pause" : row.it?.state === "downloading" ? "downloading" : "schedule"
                                    size: 20
                                    color: row.it?.state === "failed" ? Colours.palette.m3onErrorContainer : Colours.palette.m3onSurface
                                }

                                TText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: row.done ? qsTr("Done") : row.it?.state === "failed" ? qsTr("Failed") : row.it?.state === "paused" ? qsTr("Paused") : row.it?.state === "downloading" ? qsTr("Downloading") : qsTr("Queued")
                                    font.pixelSize: 16
                                    font.weight: 600
                                    color: row.it?.state === "failed" ? Colours.palette.m3onErrorContainer : Colours.palette.m3onSurface
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: if (TvConfig.data.hoverFocus) root.index = row.index
                            onClicked: {
                                root.index = row.index;
                                root.activate();
                            }
                        }
                    }
                }
            }
        }
    }
}
