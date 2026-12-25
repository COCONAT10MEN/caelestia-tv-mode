import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components

// A show's episodes, to fix after adding it: move an episode to another season, give it
// another number, rename it, or take it out. Changes are saved as you make them.
//   up/down episodes · left/right Season, Episode, Name, Remove
//   A on Season / Episode: change it with left/right, A again when done
TvPage {
    id: root

    property string showId: ""
    property string focusId: ""
    // 0 season, 1 episode, 2 name, 3 remove
    property int col: 1
    property bool adjusting: false
    property string editing: ""
    property string draft: ""
    property string confirm: ""

    readonly property bool typing: editing !== ""
    readonly property var show: Media.viewOwn(showId)
    readonly property var rows: {
        const out = [];
        for (const s of root.show?.seasons ?? []) {
            // (An online source's come back as it lists them.)
            if (s.part && Media.find(s.part)?.source === "plugin")
                continue;
            out.push({ header: true, season: s.number, count: s.episodes.length, id: "h" + s.number });
            const seen = {};
            for (const e of s.episodes)
                seen[e.number] = (seen[e.number] ?? 0) + 1;
            for (const e of s.episodes)
                out.push({ header: false, season: s.number, ep: e, id: e.id, clash: seen[e.number] > 1 });
        }
        return out;
    }
    readonly property int index: Math.max(0, rows.findIndex(r => r.id === focusId))
    readonly property var current: rows[index] ?? null

    backdrop: show?.backdrop ?? ""
    backLabel: qsTr("Done")
    hints: root.editing ? [
        { button: "accept", label: qsTr("Type") },
        { button: "options", label: qsTr("Save") },
        { button: "back", label: qsTr("Cancel") }
    ] : root.adjusting ? [
        { button: "left", label: qsTr("Lower") },
        { button: "right", label: qsTr("Higher") },
        { button: "accept", label: qsTr("Done") }
    ] : [
        { button: "accept", label: [qsTr("Change season"), qsTr("Change number"), qsTr("Rename"), qsTr("Remove")][root.col] },
        { button: "back", label: qsTr("Done") }
    ]

    Component.onCompleted: {
        const first = root.rows.find(r => !r.header);
        root.focusId = first?.id ?? "";
    }

    function move(dir: int): void {
        let i = root.index;
        do {
            i += dir;
        } while (i >= 0 && i < root.rows.length && root.rows[i].header)
        if (i >= 0 && i < root.rows.length)
            root.focusId = root.rows[i].id;
        root.confirm = "";
    }

    function adjust(step: int): void {
        const r = root.current;
        if (!r || r.header)
            return;
        if (root.col === 0) {
            const next = Math.max(0, r.season + step);
            if (next !== r.season)
                Media.editEpisode(root.showId, r.ep.id, { season: next });
        } else if (root.col === 1) {
            Media.editEpisode(root.showId, r.ep.id, { number: Math.max(0, r.ep.number + step) });
        }
    }

    function typeText(t: string): void {
        keyboard.type(t);
    }

    function nav(a: string): bool {
        if (root.editing) {
            if (a === "back") {
                root.editing = "";
                return true;
            }
            if (a === "options") {
                Media.editEpisode(root.showId, root.focusId, { title: root.draft.trim() || root.current.ep.title });
                root.editing = "";
                return true;
            }
            keyboard.nav(a);
            return true;
        }
        if (root.adjusting) {
            if (a === "left" || a === "down")
                root.adjust(-1);
            else if (a === "right" || a === "up")
                root.adjust(1);
            else if (a === "accept" || a === "back")
                root.adjusting = false;
            return true;
        }
        switch (a) {
        case "up":
            root.move(-1);
            return true;
        case "down":
            root.move(1);
            return true;
        case "left":
            root.col = Math.max(0, root.col - 1);
            root.confirm = "";
            return true;
        case "right":
            root.col = Math.min(3, root.col + 1);
            root.confirm = "";
            return true;
        case "accept":
            if (!root.current || root.current.header)
                return true;
            if (root.col <= 1) {
                root.adjusting = true;
            } else if (root.col === 2) {
                root.draft = root.current.ep.title;
                keyboard.text = root.draft;
                keyboard.row = 1;
                keyboard.col = 0;
                root.editing = "title";
            } else if (root.confirm === root.focusId) {
                const id = root.focusId;
                root.move(1);
                if (root.focusId === id)
                    root.move(-1);
                Media.removeEpisode(root.showId, id);
                root.confirm = "";
            } else {
                root.confirm = root.focusId;
            }
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.7)
    }

    Column {
        x: 96
        y: 128
        spacing: 8

        TText {
            text: qsTr("Episodes")
            font.pixelSize: 56
            font.weight: 700
            font.letterSpacing: -1.2
        }

        TText {
            text: root.show?.title ?? ""
            font.pixelSize: 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }
    }

    ListView {
        id: list

        x: 96 - 12
        y: 250
        width: 1728 + 24
        height: 1080 - y - 100
        clip: true
        layer.enabled: true
        layer.textureSize: Qt.size(Math.ceil(width * TvState.pixelScale), Math.ceil(height * TvState.pixelScale))
        layer.effect: EdgeFade {
            view: list
        }
        interactive: false
        leftMargin: 12
        topMargin: 8
        bottomMargin: 8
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
        highlight: Item {}
        highlightFollowsCurrentItem: true
        highlightRangeMode: ListView.ApplyRange
        // While typing, the episode being renamed moves to the top, above the entry.
        preferredHighlightBegin: root.editing ? 0 : 140
        preferredHighlightEnd: root.editing ? 120 : height - 160
        highlightMoveDuration: 260

        displaced: Transition {
            NumberAnimation {
                properties: "y"
                duration: 260
                easing.type: Easing.OutCubic
            }
        }

        delegate: Item {
            id: row

            readonly property var modelData: root.rows[index] ?? ({})
            required property int index
            readonly property bool on: root.focusId === modelData.id && !modelData.header

            width: 1728
            height: modelData.header ? 64 : 92

            TText {
                visible: row.modelData.header
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 12
                x: 8
                text: (row.modelData.season === 0 ? qsTr("Specials") : qsTr("Season %1").arg(row.modelData.season)).toUpperCase() + "  ·  " + (row.modelData.count === 1 ? qsTr("1 episode") : qsTr("%1 episodes").arg(row.modelData.count))
                font.pixelSize: 15
                font.weight: 700
                font.letterSpacing: 1.6
                color: Colours.palette.m3primary
            }

            Rectangle {
                visible: !row.modelData.header
                anchors.fill: parent
                anchors.topMargin: 4
                anchors.bottomMargin: 4
                radius: 22
                color: row.on ? Colours.palette.m3surfaceContainerHigh : Qt.alpha(Colours.palette.m3surfaceContainer, 0.75)

                Behavior on color {
                    CAnim {}
                }

                ClippingRectangle {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 112
                    height: 63
                    radius: 10
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                    Image {
                        anchors.fill: parent
                        source: row.modelData.ep?.thumb ? (row.modelData.ep.thumb.startsWith("/") ? "file://" + row.modelData.ep.thumb : row.modelData.ep.thumb) : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: Math.ceil(112 * root.pixelScale)
                        asynchronous: true
                    }
                }

                Row {
                    x: 140
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    Repeater {
                        model: [
                            { label: qsTr("Season"), value: String(row.modelData.season ?? "") },
                            { label: qsTr("Episode"), value: String(row.modelData.ep?.number ?? ""), clash: row.modelData.clash === true }
                        ]

                        Rectangle {
                            id: step

                            required property var modelData
                            required property int index
                            readonly property bool focusedHere: row.on && root.col === index

                            width: 170
                            height: 58
                            radius: 18
                            color: focusedHere && root.adjusting ? Colours.palette.m3primary : step.modelData.clash ? Colours.palette.m3errorContainer : Qt.alpha(Colours.palette.m3onSurface, 0.08)

                            Behavior on color {
                                CAnim {}
                            }

                            FocusRing {
                                anchors.fill: parent
                                radius: 22
                                shown: step.focusedHere && !root.adjusting
                            }

                            Symbol {
                                x: 8
                                anchors.verticalCenter: parent.verticalCenter
                                visible: step.focusedHere && root.adjusting
                                text: "chevron_left"
                                size: 26
                                color: Colours.palette.m3onPrimary
                            }

                            Column {
                                anchors.centerIn: parent
                                spacing: 0

                                TText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: (step.modelData.clash && !(step.focusedHere && root.adjusting) ? qsTr("Same number") : step.modelData.label).toUpperCase()
                                    font.pixelSize: 12
                                    font.weight: 700
                                    font.letterSpacing: 1.2
                                    color: step.focusedHere && root.adjusting ? Colours.palette.m3onPrimary : step.modelData.clash ? Colours.palette.m3onErrorContainer : Qt.alpha(Colours.palette.m3onSurface, 0.6)
                                }

                                TText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    animate: true
                                    text: step.modelData.value
                                    font.pixelSize: 22
                                    font.weight: 700
                                    color: step.focusedHere && root.adjusting ? Colours.palette.m3onPrimary : step.modelData.clash ? Colours.palette.m3onErrorContainer : Colours.palette.m3onSurface
                                }
                            }

                            Symbol {
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                visible: step.focusedHere && root.adjusting
                                text: "chevron_right"
                                size: 26
                                color: Colours.palette.m3onPrimary
                            }
                        }
                    }

                    Rectangle {
                        id: nameBox

                        width: 1728 - 140 - 2 * (170 + 12) - 230
                        height: 58
                        radius: 18
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.08)

                        FocusRing {
                            anchors.fill: parent
                            radius: 22
                            shown: row.on && root.col === 2
                        }

                        Column {
                            x: 18
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 36

                            TText {
                                width: parent.width
                                elide: Text.ElideRight
                                text: row.modelData.ep?.title ?? ""
                                font.pixelSize: 19
                                font.weight: 600
                            }

                            TText {
                                width: parent.width
                                elide: Text.ElideMiddle
                                text: (row.modelData.ep?.path ?? row.modelData.ep?.url ?? "").replace(/^.*\//, "")
                                font.pixelSize: 14
                                color: Qt.alpha(Colours.palette.m3onSurface, 0.55)
                            }
                        }
                    }

                    Rectangle {
                        id: removeBox

                        readonly property bool armed: root.confirm === row.modelData.id

                        width: 200
                        height: 58
                        radius: 18
                        color: armed ? Colours.palette.m3errorContainer : Qt.alpha(Colours.palette.m3onSurface, 0.08)

                        Behavior on color {
                            CAnim {}
                        }

                        FocusRing {
                            anchors.fill: parent
                            radius: 22
                            shown: row.on && root.col === 3
                        }

                        Row {
                            anchors.centerIn: parent
                            spacing: 8

                            Symbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "delete"
                                size: 22
                                color: removeBox.armed ? Colours.palette.m3onErrorContainer : Colours.palette.m3error
                            }

                            TText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: removeBox.armed ? qsTr("Press again") : qsTr("Remove")
                                font.pixelSize: 17
                                font.weight: 600
                                color: removeBox.armed ? Colours.palette.m3onErrorContainer : Colours.palette.m3onSurface
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !root.editing && !root.adjusting
                    hoverEnabled: true
                    onEntered: if (TvConfig.data.hoverFocus) root.focusId = row.modelData.id
                }
            }
        }
    }

    // While typing: the page dims a little, the entry sits bottom centre.
    Rectangle {
        anchors.fill: parent
        z: 9
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.55)
        opacity: root.editing ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 96
        width: keyboard.implicitWidth + 64
        height: kcol.implicitHeight + 64
        radius: 32
        color: Colours.palette.m3surfaceContainerHigh
        opacity: root.editing ? 1 : 0
        visible: opacity > 0
        z: 10

        Behavior on opacity {
            Anim {
                type: Anim.FastEffects
            }
        }

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: kcol

            x: 32
            y: 32
            spacing: 20

            TText {
                text: qsTr("Episode name")
                font.pixelSize: 24
                font.weight: 600
            }

            Rectangle {
                width: keyboard.implicitWidth
                height: 60
                radius: 24
                color: Colours.palette.m3surfaceContainer
                border.width: 3
                border.color: Colours.palette.m3primary

                TText {
                    x: 22
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 44
                    elide: Text.ElideLeft
                    text: root.draft
                    font.pixelSize: 21
                }
            }

            Keyboard {
                id: keyboard

                onEdited: t => root.draft = t
                onDone: {
                    Media.editEpisode(root.showId, root.focusId, { title: root.draft.trim() || root.current.ep.title });
                    root.editing = "";
                }
            }
        }
    }
}
