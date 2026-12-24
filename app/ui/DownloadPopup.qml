import QtQuick
import Quickshell.Io
import qs.services
import qs.components

// Download from an online source, all on one panel that opens out of the Download button:
// the resolution (each with its size), what to get (the whole show, what you haven't
// watched, a season) and the episodes themselves, each with its length and size; below,
// the total, the room left on the disk and Download. A movie only has the resolutions.
// What's already downloaded is shown but can't be ticked.
ButtonMenuPage {
    id: root

    property var show: null
    readonly property bool movie: show?.kind === "movie"

    // ------------------------------------------------------------------ what there is

    readonly property var all: root.movie ? [] : Media.episodes(root.show)
    function notYet(list: var): var {
        return list.filter(e => e.remote && !e.path && !SourcePlugins.downloads[e.id]);
    }
    readonly property var pickable: root.notYet(root.all)
    readonly property var seasons: root.show?.seasons ?? []
    function watched(e: var): bool {
        return !!History.get(e.id)?.watched;
    }

    // What the source's stream offers ([{ label, url }]); null while it's asked.
    property var qualities: null
    readonly property string lastRes: {
        const _ = PlayerPrefs.data;
        return String(PlayerPrefs.all()["dl:" + (root.show?.plugin ?? "")] ?? "");
    }
    // The resolution picked ("" the source's own pick).
    property string res: ""
    readonly property var resList: root.qualities === null ? [] : [""].concat(root.qualities.map(q => q.label))

    // Ticked episode ids.
    property var picked: ({})
    readonly property var pickedList: root.pickable.filter(e => root.picked[e.id])

    // ------------------------------------------------------------------ sizes

    function sizeOf(v: var, r: string): real {
        const s = SourcePlugins.sizesOf(v);
        return s ? (s[r] ?? s[""] ?? 0) : 0;
    }
    // The typical episode at a resolution, from the ones already measured.
    function typical(r: string): var {
        const list = root.movie ? [root.show] : root.all;
        let n = 0, b = 0, t = 0, tn = 0;
        for (const e of list) {
            const s = root.sizeOf(e, r);
            if (s) {
                n++;
                b += s;
            }
            const l = SourcePlugins.runtimeOf(e);
            if (l) {
                tn++;
                t += l;
            }
        }
        return { bytes: n ? b / n : 0, runtime: tn ? t / tn : 0 };
    }
    // { bytes, guess }: measured, or guessed from the others (by length where known).
    function estimate(v: var, r: string): var {
        const s = root.sizeOf(v, r);
        if (s)
            return { bytes: s, guess: false };
        const t = root.typical(r);
        const l = SourcePlugins.runtimeOf(v);
        return { bytes: t.bytes && l && t.runtime ? t.bytes * l / t.runtime : t.bytes, guess: true };
    }
    function total(list: var, r: string): var {
        let b = 0, guess = false, unknown = false;
        for (const v of list) {
            const e = root.estimate(v, r);
            b += e.bytes;
            guess = guess || e.guess;
            unknown = unknown || !e.bytes;
        }
        return { bytes: b, guess: guess, unknown: unknown };
    }
    function sizeText(t: var): string {
        if (!t.bytes)
            return SourcePlugins.probing[root.show?.id ?? ""] ? qsTr("measuring…") : qsTr("size unknown");
        return (t.guess || t.unknown ? "≈ " : "") + Downloads.size(t.bytes);
    }
    readonly property var batch: root.movie ? root.total(root.show ? [root.show] : [], root.res) : root.total(root.pickedList, root.res)

    // Room left where it goes.
    property real free: -1

    Process {
        running: root.show !== null
        command: ["sh", "-c", "d=\"$1\"; while [ ! -e \"$d\" ]; do d=$(dirname \"$d\"); done; df -B1 --output=avail \"$d\" | tail -n1", "sh", SourcePlugins.saveDir(root.movie ? "movie" : "show", root.show?.plugin ?? "")]
        stdout: StdioCollector {
            onStreamFinished: root.free = Number(text.trim()) || -1
        }
    }
    readonly property bool tooBig: root.free >= 0 && root.batch.bytes > root.free

    // ------------------------------------------------------------------ the lists

    // The season whose episodes are shown.
    property int season: {
        const up = Media.nextUp(root.show);
        return Math.max(0, root.seasons.findIndex(s => s.number === (up?.season ?? -1)));
    }
    readonly property var seasonEps: root.movie ? [] : root.seasons.length > 1 ? root.all.filter(e => e.season === root.seasons[root.season]?.number) : root.all

    function state(list: var): string {
        const n = list.filter(e => root.picked[e.id]).length;
        return !n ? "none" : n === list.length ? "all" : "some";
    }
    function boxIcon(st: string): string {
        return st === "all" ? "check_box" : st === "some" ? "indeterminate_check_box" : "check_box_outline_blank";
    }
    function count(n: int): string {
        return n === 1 ? qsTr("1 episode") : qsTr("%1 episodes").arg(n);
    }

    readonly property var resRows: {
        if (root.qualities === null)
            return [{ id: "wait", icon: "hourglass_empty", label: qsTr("Checking…"), sub: "", off: true }];
        return root.resList.map(r => {
            const each = root.typical(r).bytes;
            const t = root.movie ? root.total([root.show], r) : { bytes: each, guess: false };
            return {
                id: r,
                icon: r === root.res ? "radio_button_checked" : "radio_button_unchecked",
                on: r === root.res,
                label: r || (root.resList.length === 1 ? qsTr("As the source has it") : qsTr("Auto")),
                sub: (!root.movie && each ? qsTr("%1 an episode").arg(root.sizeText(t)) : root.sizeText(t)) + (r === root.lastRes && root.resList.length > 1 ? qsTr(" · last time") : "")
            };
        });
    }

    readonly property var pickRows: {
        if (root.movie)
            return [];
        // From the one you're up to on (where Resume goes).
        const up = Media.nextUp(root.show);
        const from = up ? root.all.findIndex(e => e.id === up.id) : -1;
        const unseen = from >= 0 ? root.notYet(root.all.slice(from)) : [];
        const rows = [
            { id: "all", list: root.pickable, label: qsTr("Whole show"), sub: root.pickable.length ? qsTr("%1 to get · %2").arg(root.pickable.length).arg(root.sizeText(root.total(root.pickable, root.res))) : qsTr("All downloaded"), off: !root.pickable.length },
            { id: "fromHere", list: unseen, label: up ? qsTr("From %1 on").arg(Media.epLabel(up)) : qsTr("From your next episode"), sub: unseen.length ? qsTr("%1 to get · %2").arg(unseen.length).arg(root.sizeText(root.total(unseen, root.res))) : qsTr("All downloaded"), off: !unseen.length }
        ];
        if (root.seasons.length > 1)
            for (let i = 0; i < root.seasons.length; i++) {
                const s = root.seasons[i];
                const left = root.notYet(root.all.filter(e => e.season === s.number));
                const n = left.filter(e => root.picked[e.id]).length;
                rows.push({ id: "s" + i, season: i, list: left, label: s.name || qsTr("Season %1").arg(s.number), sub: !left.length ? qsTr("All downloaded") : n ? qsTr("%1 of %2 ticked").arg(n).arg(left.length) : qsTr("%1 to get").arg(left.length), off: !left.length });
            }
        return rows.map(r => Object.assign(r, { icon: r.off ? "download_done" : root.boxIcon(root.state(r.list)), on: !r.off && root.state(r.list) !== "none" }));
    }

    readonly property var epRows: root.seasonEps.map(e => {
        const d = SourcePlugins.downloads[e.id];
        const len = Media.len(SourcePlugins.runtimeOf(e));
        const ticked = !!root.picked[e.id];
        return {
            id: e.id,
            ep: e,
            icon: e.path ? "download_done" : d ? "downloading" : ticked ? "check_box" : "check_box_outline_blank",
            on: ticked,
            tag: qsTr("E%1").arg(e.number),
            label: e.title || Media.epLabel(e),
            sub: [root.watched(e) ? qsTr("Watched") : "", len].filter(x => x).join(" · "),
            right: e.path ? qsTr("Downloaded") : d ? qsTr("Downloading") : root.sizeText(root.estimate(e, root.res)),
            off: !!(e.path || d)
        };
    })

    // ------------------------------------------------------------------ focus

    // 0 resolutions, 1 what to get, 2 episodes, 3 Download.
    property int col: root.movie ? 0 : 1
    property int resIdx: 0
    property int pickIdx: 0
    property int epIdx: 0
    readonly property var cols: root.movie ? [0, 3] : [0, 1, 2, 3]

    function rowsOf(c: int): var {
        return c === 0 ? root.resRows : c === 1 ? root.pickRows : c === 2 ? root.epRows : [];
    }
    function idxOf(c: int): int {
        return c === 0 ? root.resIdx : c === 1 ? root.pickIdx : root.epIdx;
    }
    function setIdx(c: int, i: int): void {
        if (c === 0)
            root.resIdx = i;
        else if (c === 1) {
            root.pickIdx = i;
            // Moving onto a season shows its episodes.
            const r = root.pickRows[i];
            if (r?.season !== undefined && r.season !== root.season) {
                root.season = r.season;
                root.epIdx = 0;
            }
        } else
            root.epIdx = i;
    }

    function tick(list: var, on: bool): void {
        const p = Object.assign({}, root.picked);
        for (const e of list) {
            if (on)
                p[e.id] = true;
            else
                delete p[e.id];
        }
        root.picked = p;
    }

    function choose(c: int, i: int): void {
        if (c === 3)
            return root.start();
        const r = root.rowsOf(c)[i];
        if (!r || r.off)
            return;
        if (c === 0)
            root.res = r.id;
        else if (c === 1)
            root.tick(r.list, root.state(r.list) !== "all");
        else
            root.tick([r.ep], !root.picked[r.id]);
    }

    function start(): void {
        if (root.movie ? !root.show : !root.pickedList.length)
            return;
        PlayerPrefs.setAll({ ["dl:" + root.show.plugin]: root.res });
        SourcePlugins.download(root.show, root.movie ? null : root.pickedList, root.res);
        root.closed();
    }

    function key(event: var): bool {
        if (!root.movie && event.key === Qt.Key_A && (event.modifiers & Qt.ControlModifier)) {
            root.tick(root.pickable, root.state(root.pickable) !== "all");
            return true;
        }
        return false;
    }

    function nav(a: string): bool {
        const at = root.cols.indexOf(root.col);
        const n = root.rowsOf(root.col).length;
        switch (a) {
        case "up":
            if (root.col === 3)
                root.col = root.cols[at - 1];
            else
                root.setIdx(root.col, Math.max(0, root.idxOf(root.col) - 1));
            return true;
        case "down":
            if (root.col !== 3 && root.idxOf(root.col) < n - 1)
                root.setIdx(root.col, root.idxOf(root.col) + 1);
            else
                root.col = 3;
            return true;
        case "left":
            if (at > 0)
                root.col = root.cols[at - 1];
            return true;
        case "right":
            if (at < root.cols.length - 1)
                root.col = root.cols[at + 1];
            return true;
        case "accept":
            root.choose(root.col, root.idxOf(root.col));
            return true;
        case "x":
            root.start();
            return true;
        case "details":
            // Y: every episode in view ticked (or unticked).
            if (!root.movie) {
                const l = root.notYet(root.seasonEps);
                root.tick(l, root.state(l) !== "all");
            }
            return true;
        case "back":
            root.closed();
            return true;
        }
        return false;
    }

    mark: "download"
    endW: root.movie ? 620 : 1560
    endH: root.fixedH + root.rowsShown * root.pitch
    // (At least three rows: the resolutions come in only after it's open.)
    wantH: root.fixedH + Math.max(root.resRows.length, root.pickRows.length, root.epRows.length, 3) * root.pitch

    Component.onCompleted: {
        SourcePlugins.probe(root.show);
        // The episodes start at the one you're up to.
        const up = Media.nextUp(root.show);
        root.epIdx = Math.max(0, root.seasonEps.findIndex(e => e.id === up?.id));
        // Ask the source once what it offers, from the movie or the first episode to get.
        const first = root.movie ? root.show : root.pickable[0];
        if (!first?.remote) {
            root.qualities = [];
            return;
        }
        SourcePlugins.stream((first.part ? Media.find(first.part) : root.show).plugin, root.movie ? "movie" : "episode", first.remote, s => root.qualities = s?.qualities ?? [], first.id);
    }
    // The last resolution used, if it's still there.
    onQualitiesChanged: {
        if (!root.qualities)
            return;
        root.res = root.resList.includes(root.lastRes) ? root.lastRes : "";
        root.resIdx = Math.max(0, root.resList.indexOf(root.res));
    }

    readonly property real pad: 22
    // Rows: whole ones only; the lists scroll a row at a time.
    readonly property real pitch: 64
    readonly property real headH: 40
    readonly property real footH: 84
    readonly property real fixedH: 2 * root.pad + root.headH + root.footH + 10
    readonly property int fit: Math.max(1, Math.floor((root.room - root.fixedH) / root.pitch))
    readonly property int rowsShown: Math.min(root.fit, Math.max(root.resRows.length, root.pickRows.length, root.epRows.length, 1))

    Item {
        id: panel

        anchors.fill: parent

        Item {
            id: body

            anchors.fill: parent
            anchors.margins: root.pad

            Row {
                width: parent.width
                height: root.headH + root.rowsShown * root.pitch
                spacing: 20

                PickList {
                    column: 0
                    width: root.movie ? parent.width : 330
                    title: qsTr("Resolution")
                    rows: root.resRows
                    at: root.resIdx
                }

                PickList {
                    visible: !root.movie
                    column: 1
                    width: 360
                    title: qsTr("Get")
                    rows: root.pickRows
                    at: root.pickIdx
                }

                PickList {
                    visible: !root.movie
                    column: 2
                    width: parent.width - 330 - 360 - 2 * parent.spacing
                    title: root.seasons.length > 1 ? qsTr("%1 · %2").arg(root.seasons[root.season]?.name || qsTr("Season %1").arg(root.seasons[root.season]?.number ?? 1)).arg(root.count(root.seasonEps.length)) : qsTr("Episodes · %1").arg(root.seasonEps.length)
                    rows: root.epRows
                    at: root.epIdx
                    episodes: true
                }
            }

            // The total, the room left, and Download.
            Item {
                anchors.bottom: parent.bottom
                width: parent.width
                height: root.footH

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Qt.alpha(root.ink, 0.12)
                }

                Column {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 4
                    width: parent.width - goBtn.width - tips.width - 60
                    spacing: 4

                    TText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: root.movie ? qsTr("%1 · %2").arg(root.show?.title ?? "").arg(root.sizeText(root.batch)) : root.pickedList.length ? qsTr("%1 · %2").arg(root.count(root.pickedList.length)).arg(root.sizeText(root.batch)) : qsTr("Tick what to download")
                        font.pixelSize: 21
                        font.weight: 700
                        color: root.ink
                    }

                    TText {
                        width: parent.width
                        elide: Text.ElideRight
                        visible: root.free >= 0
                        text: root.tooBig ? qsTr("Not enough room: %1 free").arg(Downloads.size(root.free)) : qsTr("%1 free on the disk").arg(Downloads.size(root.free))
                        font.pixelSize: 16
                        font.weight: root.tooBig ? 600 : 400
                        color: root.tooBig ? Colours.palette.m3error : Qt.alpha(root.ink, 0.62)
                    }
                }

                Hints {
                    id: tips

                    anchors.right: goBtn.left
                    anchors.rightMargin: 24
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 4
                    showHome: false
                    hints: (root.movie ? [] : [{ button: "accept", label: qsTr("Tick") }, { button: "details", label: qsTr("Tick all here") }]).concat([{ button: "back", label: qsTr("Cancel") }])
                }

                Rectangle {
                    id: goBtn

                    readonly property bool ready: root.movie || root.pickedList.length > 0
                    readonly property bool on: root.col === 3

                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 4
                    width: goRow.implicitWidth + 44
                    height: 58
                    radius: 29
                    color: ready ? Colours.palette.m3primary : Qt.alpha(root.ink, 0.1)
                    opacity: ready ? 1 : 0.6

                    Behavior on color {
                        CAnim {}
                    }

                    FocusRing {
                        anchors.fill: parent
                        radius: parent.radius
                        shown: goBtn.on
                    }

                    Row {
                        id: goRow

                        anchors.centerIn: parent
                        spacing: 10

                        ButtonGlyph {
                            anchors.verticalCenter: parent.verticalCenter
                            button: "x"
                            size: 26
                            filled: true
                            tint: goBtn.ready ? Colours.palette.m3onPrimary : root.ink
                            onTint: goBtn.ready ? Colours.palette.m3primary : "#0b0d16"
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.movie || !root.pickedList.length ? qsTr("Download") : qsTr("Download %1").arg(root.pickedList.length)
                            font.pixelSize: 20
                            font.weight: 700
                            color: goBtn.ready ? Colours.palette.m3onPrimary : root.ink
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: goBtn.ready ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onEntered: if (TvConfig.data.hoverFocus) root.col = 3
                        onClicked: root.start()
                    }
                }
            }
        }
    }

    // A column: its heading, then whole rows that scroll a row at a time to keep the
    // focused one in view.
    component PickList: Item {
        id: pl

        property int column
        property string title
        property var rows: []
        property int at: 0
        property bool episodes: false
        readonly property bool active: root.col === column
        // The first row in view.
        property int first: 0

        function keep(): void {
            pl.first = Math.max(0, Math.min(pl.first, pl.at, Math.max(0, pl.rows.length - root.rowsShown)), pl.at - root.rowsShown + 1);
        }
        onAtChanged: keep()
        onRowsChanged: keep()
        // Opened: the focused row second from the top (where it can be).
        Component.onCompleted: Qt.callLater(() => pl.first = Math.max(0, Math.min(pl.at - 1, pl.rows.length - root.rowsShown)))

        height: parent.height

        TText {
            x: 14
            width: parent.width - 28
            height: root.headH
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: pl.title
            font.pixelSize: 16
            font.weight: 700
            font.letterSpacing: 0.6
            color: Qt.alpha(root.ink, pl.active ? 0.9 : 0.55)

            Behavior on color {
                CAnim {}
            }
        }

        ListView {
            id: lv

            y: root.headH
            width: parent.width
            height: root.rowsShown * root.pitch
            clip: true
            interactive: false
            spacing: 6
            model: pl.rows.length
            // Room inside the clip for the focus ring round the first and last rows.
            topMargin: 4
            bottomMargin: 4
            leftMargin: 4
            rightMargin: 4
            contentX: -leftMargin
            contentY: pl.first * root.pitch - topMargin

            Behavior on contentY {
                Anim {
                    type: Anim.FastSpatial
                }
            }

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    root.col = pl.column;
                    root.setIdx(pl.column, Math.max(0, Math.min(pl.rows.length - 1, pl.at + (event.angleDelta.y > 0 ? -1 : 1))));
                }
            }

            delegate: Rectangle {
                id: row

                required property int index
                readonly property var d: pl.rows[index] ?? ({})
                readonly property bool focused: pl.active && pl.at === index
                // The season whose episodes are on the right stays marked.
                readonly property bool marked: !pl.active && pl.column === 1 && d.season !== undefined && d.season === root.season

                width: lv.width - lv.leftMargin - lv.rightMargin
                height: root.pitch - 6
                radius: 20
                color: row.focused ? Qt.alpha(root.ink, 0.12) : row.marked ? Qt.alpha(root.ink, 0.06) : "transparent"
                opacity: (d.off ? 0.45 : 1) * Math.max(0, Math.min(1, (root.shown - 0.5 - Math.max(0, Math.min(row.index - pl.first, 5)) * 0.04) / 0.3))

                Behavior on color {
                    CAnim {}
                }

                FocusRing {
                    anchors.fill: parent
                    radius: parent.radius
                    shown: row.focused
                }

                Symbol {
                    id: icon

                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.d.icon ?? ""
                    size: 26
                    fill: row.d.on ? 1 : 0
                    color: row.d.on ? Colours.palette.m3primary : Qt.alpha(root.ink, 0.75)
                }

                // An episode's number.
                TText {
                    id: tag

                    anchors.left: icon.right
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    visible: pl.episodes
                    width: visible ? 46 : 0
                    text: row.d.tag ?? ""
                    font.pixelSize: 16
                    font.weight: 700
                    font.features: ({ tnum: 1 })
                    color: Qt.alpha(root.ink, 0.6)
                }

                Column {
                    anchors.left: pl.episodes ? tag.right : icon.right
                    anchors.leftMargin: pl.episodes ? 4 : 14
                    anchors.right: right.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    TText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: row.d.label ?? ""
                        font.pixelSize: 19
                        font.weight: 600
                        color: root.ink
                    }

                    TText {
                        width: parent.width
                        visible: text !== ""
                        elide: Text.ElideRight
                        text: row.d.sub ?? ""
                        font.pixelSize: 14
                        color: Qt.alpha(root.ink, 0.62)
                    }
                }

                // An episode's size (or that it's already here).
                TText {
                    id: right

                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.d.right ?? ""
                    font.pixelSize: 16
                    font.weight: 600
                    font.features: ({ tnum: 1 })
                    color: Qt.alpha(root.ink, 0.7)
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: row.d.off ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onEntered: if (TvConfig.data.hoverFocus) {
                        root.col = pl.column;
                        root.setIdx(pl.column, row.index);
                    }
                    onClicked: {
                        root.col = pl.column;
                        root.setIdx(pl.column, row.index);
                        root.choose(pl.column, row.index);
                    }
                }
            }
        }
    }
}
