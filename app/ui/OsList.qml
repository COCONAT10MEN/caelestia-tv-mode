import QtQuick
import qs.services
import qs.components

// A list of rows to pick from, as in Settings, for Caelestia TV OS's setup, install and
// system pages. Rows:
//   { id, label, sub, kind, icon, lead, value, on, danger, off }
//   kind: "action" (default), "toggle", "choice" (left/right too) or "info"
//   lead an icon in front · icon the one at the end · off can't be picked now
Item {
    id: root

    property var rows: []
    property int index: 0
    // Has the focus.
    property bool active: true
    property real rowHeight: 84
    // Taller rows, larger words.
    readonly property real k: Math.max(1, rowHeight / 78)
    // What's behind it, for the fades at its ends.
    property color base: Colours.palette.m3surfaceContainerLowest
    readonly property var current: rows[index] ?? null
    readonly property real contentHeight: rows.length * rowHeight

    signal picked(var row)
    // Left or right on a "choice".
    signal stepped(var row, int step)

    implicitHeight: contentHeight + 24

    function selectable(r: var): bool {
        return !!r && r.kind !== "info" && !r.off;
    }

    function focusRow(id: string): void {
        const i = root.rows.findIndex(r => r.id === id);
        if (i >= 0)
            root.index = i;
    }

    function pick(i: int): void {
        const r = root.rows[i];
        if (!root.selectable(r))
            return;
        root.index = i;
        root.picked(r);
    }

    function move(dir: int): bool {
        for (let k = root.index + dir; k >= 0 && k < root.rows.length; k += dir)
            if (root.selectable(root.rows[k])) {
                root.index = k;
                return true;
            }
        // Nothing to pick that way: rows that only say something scroll by.
        if (!root.rows.some(r => root.selectable(r)) && root.rows[root.index + dir])
            root.index += dir;
        return false;
    }

    function nav(a: string): bool {
        switch (a) {
        case "up":
            return root.move(-1);
        case "down":
            return root.move(1);
        case "prevPage":
        case "nextPage":
            for (let n = 0; n < 6; n++)
                root.move(a === "nextPage" ? 1 : -1);
            return true;
        case "left":
        case "right":
            if (root.current?.kind === "choice")
                root.stepped(root.current, a === "right" ? 1 : -1);
            else if (root.current?.kind === "toggle" && root.current.on !== (a === "right"))
                root.pick(root.index);
            else
                return false;
            return true;
        case "accept":
            root.pick(root.index);
            return true;
        }
        return false;
    }

    // The focus stays on its row when rows come and go (a Wi-Fi list, devices found).
    property string focusId: ""
    onIndexChanged: root.focusId = root.rows[root.index]?.id ?? ""
    onRowsChanged: {
        const i = root.focusId ? root.rows.findIndex(r => r.id === root.focusId) : -1;
        if (i >= 0)
            root.index = i;
        else if (root.index >= root.rows.length)
            root.index = Math.max(0, root.rows.length - 1);
        if (!root.selectable(root.rows[root.index])) {
            const first = root.rows.findIndex(r => root.selectable(r));
            root.index = Math.max(0, first);
        }
        root.focusId = root.rows[root.index]?.id ?? "";
    }

    ScrollFade {
        view: list
        base: root.base
        atTop: true
    }

    ScrollFade {
        view: list
        base: root.base
    }

    ListView {
        id: list

        anchors.fill: parent
        clip: contentHeight > height
        interactive: false
        topMargin: 12
        bottomMargin: 12
        // (A count: a change updates the rows in place.)
        model: root.rows.length
        currentIndex: root.index
        highlight: Item {}
        highlightFollowsCurrentItem: true
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: Math.min(120, height / 3)
        preferredHighlightEnd: height - Math.min(120, height / 3)
        highlightMoveDuration: 220

        delegate: Item {
            id: row

            required property int index
            readonly property var r: root.rows[index] ?? ({})
            readonly property string kind: r.kind ?? "action"
            readonly property bool on: root.active && root.index === index && root.selectable(r)

            width: list.width
            height: root.rowHeight

            Rectangle {
                anchors.fill: parent
                anchors.topMargin: 3
                anchors.bottomMargin: 3
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                radius: 24
                opacity: row.r.off ? 0.5 : 1
                color: row.on ? Qt.alpha(Colours.palette.m3primary, 0.16) : Qt.alpha(Colours.palette.m3surfaceContainerHighest, 0.45)

                Behavior on color {
                    CAnim {}
                }

                FocusRing {
                    anchors.fill: parent
                    radius: 28
                    shown: row.on
                }

                Symbol {
                    id: lead

                    visible: !!row.r.lead
                    x: 26
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.r.lead ?? ""
                    size: 32
                    fill: row.r.leadFill === false ? 0 : 1
                    color: row.r.danger ? Colours.palette.m3error : Colours.palette.m3primary
                }

                Column {
                    x: row.r.lead ? 80 : 26
                    anchors.verticalCenter: parent.verticalCenter
                    width: end.x - x - 20
                    spacing: 3

                    TText {
                        width: parent.width
                        // (Not to the right by itself for Arabic: the icons stay where they are.)
                        horizontalAlignment: Text.AlignLeft
                        text: row.r.label ?? ""
                        font.pixelSize: Math.round(21 * root.k)
                        font.weight: 500
                        color: row.r.danger ? Colours.palette.m3error : Colours.palette.m3onSurface
                    }

                    TText {
                        width: parent.width
                        visible: text !== ""
                        horizontalAlignment: Text.AlignLeft
                        text: row.r.sub ?? ""
                        font.pixelSize: Math.round(16 * root.k)
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.62)
                    }
                }

                Row {
                    id: end

                    x: parent.width - width - 24
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.kind === "choice"
                        text: "chevron_left"
                        size: 26
                        opacity: row.on ? 0.9 : 0.35
                    }

                    TText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: text !== ""
                        width: Math.min(implicitWidth, row.width * 0.5)
                        text: row.r.value ?? ""
                        font.pixelSize: 19
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
                    }

                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.kind === "choice" || row.kind === "action" && text !== ""
                        text: row.kind === "choice" ? "chevron_right" : row.r.icon ?? ""
                        size: 28
                        color: row.r.danger ? Colours.palette.m3error : Colours.palette.m3onSurface
                        opacity: row.on ? 1 : 0.5
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.kind === "toggle"
                        width: 64
                        height: 36
                        radius: 18
                        color: row.r.on ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.16)

                        Rectangle {
                            x: row.r.on ? parent.width - width - 5 : 5
                            anchors.verticalCenter: parent.verticalCenter
                            width: 26
                            height: 26
                            radius: 13
                            color: row.r.on ? Colours.palette.m3onPrimary : Qt.alpha(Colours.palette.m3onSurface, 0.7)

                            Behavior on x {
                                Anim {
                                    type: Anim.FastSpatial
                                }
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: root.active && root.selectable(row.r)
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: if (TvConfig.data.hoverFocus) root.index = row.index
                    onClicked: root.pick(row.index)
                }
            }
        }
    }
}
