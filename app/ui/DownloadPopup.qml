import QtQuick
import qs.services
import qs.components

// Download on a show from an online source: the whole show, one season, or episodes
// you tick. What's already downloaded (or on its way) is left out.
TvPage {
    id: root

    readonly property bool overlay: true
    property var show: null
    // "what" | "season" | "episodes"
    property string step: "what"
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
        return root.all.map(e => {
            const d = SourcePlugins.downloads[e.id];
            return { id: e.id, ep: e, icon: e.path ? "download_done" : d ? "downloading" : root.picked[e.id] ? "check_box" : "check_box_outline_blank", label: Media.epLabel(e) + (e.title ? "  " + e.title : ""), sub: e.path ? qsTr("Downloaded") : d ? qsTr("Downloading") : "", off: !!(e.path || d) };
        });
    }

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 240
    hints: []

    Component.onCompleted: root.shown = 1
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 240 : 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    function go(step: string): void {
        root.step = step;
        root.index = 0;
        list.positionViewAtBeginning();
    }

    function get(list: var): void {
        if (list.length)
            SourcePlugins.download(root.show, list);
        root.closed();
    }

    function choose(i: int): void {
        const r = root.rows[i];
        if (!r || r.off)
            return;
        if (r.id === "all")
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
        case "back":
            if (root.step === "what")
                root.closed();
            else
                root.go("what");
            return true;
        case "left":
        case "right":
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.55 * root.shown)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: 1000
        height: body.implicitHeight + 104
        radius: 40
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1))
        opacity: root.shown
        scale: 0.94 + 0.06 * root.shown

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: body

            x: 56
            y: 52
            width: parent.width - 112
            spacing: 26

            TText {
                width: parent.width
                elide: Text.ElideRight
                text: root.step === "season" ? qsTr("Which season?") : root.step === "episodes" ? (root.pickedCount ? qsTr("%1 picked").arg(root.pickedCount) : qsTr("Which episodes?")) : qsTr("Download %1").arg(root.show?.title ?? "")
                font.pixelSize: 34
                font.weight: 700
            }

            ListView {
                id: list

                width: parent.width
                // (From the rows, not contentHeight: at 0 high it would never make any.)
                height: Math.min(root.rows.length * 84 - 8, 600)
                clip: true
                spacing: 8
                model: root.rows
                currentIndex: root.index
                highlightMoveDuration: 200
                preferredHighlightBegin: 160
                preferredHighlightEnd: height - 160
                highlightRangeMode: ListView.ApplyRange
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool on: root.index === index

                    width: list.width
                    height: 76
                    radius: 22
                    color: on ? Qt.alpha(Colours.palette.m3primary, 0.16) : "transparent"
                    opacity: modelData.off ? 0.5 : 1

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
                showHome: false
                hints: (root.step === "episodes" ? [{ button: "accept", label: qsTr("Tick") }].concat(root.pickedCount ? [{ button: "x", label: qsTr("Download %1").arg(root.pickedCount) }] : []) : [{ button: "accept", label: qsTr("Choose") }]).concat([{ button: "back", label: root.step === "what" ? qsTr("Cancel") : qsTr("Back") }])
            }
        }
    }
}
