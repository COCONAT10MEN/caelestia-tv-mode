pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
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
    // Compact: the playlist chip was pressed (the Music tab offers what to play).
    signal choosePlaylist

    readonly property var now: Music.now
    readonly property bool ours: now?.ours ?? false
    readonly property var shown: now ?? preview
    readonly property real coverSize: compact ? 390 : 460

    // The everyday ones always in view: previous, play / pause, next, loop, heart.
    // Loop · previous · play · next · heart: play in the middle.
    readonly property var controls: [
        { id: "repeat", icon: Music.repeat === "one" ? "repeat_one" : "repeat", shown: root.ours, on: Music.repeat !== "off", tip: Music.repeat === "one" ? qsTr("Repeat song") : qsTr("Repeat") },
        { id: "prev", icon: "skip_previous", shown: root.now?.canPrev ?? false, tip: qsTr("Previous") },
        { id: "toggle", icon: root.now?.playing ? "pause" : "play_arrow", shown: root.now !== null, big: true, hint: root.compact ? "details" : "" },
        { id: "next", icon: "skip_next", shown: root.now?.canNext ?? false, tip: qsTr("Next") },
        { id: "like", icon: "favorite", shown: root.ours, on: Music.isLiked(Music.track), heart: true, hint: "x" }
    ].filter(c => c.shown)

    readonly property var extras: [
        { id: "shuffle", icon: "shuffle", on: Music.shuffle, caption: qsTr("Shuffle"), shown: root.ours && !root.compact },
        { id: "sleep", icon: "bedtime", on: Music.sleepMode !== 0, caption: Music.sleepMode === 0 ? qsTr("Sleep") : Music.sleepLabel, shown: root.ours && !root.compact }
    ].filter(c => c.shown)

    // Mini player: the cover itself is a stop; pressing it swaps the words over it for
    // the plain cover and back (remembered).
    readonly property bool coverStop: root.compact && root.ours && Music.hasLyrics
    readonly property bool lyricsOn: TvConfig.data.deckLyrics ?? true
    readonly property var rows: (root.coverStop ? ["cover"] : []).concat(root.now?.length > 0 && root.now?.canSeek ? ["seek"] : []).concat(root.controls.length ? ["controls"] : []).concat(root.extras.length ? ["extras"] : []).concat(root.now ? ["volume"] : [])
    readonly property string focusedId: root.row === "controls" ? (root.controls[root.col]?.id ?? "") : root.row === "extras" ? (root.extras[root.col]?.id ?? "") : root.row

    readonly property var hints: {
        const h = [];
        if (root.row === "cover")
            h.push({ button: "accept", label: root.lyricsOn ? qsTr("Hide lyrics") : qsTr("Show lyrics") });
        if (root.row === "seek")
            h.push({ button: "left", label: qsTr("−10 s") }, { button: "right", label: qsTr("+10 s") });
        if (root.row === "volume")
            h.push({ button: "left", label: qsTr("Quieter") }, { button: "right", label: qsTr("Louder") }, { button: "accept", label: Volume.muted ? qsTr("Unmute") : qsTr("Mute") });
        // (X likes: its badge is on the heart.)
        return h;
    }

    signal togglePressed

    // Comes in on the play button.
    function enter(): void {
        root.row = root.controls.length ? "controls" : root.rows[0] ?? "controls";
        root.col = Math.max(0, root.controls.findIndex(c => c.id === "toggle"));
    }

    onControlsChanged: if (row === "controls" && col >= controls.length) col = Math.max(0, controls.length - 1)
    onExtrasChanged: if (row === "extras" && col >= extras.length) col = Math.max(0, extras.length - 1)
    onRowsChanged: if (rows.length && !rows.includes(row)) enter()

    function toggleLyrics(): void {
        TvConfig.data.deckLyrics = !root.lyricsOn;
        TvConfig.save();
    }

    function run(id: string): void {
        switch (id) {
        case "cover":
            root.toggleLyrics();
            break;
        case "toggle":
            Music.toggle();
            root.togglePressed();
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
        case "playlist":
            root.choosePlaylist();
            break;
        case "open":
            root.expand("queue");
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
            if (root.row === "volume") {
                Music.stepVolume(-1);
                return true;
            }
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
            if (root.row === "volume") {
                Music.stepVolume(1);
                return true;
            }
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
                if (root.row === "volume" || from === "volume")
                    root.col = root.row === "controls" ? Math.max(0, root.controls.findIndex(c => c.id === "toggle")) : root.row === "extras" ? Math.floor(root.extras.length / 2) : 0;
                else if (root.row === "cover" || from === "cover")
                    root.col = root.row === "controls" ? Math.max(0, root.controls.findIndex(c => c.id === "toggle")) : 0;
                else if (root.row !== "seek" && from !== "seek")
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
            else if (root.row === "volume")
                Volume.toggleMute();
            else if (root.row === "cover")
                root.toggleLyrics();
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

                anchors.horizontalCenter: parent.horizontalCenter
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

                // Mini player: the words over the cover, blurred behind them.
                Item {
                    id: sung

                    readonly property var lines: Music.lyrics?.synced ?? []
                    readonly property int at: Music.lyricLine
                    readonly property bool on: root.compact && root.ours && root.lyricsOn && lines.length > 0 && at >= 0

                    anchors.fill: parent
                    opacity: on ? 1 : 0
                    visible: opacity > 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 500
                            easing.type: Easing.InOutQuad
                        }
                    }

                    Image {
                        id: blurSrc

                        anchors.fill: parent
                        source: root.shown?.cover ?? ""
                        sourceSize.width: 128
                        fillMode: Image.PreserveAspectCrop
                        visible: false
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: blurSrc
                        blurEnabled: true
                        blur: 1
                        blurMax: 48
                        brightness: -0.6
                        saturation: 0.2
                    }

                    // Light covers too: the words always sit on a dark glass.
                    Rectangle {
                        anchors.fill: parent
                        color: Qt.rgba(0, 0, 0, 0.38)
                    }

                    // The line being sung in the middle, its neighbours faint; each new
                    // line glides up into place.
                    Item {
                        id: glide

                        anchors.fill: parent
                        anchors.margins: 22
                        clip: true

                        property real shift: 0

                        Connections {
                            target: sung

                            function onAtChanged(): void {
                                glideAnim.restart();
                            }
                        }

                        NumberAnimation {
                            id: glideAnim

                            target: glide
                            property: "shift"
                            from: 60
                            to: 0
                            duration: 560
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
                        }

                        Repeater {
                            model: [-1, 0, 1]

                            TText {
                                required property int modelData

                                width: glide.width
                                y: glide.height / 2 - height / 2 + modelData * 84 + glide.shift
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                text: sung.lines[sung.at + modelData]?.[1] ?? ""
                                font.pixelSize: modelData === 0 ? 27 : 20
                                font.weight: modelData === 0 ? 700 : 500
                                color: "white"
                                opacity: modelData === 0 ? 1 - glide.shift / 92 : 0.42
                                scale: modelData === 0 ? 1 - glide.shift / 600 : 1
                            }
                        }
                    }
                }
            }

            // The cover is a stop of its own on the mini player: words on or off.
            FocusRing {
                anchors.fill: art
                radius: art.radius + 7
                gap: 3
                shown: root.active && root.row === "cover"
            }

            MouseArea {
                anchors.fill: art
                enabled: root.coverStop
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleLyrics()
            }
        }

        Item {
            width: 1
            height: root.compact ? 24 : 34
        }

        TText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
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
            horizontalAlignment: Text.AlignHCenter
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
            horizontalAlignment: Text.AlignHCenter
            text: root.shown?.artist ?? ""
            visible: text !== ""
            elide: Text.ElideRight
            font.pixelSize: root.compact ? 19 : 24
            color: Qt.alpha(Colours.palette.m3onSurface, 0.78)
        }

        TText {
            width: parent.width
            topPadding: 4
            horizontalAlignment: Text.AlignHCenter
            text: [root.shown?.album ?? "", root.shown?.year ? String(root.shown.year) : "", root.shown?.genre ?? ""].filter(x => x).join(" · ")
            visible: text !== ""
            elide: Text.ElideRight
            font.pixelSize: root.compact ? 16 : 18
            color: Qt.alpha(Colours.palette.m3onSurface, 0.55)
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
                color: "transparent"

                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * (1 - (seekArea.pressed ? seekArea.dragFrac : seek.frac))
                    height: parent.height
                    radius: height / 2
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.16)
                }

                Behavior on height {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                WavyBar {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    frac: seekArea.pressed ? seekArea.dragFrac : seek.frac
                    thick: parent.height
                    playing: root.now?.playing ?? false
                    trackColour: "transparent"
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

                        // Play / pause: a circle that squares up when pressed, then springs
                        // back round (Material 3 Expressive).
                        property real squareness: 0

                        Connections {
                            target: root
                            enabled: !!ctl.modelData.big

                            function onTogglePressed(): void {
                                squash.restart();
                            }
                        }

                        SequentialAnimation {
                            id: squash

                            NumberAnimation {
                                target: ctl
                                property: "squareness"
                                to: 1
                                duration: 140
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: ctl
                                property: "squareness"
                                to: 0
                                duration: 520
                                easing.type: Easing.OutBack
                                easing.overshoot: 2.2
                            }
                        }

                        Rectangle {
                            anchors.centerIn: parent
                            width: ctl.d
                            height: width
                            radius: Math.max(0, width / 2 - ctl.squareness * width * 0.24)
                            color: ctl.modelData.big ? Colours.palette.m3primary : ctl.modelData.on && ctl.modelData.heart ? Colours.palette.m3primary : ctl.modelData.on ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, ctl.on || ctlArea.containsMouse ? 0.16 : 0.08)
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
                                radius: parent.radius + 7
                                gap: 3
                                shown: ctl.on
                            }

                            ButtonGlyph {
                                visible: (ctl.modelData.hint ?? "") !== "" && TvConfig.data.showHints
                                x: parent.width - width * 0.7
                                y: -height * 0.3
                                button: ctl.modelData.hint ?? "accept"
                                size: 22
                                filled: true
                            }

                            Symbol {
                                anchors.centerIn: parent
                                text: ctl.modelData.icon
                                fill: 1
                                size: ctl.modelData.big ? ctl.d * 0.5 : ctl.d * 0.48
                                color: ctl.modelData.big || (ctl.modelData.on && ctl.modelData.heart) ? Colours.palette.m3onPrimary : ctl.modelData.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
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

        // Volume: the one volume (the menu's too). Left / right like the seek bar.
        Item {
            id: volRow

            readonly property bool on: root.active && root.row === "volume"

            width: parent.width
            height: 52
            visible: root.now !== null

            Row {
                anchors.centerIn: parent
                spacing: 14

                Symbol {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Volume.muted || Volume.level === 0 ? "volume_off" : Volume.level < 50 ? "volume_down" : "volume_up"
                    size: 24
                    color: volRow.on ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.7)
                }

                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.compact ? 280 : 340
                    height: 30

                    FocusRing {
                        anchors.fill: parent
                        anchors.margins: -6
                        radius: height / 2
                        shown: volRow.on
                    }

                    Rectangle {
                        id: volTrack

                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: volRow.on ? 10 : 6
                        radius: height / 2
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.16)

                        Rectangle {
                            width: Math.max(parent.height, parent.width * Math.min(1, Volume.level / Volume.max))
                            height: parent.height
                            radius: height / 2
                            color: Volume.muted ? Qt.alpha(Colours.palette.m3onSurface, 0.4) : Volume.level > Volume.warnAt ? Colours.palette.m3error : Colours.palette.m3primary
                        }

                        // 100 %: past it is boost.
                        Rectangle {
                            x: parent.width * 100 / Volume.max - 1
                            anchors.verticalCenter: parent.verticalCenter
                            width: 2
                            height: parent.height + 10
                            radius: 1
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.4)
                        }

                        Behavior on height {
                            Anim {
                                type: Anim.FastSpatial
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            root.row = "volume";
                            Volume.setTo(Math.round(Math.max(0, Math.min(1, mouse.x / width)) * Volume.max / 5) * 5);
                        }
                    }
                }

                TText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 44
                    text: Volume.muted ? "—" : Volume.level
                    font.pixelSize: 16
                    font.weight: volRow.on ? 600 : 500
                    color: Qt.alpha(Colours.palette.m3onSurface, volRow.on ? 0.95 : 0.65)
                }
            }
        }
    }
}
