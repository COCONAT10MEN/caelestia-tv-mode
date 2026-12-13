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
                { id: "season", icon: "video_library", label: qsTr("A season"), sub: qsTr("%1 seasons").arg(root.show?.seasons?.length ?? 0) },
                { id: "episodes", icon: "checklist", label: qsTr("Pick episodes"), sub: qsTr("Tick the ones you want") }
            ].filter(r => r.id !== "season" || (root.show?.seasons?.length ?? 0) > 1); // (one season: that's the whole show)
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
            return { id: e.id, ep: e, icon: e.path ? "download_done" : d ? "downloading" : root.picked[e.id] ? "check_box" : "check_box_outline_blank", label: e.title || Media.epLabel(e), tag: Media.epLabel(e), sub: e.path ? qsTr("Downloaded") : d ? qsTr("Downloading") : "", off: !!(e.path || d) };
        }));
    }

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 240
    hints: []

    Component.onCompleted: {
        if (root.btn)
            root.btn.bare = true;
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
        root.first = 0;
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

    // A click outside cancels (nothing is dimmed: the button keeps its exact look).
    MouseArea {
        anchors.fill: parent
        onClicked: root.closed()
    }

    // What's under the menu on the page steps back meanwhile, so the menu reads.
    Binding {
        target: TvState
        property: "buttonMenu"
        value: root.shown
    }

    // The Download button stays as it is (its own label and focus ring) and opens into a
    // panel below it, in its own see-through fill (ButtonMenuShape).
    readonly property var src: root.morphFrom ?? { x: 960 - 110, y: 300, width: 220, height: 64, radius: 32 }
    readonly property Item btn: root.morphFrom ? (Morph.marks["download"] ?? null) : null
    readonly property color face: root.btn?.fill ?? Qt.alpha(Colours.palette.m3onSurface, 0.14)
    readonly property color ink: root.btn?.primary ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface

    readonly property real pad: 14
    readonly property real endW: Math.max(root.src.width, 660)
    readonly property real endX: Math.max(48, Math.min(1920 - 48 - root.endW, root.src.x + root.src.width / 2 - root.endW / 2))
    // The panel's top: past the gap under the button row (twice the curve).
    readonly property real panelTop: root.src.y + root.src.height + shape.curve
    readonly property real below: 1080 - 40 - root.panelTop
    // Only whole rows show: the list is as tall as the rows that fit, and scrolls a row at a time.
    readonly property real pitch: 76
    readonly property int fit: Math.max(1, Math.floor((root.below - body.fixedH + 4) / root.pitch))
    readonly property int shownRows: Math.min(root.rows.length, root.fit)
    // The first row in view.
    property int first: 0
    onIndexChanged: root.first = Math.max(Math.min(root.first, root.index), root.index - root.shownRows + 1)
    property real endH: body.fixedH + root.shownRows * root.pitch - 4

    Behavior on endH {
        Anim {
            type: Anim.DefaultSpatial
        }
    }

    function lerp(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }

    Component.onDestruction: {
        if (root.btn)
            root.btn.bare = false;
        TvState.buttonMenu = 0;
    }

    ButtonMenuShape {
        id: shape

        anchors.fill: parent
        btn: Qt.rect(root.src.x, root.src.y, root.src.width, root.src.height)
        fill: root.face
        t: root.shown
        endX: root.endX
        endW: root.endW
        endH: root.endH

        // Clicks on the menu stay in it.
        MouseArea {
            x: shape.panelX
            y: shape.panelY
            width: shape.panelW
            height: shape.panelH
        }
    }

    // A new step fades in while the panel takes its new size.
    property real stepIn: 1

    onStepChanged: stepFade.restart()

    NumberAnimation {
        id: stepFade

        target: root
        property: "stepIn"
        from: 0
        to: 1
        duration: 260
        easing.type: Easing.OutCubic
    }

    // What's in the panel, kept inside the panel as it is right now (it grows or shrinks
    // to a new step's size after the step has changed).
    Item {
        id: clipper

        x: shape.panelX
        y: shape.panelY
        width: shape.panelW
        height: shape.panelH
        clip: true

        // At its full size, fading in as the panel gets there.
        Column {
            id: body

            // Everything but the rows: padding, the step's title, the tips.
            readonly property real fixedH: 2 * root.pad + (head.visible ? head.height + spacing : 0) + spacing + tips.height + 10

            x: root.endX + root.pad - clipper.x
            y: root.panelTop + root.pad - clipper.y
            width: root.endW - 2 * root.pad
            spacing: 8
            opacity: root.stepIn * Math.max(0, Math.min(1, (root.shown - 0.55) / 0.45))

            // On a step past the first: back, and what this step asks.
            Item {
                id: head

                visible: root.step !== "what" && !root.movie
                width: parent.width
                height: 52

                Rectangle {
                    id: backBtn

                    x: 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: 44
                    height: 44
                    radius: 22
                    color: backArea.containsMouse ? Qt.alpha(root.ink, 0.1) : "transparent"

                    Symbol {
                        anchors.centerIn: parent
                        text: "arrow_back"
                        size: 26
                        color: root.ink
                    }

                    MouseArea {
                        id: backArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.nav("back")
                    }
                }

                TText {
                    anchors.left: backBtn.right
                    anchors.leftMargin: 12
                    anchors.right: count.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: root.step === "res" ? qsTr("Which resolution?") : root.step === "season" ? qsTr("Which season?") : qsTr("Which episodes?")
                    font.pixelSize: 23
                    font.weight: 700
                    color: root.ink
                }

                TText {
                    id: count

                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.step === "episodes"
                    text: root.pickedCount ? qsTr("%1 picked").arg(root.pickedCount) : ""
                    font.pixelSize: 18
                    font.weight: 600
                    color: Colours.palette.m3primary
                }
            }

            ListView {
                id: list

                width: parent.width
                // (From the room the panel has, not contentHeight: at 0 high it would never make any.)
                height: root.shownRows * root.pitch - 4 + topMargin + bottomMargin
                clip: true
                spacing: 4
                // Room inside the clip for the focus ring round the first and last rows.
                topMargin: 5
                bottomMargin: 5
                leftMargin: 5
                rightMargin: 5
                contentX: -leftMargin
                // A count, not the rows: a change updates them in place instead of rebuilding
                // the list, which jumped back to the top.
                model: root.rows.length

                interactive: false
                contentY: root.first * root.pitch - topMargin

                Behavior on contentY {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                // The wheel moves the pick, a row at a time, so a row is never left half in view.
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => root.nav(event.angleDelta.y > 0 ? "up" : "down")
                }

                delegate: Rectangle {
                    id: row

                    readonly property var modelData: root.rows[index] ?? ({})
                    required property int index
                    readonly property bool on: root.index === index
                    readonly property bool ticked: root.step === "episodes" && (root.picked[modelData.id] ?? false)

                    width: list.width - list.leftMargin - list.rightMargin
                    height: 72
                    radius: 22
                    color: on ? Qt.alpha(root.ink, 0.1) : "transparent"
                    // The first few one after the other as the panel opens.
                    opacity: (modelData.off ? 0.45 : 1) * Math.max(0, Math.min(1, (root.shown - 0.5 - Math.max(0, Math.min(row.index - root.first, 5)) * 0.04) / 0.3))

                    Behavior on color {
                        CAnim {}
                    }

                    FocusRing {
                        anchors.fill: parent
                        radius: parent.radius
                        shown: row.on
                    }

                    Symbol {
                        id: icon

                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.ticked ? "check_circle" : row.modelData.ep && !row.modelData.off ? "radio_button_unchecked" : row.modelData.icon ?? ""
                        size: 28
                        fill: row.ticked ? 1 : 0
                        color: row.ticked ? Colours.palette.m3primary : Qt.alpha(root.ink, 0.75)
                    }

                    Column {
                        anchors.left: icon.right
                        anchors.leftMargin: 16
                        anchors.right: tag.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        TText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: row.modelData.label ?? ""
                            font.pixelSize: 21
                            font.weight: 600
                            color: root.ink
                        }

                        TText {
                            width: parent.width
                            visible: text !== ""
                            elide: Text.ElideRight
                            text: row.modelData.sub ?? ""
                            font.pixelSize: 16
                            color: Qt.alpha(root.ink, 0.62)
                        }
                    }

                    // An episode's number, on the right.
                    TText {
                        id: tag

                        anchors.right: parent.right
                        anchors.rightMargin: 20
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.tag ?? ""
                        font.pixelSize: 16
                        font.weight: 600
                        color: Qt.alpha(root.ink, 0.55)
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
                id: tips

                anchors.right: parent.right
                anchors.rightMargin: 8
                showHome: false
                hints: (root.step === "episodes" ? [{ button: "accept", label: qsTr("Tick") }, { button: "details", label: root.allPicked ? qsTr("Untick all") : qsTr("Tick all") }].concat(root.pickedCount ? [{ button: "x", label: qsTr("Download %1").arg(root.pickedCount) }] : []) : [{ button: "accept", label: qsTr("Choose") }]).concat([{ button: "back", label: root.step === "what" || root.movie ? qsTr("Cancel") : qsTr("Back") }])
            }
        }
    }
}
