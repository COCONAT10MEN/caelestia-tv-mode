pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components

// The song playing and everything to do with it: cover, details, the line being sung,
// a seek bar, the controls and the extras (like, lyrics, volume, sleep timer). The same
// deck is the mini player on the Music tab (compact) and the right half of Now playing.
//   Rows: seek bar (◀ ▶ seek) · controls · extras. nav() returns false at the edges so
//   the page can move the focus elsewhere.
Item {
    id: root

    property bool compact: false
    // Has the controller's focus.
    property bool active: false
    property real pixelScale: 1
    // Shown when nothing plays: { title, artist, album, cover, icon }.
    property var preview: null

    // "seek" | "controls" | "extras"
    property string row: "controls"
    property int col: 0

    // Compact: open Now playing on a tab ("queue", "lyrics", "artist").
    signal expand(string tab)

    readonly property var now: Music.now
    readonly property bool ours: now?.ours ?? false
    readonly property var shown: now ?? preview
    readonly property real coverSize: compact ? 260 : 460

    readonly property var controls: [
        { id: "shuffle", icon: "shuffle", shown: root.ours, on: Music.shuffle, tip: qsTr("Shuffle") },
        { id: "prev", icon: "skip_previous", shown: root.now?.canPrev ?? false, tip: qsTr("Previous") },
        { id: "toggle", icon: root.now?.playing ? "pause" : "play_arrow", shown: root.now !== null, big: true },
        { id: "next", icon: "skip_next", shown: root.now?.canNext ?? false, tip: qsTr("Next") },
        { id: "repeat", icon: Music.repeat === "one" ? "repeat_one" : "repeat", shown: root.ours, on: Music.repeat !== "off", tip: Music.repeat === "one" ? qsTr("Repeat song") : qsTr("Repeat") }
    ].filter(c => c.shown)

    readonly property var extras: [
        { id: "like", icon: "favorite", on: Music.isLiked(Music.track), caption: Music.isLiked(Music.track) ? qsTr("Liked") : qsTr("Like"), shown: root.ours },
        { id: "lyrics", icon: "lyrics", caption: qsTr("Lyrics"), shown: root.compact && root.ours, dim: !Music.hasLyrics },
        { id: "volDown", icon: Music.volume === 0 ? "volume_off" : "volume_down", caption: qsTr("%1%").arg(Music.volume), shown: root.ours, pair: true },
        { id: "volUp", icon: "volume_up", caption: qsTr("Louder"), shown: root.ours, pair: true },
        { id: "sleep", icon: "bedtime", on: Music.sleepMode !== 0, caption: Music.sleepMode === 0 ? qsTr("Sleep") : Music.sleepLabel, shown: root.ours },
        { id: "open", icon: "open_in_full", caption: qsTr("Full screen"), shown: root.compact && root.now !== null }
    ].filter(c => c.shown)

    readonly property var rows: (root.now?.length > 0 && root.now?.canSeek ? ["seek"] : []).concat(root.controls.length ? ["controls"] : []).concat(root.extras.length ? ["extras"] : [])
    readonly property string focusedId: root.row === "controls" ? (root.controls[root.col]?.id ?? "") : root.row === "extras" ? (root.extras[root.col]?.id ?? "") : root.row

    readonly property var hints: {
        const h = [];
        if (root.row === "seek")
            h.push({ button: "left", label: qsTr("−10 s") }, { button: "right", label: qsTr("+10 s") });
        else
            h.push({ button: "accept", label: root.focusedId === "toggle" ? (root.now?.playing ? qsTr("Pause") : qsTr("Play")) : qsTr("Select") });
        if (root.ours)
            h.push({ button: "x", label: Music.isLiked(Music.track) ? qsTr("Unlike") : qsTr("Like") });
        return h;
    }

    // Comes in on the play button.
    function enter(): void {
        root.row = root.controls.length ? "controls" : root.rows[0] ?? "controls";
        root.col = Math.max(0, root.controls.findIndex(c => c.id === "toggle"));
    }

    onControlsChanged: if (row === "controls" && col >= controls.length) col = Math.max(0, controls.length - 1)
    onExtrasChanged: if (row === "extras" && col >= extras.length) col = Math.max(0, extras.length - 1)
    onRowsChanged: if (rows.length && !rows.includes(row)) enter()

    function run(id: string): void {
        switch (id) {
        case "toggle":
            Music.toggle();
            break;
        case "prev":
            Music.previous();
            break;
        case "next":
            Music.next();
            break;
        case "shuffle":
            Music.setShuffle(!Music.shuffle);
            break;
        case "repeat":
            Music.cycleRepeat();
            break;
        case "like":
            Music.toggleLike(Music.track);
            break;
        case "lyrics":
            root.expand("lyrics");
            break;
        case "open":
            root.expand("queue");
            break;
        case "volDown":
            Music.setVolume(Music.volume - 5);
            break;
        case "volUp":
            Music.setVolume(Music.volume + 5);
            break;
        case "sleep":
            Music.cycleSleep(1);
            break;
        }
    }

    function nav(a: string): bool {
        const list = root.row === "controls" ? root.controls : root.row === "extras" ? root.extras : [];
        const r = root.rows.indexOf(root.row);
        switch (a) {
        case "left":
            if (root.row === "seek") {
                Music.seek(-10);
                return true;
            }
            if (root.col > 0) {
                root.col--;
                return true;
            }
            return false;
        case "right":
            if (root.row === "seek") {
                Music.seek(10);
                return true;
            }
            if (root.col < list.length - 1) {
                root.col++;
                return true;
            }
            return false;
        case "up":
        case "down":
            {
                const to = r + (a === "down" ? 1 : -1);
                if (to < 0 || to >= root.rows.length)
                    return false;
                const from = root.row;
                root.row = root.rows[to];
                // Keep roughly the same place across rows.
                const fromList = from === "controls" ? root.controls : root.extras;
                const toList = root.row === "controls" ? root.controls : root.extras;
                if (root.row !== "seek" && from !== "seek")
                    root.col = Math.round(root.col / Math.max(1, fromList.length - 1) * (toList.length - 1)) || 0;
                else if (root.row === "controls")
                    root.col = Math.max(0, root.controls.findIndex(c => c.id === "toggle"));
                else if (root.row === "extras")
                    root.col = 0;
                return true;
            }
        case "accept":
            if (root.row === "seek")
                Music.toggle();
            else
                root.run(list[root.col]?.id ?? "");
            return true;
        case "x":
            if (root.ours)
                Music.toggleLike(Music.track);
            return true;
        case "prevPage":
            Music.seek(-10);
            return true;
        case "nextPage":
            Music.seek(10);
            return true;
        }
        return false;
    }

    implicitWidth: compact ? 524 : 820
    implicitHeight: column.implicitHeight

    Column {
        id: column

        width: parent.width
        spacing: 0

        // Cover
        Item {
            width: parent.width
            height: root.coverSize

            ClippingRectangle {
                id: art

                anchors.horizontalCenter: root.compact ? undefined : parent.horizontalCenter
                width: root.coverSize
                height: root.coverSize
                radius: root.compact ? 28 : 36
                color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                Image {
                    anchors.fill: parent
                    source: root.shown?.cover ?? ""
                    sourceSize.width: Math.ceil(root.coverSize * root.pixelScale)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }

                Symbol {
                    anchors.centerIn: parent
                    visible: !(root.shown?.cover)
                    text: root.shown?.icon ?? "music_note"
                    size: root.coverSize / 3.5
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.5)
                }
            }
        }

        Item {
            width: 1
            height: root.compact ? 24 : 34
        }

        TText {
            width: parent.width
            horizontalAlignment: root.compact ? Text.AlignLeft : Text.AlignHCenter
            visible: root.now !== null
            text: (root.now?.playing ? qsTr("NOW PLAYING") : qsTr("PAUSED")) + " · " + (root.now?.source ?? "").toUpperCase()
            font.pixelSize: root.compact ? 14 : 15
            font.weight: 700
            font.letterSpacing: 1.4
            color: Colours.palette.m3primary
        }

        TText {
            width: parent.width
            topPadding: 4
            horizontalAlignment: root.compact ? Text.AlignLeft : Text.AlignHCenter
            text: root.shown?.title ?? ""
            elide: Text.ElideRight
            maximumLineCount: root.compact ? 1 : 2
            wrapMode: Text.Wrap
            font.pixelSize: root.compact ? 30 : 46
            font.weight: 700
            font.letterSpacing: root.compact ? -0.4 : -1
        }

        TText {
            width: parent.width
            topPadding: 2
            horizontalAlignment: root.compact ? Text.AlignLeft : Text.AlignHCenter
            text: root.shown?.artist ?? ""
            visible: text !== ""
            elide: Text.ElideRight
            font.pixelSize: root.compact ? 19 : 24
            color: Qt.alpha(Colours.palette.m3onSurface, 0.78)
        }

        TText {
            width: parent.width
            topPadding: 4
            horizontalAlignment: root.compact ? Text.AlignLeft : Text.AlignHCenter
            text: [root.shown?.album ?? "", root.shown?.year ? String(root.shown.year) : "", root.shown?.genre ?? ""].filter(x => x).join(" · ")
            visible: text !== ""
            elide: Text.ElideRight
            font.pixelSize: root.compact ? 16 : 18
            color: Qt.alpha(Colours.palette.m3onSurface, 0.55)
        }

        // The line being sung (mini player)
        TText {
            width: parent.width
            topPadding: 10
            visible: root.compact && root.ours && Music.lyricLine >= 0 && (Music.lyrics?.synced?.[Music.lyricLine]?.[1] ?? "") !== ""
            text: "♪  " + (Music.lyrics?.synced?.[Music.lyricLine]?.[1] ?? "")
            elide: Text.ElideRight
            font.pixelSize: 18
            font.weight: 600
            color: Colours.palette.m3tertiary
        }

        Item {
            width: 1
            height: root.compact ? 18 : 30
        }

        // Seek bar
        Item {
            id: seek

            readonly property bool on: root.active && root.row === "seek"
            readonly property real frac: Math.min(1, (root.now?.position ?? 0) / Math.max(1, root.now?.length ?? 1))

            width: parent.width
            height: 46
            visible: (root.now?.length ?? 0) > 0

            Rectangle {
                id: track

                y: 10
                width: parent.width
                height: seek.on || seekArea.containsMouse ? 10 : 6
                radius: height / 2
                color: Qt.alpha(Colours.palette.m3onSurface, 0.16)

                Behavior on height {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                Rectangle {
                    width: parent.width * (seekArea.pressed ? seekArea.dragFrac : seek.frac)
                    height: parent.height
                    radius: height / 2
                    color: Colours.palette.m3primary
                }

                Rectangle {
                    x: parent.width * (seekArea.pressed ? seekArea.dragFrac : seek.frac) - width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: seek.on || seekArea.containsMouse ? 22 : 0
                    height: width
                    radius: width / 2
                    color: Colours.palette.m3primary
                    border.width: seek.on ? 3 : 0
                    border.color: Colours.palette.m3onSurface

                    Behavior on width {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }
                }
            }

            MouseArea {
                id: seekArea

                property real dragFrac: 0

                anchors.fill: parent
                anchors.topMargin: -8
                hoverEnabled: true
                enabled: root.now?.canSeek ?? false
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => dragFrac = Math.max(0, Math.min(1, mouse.x / width))
                onPositionChanged: mouse => {
                    if (pressed)
                        dragFrac = Math.max(0, Math.min(1, mouse.x / width));
                }
                onReleased: Music.seekTo(dragFrac * (root.now?.length ?? 0))
            }

            TText {
                y: 24
                text: Music.time(seekArea.pressed ? seekArea.dragFrac * (root.now?.length ?? 0) : (root.now?.position ?? 0))
                font.pixelSize: 15
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }

            TText {
                y: 24
                anchors.right: parent.right
                text: "−" + Music.time(Math.max(0, (root.now?.length ?? 0) - (root.now?.position ?? 0)))
                font.pixelSize: 15
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }
        }

        Item {
            width: 1
            height: root.compact ? 8 : 14
            visible: root.controls.length > 0
        }

        // Controls
        Item {
            width: parent.width
            height: root.compact ? 88 : 112
            visible: root.controls.length > 0

            Row {
                anchors.centerIn: parent
                spacing: root.compact ? 16 : 26

                Repeater {
                    model: root.controls

                    Item {
                        id: ctl

                        required property var modelData
                        required property int index
                        readonly property bool on: root.active && root.row === "controls" && root.col === index
                        readonly property real d: modelData.big ? (root.compact ? 84 : 108) : (root.compact ? 60 : 76)

                        width: d
                        height: root.compact ? 88 : 112

                        Rectangle {
                            anchors.centerIn: parent
                            width: ctl.d
                            height: width
                            radius: width / 2
                            color: ctl.modelData.big ? Colours.palette.m3primary : ctl.modelData.on ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, ctl.on || ctlArea.containsMouse ? 0.16 : 0.08)
                            scale: ctl.on ? 1.08 : 1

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
                                radius: width / 2
                                gap: 3
                                shown: ctl.on
                            }

                            Symbol {
                                anchors.centerIn: parent
                                text: ctl.modelData.icon
                                fill: 1
                                size: ctl.modelData.big ? ctl.d * 0.5 : ctl.d * 0.48
                                color: ctl.modelData.big ? Colours.palette.m3onPrimary : ctl.modelData.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                            }
                        }

                        MouseArea {
                            id: ctlArea

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.row = "controls";
                                root.col = ctl.index;
                                root.run(ctl.modelData.id);
                            }
                        }
                    }
                }
            }
        }

        Item {
            width: 1
            height: root.compact ? 10 : 18
            visible: root.extras.length > 0
        }

        // Extras
        Item {
            width: parent.width
            height: 84
            visible: root.extras.length > 0

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.compact ? 6 : 18

                Repeater {
                    model: root.extras

                    Item {
                        id: ex

                        required property var modelData
                        required property int index
                        readonly property bool on: root.active && root.row === "extras" && root.col === index

                        width: root.compact ? 80 : 96
                        height: 84

                        Rectangle {
                            id: disc

                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 52
                            height: 52
                            radius: 26
                            color: ex.modelData.on ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, ex.on || exArea.containsMouse ? 0.16 : 0.07)
                            scale: ex.on ? 1.08 : 1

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
                                radius: width / 2
                                gap: 3
                                shown: ex.on
                            }

                            Symbol {
                                anchors.centerIn: parent
                                text: ex.modelData.icon
                                fill: ex.modelData.on ? 1 : 0
                                size: 26
                                color: ex.modelData.id === "like" && ex.modelData.on ? Colours.palette.m3error : ex.modelData.on ? Colours.palette.m3onSecondaryContainer : Qt.alpha(Colours.palette.m3onSurface, ex.modelData.dim ? 0.45 : 0.9)
                            }
                        }

                        TText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: disc.height + 8
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: ex.modelData.caption
                            elide: Text.ElideRight
                            font.pixelSize: 13
                            font.weight: ex.on ? 600 : 500
                            color: Qt.alpha(Colours.palette.m3onSurface, ex.on ? 0.95 : 0.65)
                        }

                        MouseArea {
                            id: exArea

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.row = "extras";
                                root.col = ex.index;
                                root.run(ex.modelData.id);
                            }
                        }
                    }
                }
            }
        }
    }
}
