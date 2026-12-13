import QtQuick
import qs.services
import qs.components

// Download from an online source: on a show the whole show, one season, or episodes you
// tick (Y or Ctrl+A ticks them all); then, if the source has more than one, which
// resolution. A movie only asks that. What's already downloaded is left out.
TvPage {
    id: root

    readonly property bool overlay: true
    property var show: null
    readonly property bool movie: show?.kind === "movie"
    // "what" | "season" | "episodes" | "res"
    property string step: movie ? "res" : "what"
    // The step "res" goes back to, and what it downloads (episodes; null for the movie).
    property string before: "what"
    property var pending: null
    // What the source's stream offers ([{ label, url }]); null while it's asked.
    property var qualities: null
    readonly property string lastRes: {
        const _ = PlayerPrefs.data;
        return String(PlayerPrefs.all()["dl:" + (root.show?.plugin ?? "")] ?? "");
    }
    property int index: 0
    // Ticked episode ids.
    property var picked: ({})
    property real shown: 0

    readonly property var all: Media.episodes(root.show)
    function notYet(list: var): var {
        return list.filter(e => !e.path && !SourcePlugins.downloads[e.id]);
    }
    function seasonEps(s: var): var {
        return root.all.filter(e => e.season === s.number);
    }
    readonly property int pickedCount: Object.keys(root.picked).length
    readonly property var pickable: root.notYet(root.all)
    readonly property bool allPicked: root.pickable.length > 0 && root.pickable.every(e => root.picked[e.id])

    // Everything not downloaded yet, or nothing if that's already so.
    function toggleAll(): void {
        const p = {};
        if (!root.allPicked)
            for (const e of root.pickable)
                p[e.id] = true;
        root.picked = p;
    }

    function key(event: var): bool {
        if (root.step === "episodes" && event.key === Qt.Key_A && (event.modifiers & Qt.ControlModifier)) {
            root.toggleAll();
            return true;
        }
        return false;
    }

    readonly property var rows: {
        if (root.step === "what") {
            const n = root.notYet(root.all).length;
            return [
                { id: "all", icon: "download", label: qsTr("The whole show"), sub: n === 1 ? qsTr("1 episode") : qsTr("%1 episodes").arg(n) },
                { id: "season", icon: "video_library", label: qsTr("A season"), sub: (root.show?.seasons?.length ?? 0) === 1 ? qsTr("1 season") : qsTr("%1 seasons").arg(root.show?.seasons?.length ?? 0) },
                { id: "episodes", icon: "checklist", label: qsTr("Pick episodes"), sub: qsTr("Tick the ones you want") }
            ];
        }
        if (root.step === "season")
            return (root.show?.seasons ?? []).map(s => {
                const eps = root.seasonEps(s);
                const n = root.notYet(eps).length;
                return { id: "s" + s.number, season: s, icon: n ? "folder" : "download_done", label: s.name || qsTr("Season %1").arg(s.number), sub: n ? (n === eps.length ? (n === 1 ? qsTr("1 episode") : qsTr("%1 episodes").arg(n)) : qsTr("%1 of %2 left to download").arg(n).arg(eps.length)) : qsTr("All downloaded"), off: !n };
            });
        if (root.step === "res") {
            if (root.qualities === null)
                return [{ id: "wait", icon: "hourglass_empty", label: qsTr("Checking which resolutions there are…"), sub: "", off: true }];
            return [""].concat(root.qualities.map(q => q.label)).map(l => ({ id: "q:" + l, icon: "high_quality", label: l || qsTr("Auto"), sub: l === root.lastRes ? qsTr("Last time") : l ? "" : qsTr("The source picks") }));
        }
        const some = root.pickedCount > 0 && !root.allPicked;
        return [{ id: "allEps", icon: root.allPicked ? "check_box" : some ? "indeterminate_check_box" : "check_box_outline_blank", label: root.allPicked ? qsTr("Untick all") : qsTr("Tick all"), sub: root.pickable.length === 1 ? qsTr("1 not downloaded") : qsTr("%1 not downloaded").arg(root.pickable.length), off: !root.pickable.length }].concat(root.all.map(e => {
            const d = SourcePlugins.downloads[e.id];
            return { id: e.id, ep: e, icon: e.path ? "download_done" : d ? "downloading" : root.picked[e.id] ? "check_box" : "check_box_outline_blank", label: Media.epLabel(e) + (e.title ? "  " + e.title : ""), sub: e.path ? qsTr("Downloaded") : d ? qsTr("Downloading") : "", off: !!(e.path || d) };
        }));
    }

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 240
    hints: []

    Component.onCompleted: {
        if (root.btn)
            root.btn.opacity = 0;
        root.shown = 1;
        // Ask the source once what it offers, from the movie or the first episode to get.
        const first = root.movie ? root.show : root.notYet(root.all)[0];
        if (!first?.remote) {
            root.qualities = [];
            return;
        }
        SourcePlugins.stream(root.show.plugin, root.movie ? "movie" : "episode", first.remote, s => root.qualities = s?.qualities ?? [], first.id);
    }
    // Nothing to choose from: straight on with what was picked.
    onQualitiesChanged: {
        if (root.step !== "res" || !root.qualities)
            return;
        if (!root.qualities.length)
            root.start("");
        else
            root.index = Math.max(0, root.rows.findIndex(r => r.id === "q:" + root.lastRes));
    }
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 240 : 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    function go(step: string): void {
        if (step === "res")
            root.before = root.step;
        root.step = step;
        root.index = step === "res" && root.qualities ? Math.max(0, root.rows.findIndex(r => r.id === "q:" + root.lastRes)) : 0;
        Qt.callLater(() => list.positionViewAtBeginning()); // (after the list keeps its place)
    }

    // What to download: then its resolution, if there's a choice.
    function get(list: var): void {
        if (!list.length)
            return root.closed();
        root.pending = list;
        if (root.qualities && !root.qualities.length)
            root.start("");
        else
            root.go("res");
    }

    function start(q: string): void {
        if (root.movie || root.pending?.length) {
            PlayerPrefs.setAll({ ["dl:" + root.show.plugin]: q });
            SourcePlugins.download(root.show, root.movie ? null : root.pending, q);
        }
        root.closed();
    }

    function choose(i: int): void {
        const r = root.rows[i];
        if (!r || r.off)
            return;
        if (r.id.startsWith("q:"))
            root.start(r.id.slice(2));
        else if (r.id === "allEps")
            root.toggleAll();
        else if (r.id === "all")
            root.get(root.notYet(root.all));
        else if (r.id === "season" || r.id === "episodes")
            root.go(r.id);
        else if (r.season)
            root.get(root.notYet(root.seasonEps(r.season)));
        else if (r.ep) {
            const p = Object.assign({}, root.picked);
            if (p[r.id])
                delete p[r.id];
            else
                p[r.id] = true;
            root.picked = p;
        }
    }

    function nav(a: string): bool {
        switch (a) {
        case "up":
            root.index = Math.max(0, root.index - 1);
            return true;
        case "down":
            root.index = Math.min(root.rows.length - 1, root.index + 1);
            return true;
        case "accept":
            root.choose(root.index);
            return true;
        case "x":
            if (root.step === "episodes" && root.pickedCount)
                root.get(root.all.filter(e => root.picked[e.id]));
            return true;
        case "details":
            if (root.step === "episodes")
                root.toggleAll();
            return true;
        case "back":
            if (root.step === "what" || root.movie)
                root.closed();
            else
                root.go(root.step === "res" ? root.before : "what");
            return true;
        case "left":
        case "right":
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 0.3 * root.shown

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    // The Download button itself grows into the menu, as Play grows into the accounts:
    // same pill, same colour, "Download" where it was, and the part it grows holds the
    // choices. Down and to the right; up or to the left when there's no room.
    readonly property var src: root.morphFrom ?? { x: 960 - 110, y: 300, width: 220, height: 64, radius: 32 }
    readonly property Item btn: root.morphFrom ? (Morph.marks["download"] ?? null) : null
    readonly property real endW: Math.max(root.src.width, 880)
    readonly property real endH: root.src.height + body.implicitHeight + 34
    readonly property bool leftward: root.src.x + root.endW > 1920 - 48
    readonly property bool upward: root.src.y + root.endH > 1080 - 40
    readonly property color face: root.btn?.primary ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.14)
    readonly property color panel: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1))

    function lerp(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }

    // The pill stands in for the button while it's open (hidden in onCompleted above).
    Component.onDestruction: if (root.btn) root.btn.opacity = 1

    Rectangle {
        id: frame

        readonly property real w: root.lerp(root.src.width, root.endW, root.shown)
        readonly property real h: root.lerp(root.src.height, root.endH, root.shown)

        x: root.leftward ? root.src.x + root.src.width - w : root.src.x
        y: root.upward ? root.src.y + root.src.height - h : root.src.y
        width: w
        height: h
        radius: root.src.height / 2
        // The button's see-through grey at first, solid within the first quarter so the
        // buttons it grows over don't show through.
        readonly property real solid: Math.min(1, root.shown * 4)
        color: Qt.rgba(root.lerp(root.face.r, root.panel.r, solid), root.lerp(root.face.g, root.panel.g, solid), root.lerp(root.face.b, root.panel.b, solid), root.lerp(root.face.a, 1, solid))
        clip: true

        MouseArea {
            anchors.fill: parent
        }

        // The button's own label, where it was.
        Row {
            x: root.leftward ? frame.width - root.src.width + 19 : 19
            y: root.upward ? frame.height - root.src.height : 0
            height: root.src.height
            spacing: 14

            Symbol {
                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                text: root.btn?.icon ?? "download"
                size: 21 * 1.3
                fill: 1
                color: root.btn?.primary ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
            }

            TText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.btn?.text ?? qsTr("Download")
                font.pixelSize: 21
                font.weight: 500
                color: root.btn?.primary ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
            }
        }

        Column {
            id: body

            x: root.leftward ? frame.width - root.endW + 28 : 28
            y: root.upward ? frame.height - root.endH + 8 : root.src.height + 6
            width: root.endW - 56
            spacing: 18

            TText {
                width: parent.width
                visible: root.step !== "what"
                opacity: Math.max(0, root.shown * 2 - 1)
                elide: Text.ElideRight
                text: root.step === "res" ? qsTr("Which resolution?") : root.step === "season" ? qsTr("Which season?") : root.step === "episodes" ? (root.pickedCount ? qsTr("%1 picked").arg(root.pickedCount) : qsTr("Which episodes?")) : qsTr("Download %1").arg(root.show?.title ?? "")
                font.pixelSize: 30
                font.weight: 700
            }

            ListView {
                id: list

                width: parent.width
                // (From the rows, not contentHeight: at 0 high it would never make any.)
                height: Math.min(root.rows.length * 84 - 8, 600)
                clip: true
                spacing: 8
                // A count, not the rows: a change updates them in place instead of rebuilding
                // the list, which jumped back to the top.
                model: root.rows.length

                // Rows added or gone: stay where you were.
                Connections {
                    target: root

                    function onRowsChanged(): void {
                        const y = list.contentY;
                        Qt.callLater(() => list.contentY = Math.max(list.originY, Math.min(y, list.originY + list.contentHeight - list.height)));
                    }
                }
                currentIndex: root.index
                highlightMoveDuration: 200
                preferredHighlightBegin: 160
                preferredHighlightEnd: height - 160
                highlightRangeMode: ListView.ApplyRange
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: row

                    readonly property var modelData: root.rows[index] ?? ({})
                    required property int index
                    readonly property bool on: root.index === index

                    width: list.width
                    height: 76
                    radius: 22
                    color: on ? Qt.alpha(Colours.palette.m3primary, 0.16) : "transparent"
                    // One after the other, as the pill grows past them.
                    opacity: (modelData.off ? 0.5 : 1) * Math.max(0, Math.min(1, (root.shown - 0.25 - index * 0.12) / 0.4))

                    FocusRing {
                        anchors.fill: parent
                        anchors.margins: 3
                        radius: parent.radius - 3
                        shown: row.on
                    }

                    Symbol {
                        x: 24
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.icon
                        size: 30
                        color: Colours.palette.m3primary
                    }

                    TText {
                        x: 76
                        width: parent.width - x - sub.implicitWidth - 48
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: row.modelData.label
                        font.pixelSize: 23
                        font.weight: row.on ? 700 : 500
                    }

                    TText {
                        id: sub

                        anchors.right: parent.right
                        anchors.rightMargin: 24
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.sub
                        font.pixelSize: 19
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: if (TvConfig.data.hoverFocus) root.index = row.index
                        onClicked: {
                            root.index = row.index;
                            root.choose(row.index);
                        }
                    }
                }
            }

            Hints {
                anchors.right: parent.right
                opacity: Math.max(0, root.shown * 2 - 1)
                showHome: false
                hints: (root.step === "episodes" ? [{ button: "accept", label: qsTr("Tick") }, { button: "details", label: root.allPicked ? qsTr("Untick all") : qsTr("Tick all") }].concat(root.pickedCount ? [{ button: "x", label: qsTr("Download %1").arg(root.pickedCount) }] : []) : [{ button: "accept", label: qsTr("Choose") }]).concat([{ button: "back", label: root.step === "what" || root.movie ? qsTr("Cancel") : qsTr("Back") }])
            }
        }
    }
}
