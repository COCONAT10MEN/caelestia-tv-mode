pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components

// Now playing, full screen. Left: Up next (the queue: jump to a song, take one out),
// Lyrics (timed lyrics follow the song; pick a line to jump there) and the Artist. Right:
// the deck (cover, details, seek bar, controls, like, volume, sleep timer).
//   LB/RB switch the left tabs · LT/RT seek 10 s · ◀ ▶ move between the two halves
TvPage {
    id: root

    readonly property var now: Music.now
    readonly property bool ours: now?.ours ?? false

    // "queue" | "lyrics" | "artist"
    property string tab: "queue"
    // "deck" | "side"
    property string zone: "deck"
    // TvRoot: no clock and downloads top right (the cover reaches up there).
    readonly property bool noCorner: true
    // In the side: -1 the tab chips, else the line / row.
    property int sideIndex: 0
    property bool follow: true

    readonly property var tabs: root.ours ? [
        { id: "queue", label: qsTr("Up next"), icon: "queue_music" },
        { id: "lyrics", label: qsTr("Lyrics"), icon: "lyrics" },
        { id: "artist", label: qsTr("Artist"), icon: "person" }
    ] : []

    // Up next: the whole order, played ones dimmed, this one marked.
    readonly property var queueRows: Music.order.map((i, k) => ({ index: i, pos: k, track: Music.queue[i] })).filter(x => x.track)
    readonly property var synced: Music.lyrics?.synced ?? null
    readonly property string artistName: (Music.track?.artist ?? "").split(/\s*(?:,|&|;|\bx\b|\bfeat\.?|\bft\.?)\s*/i)[0] ?? ""
    readonly property var artistInfo: root.tab === "artist" && root.artistName ? Music.artist(root.artistName) : null
    readonly property var artistSongs: Music.tracks.filter(t => (t.artist ?? "").toLowerCase().includes(root.artistName.toLowerCase()) && root.artistName !== "")

    backdrop: now?.cover ?? ""
    readonly property bool softBackdrop: true
    scrim: "page"
    backLabel: qsTr("Back")
    hints: {
        if (root.zone === "deck")
            return deck.hints.concat([{ button: "back", label: qsTr("Back") }]);
        const h = [];
        if (root.sideIndex < 0)
            h.push({ button: "accept", label: qsTr("Open") });
        else if (root.tab === "queue")
            h.push({ button: "accept", label: qsTr("Play this") }, { button: "x", label: qsTr("Remove") });
        else if (root.tab === "lyrics" && root.synced)
            h.push({ button: "accept", label: qsTr("Jump to this line") });
        else if (root.tab === "artist")
            h.push({ button: "accept", label: qsTr("Play their songs") });
        h.push({ button: "right", label: qsTr("Controls") }, { button: "back", label: qsTr("Back") });
        return h;
    }

    function open(tab: string): void {
        if (tab && root.tabs.some(t => t.id === tab)) {
            root.tab = tab;
            if (tab !== "queue") {
                root.zone = "side";
                root.sideIndex = tab === "lyrics" ? Math.max(0, Music.lyricLine) : 0;
            }
        }
    }

    Component.onCompleted: {
        deck.enter();
        root.sideIndex = root.zone !== "side" ? 0 : root.tab === "lyrics" ? Math.max(0, Music.lyricLine) : root.tab === "queue" ? Math.max(0, Music.orderPos) : 0;
    }
    // Nothing left to show: back to where it was opened.
    onNowChanged: if (!now) root.closed()
    onTabChanged: {
        root.follow = true;
        root.sideIndex = root.tab === "queue" ? Math.max(0, Music.orderPos) : root.tab === "lyrics" ? Math.max(0, Music.lyricLine) : 0;
    }

    // Timed lyrics and the queue follow the song unless you moved away.
    Connections {
        target: Music

        function onLyricLineChanged(): void {
            if (root.tab === "lyrics" && (root.zone !== "side" || root.follow) && Music.lyricLine >= 0)
                root.sideIndex = Music.lyricLine;
        }

        function onOrderPosChanged(): void {
            if (root.tab === "queue" && root.zone !== "side")
                root.sideIndex = Math.max(0, Music.orderPos);
        }
    }

    readonly property int sideCount: root.tab === "queue" ? root.queueRows.length : root.tab === "lyrics" ? (root.synced?.length ?? 0) : 1

    function switchTab(d: int): void {
        if (!root.tabs.length)
            return;
        const i = root.tabs.findIndex(t => t.id === root.tab);
        root.tab = root.tabs[(i + d + root.tabs.length) % root.tabs.length].id;
    }

    function sideAccept(): void {
        if (root.sideIndex < 0)
            return;
        if (root.tab === "queue") {
            const r = root.queueRows[root.sideIndex];
            if (r)
                Music.jump(r.index);
        } else if (root.tab === "lyrics" && root.synced) {
            const l = root.synced[root.sideIndex];
            if (l) {
                Music.seekTo(l[0]);
                root.follow = true;
            }
        } else if (root.tab === "artist" && root.artistSongs.length) {
            Music.play(root.artistSongs, 0);
        }
    }

    function nav(a: string): bool {
        if (a === "prevTab" || a === "nextTab") {
            root.switchTab(a === "nextTab" ? 1 : -1);
            return true;
        }
        if (root.zone === "deck") {
            if (deck.nav(a))
                return true;
            if (a === "left" && root.tabs.length) {
                root.zone = "side";
                if (root.tab === "queue")
                    root.sideIndex = Math.max(0, Music.orderPos);
                return true;
            }
            return a === "left" || a === "right" || a === "up" || a === "down";
        }
        switch (a) {
        case "right":
            if (root.sideIndex < 0) {
                root.switchTab(1);
                return true;
            }
            root.zone = "deck";
            return true;
        case "left":
            if (root.sideIndex < 0)
                root.switchTab(-1);
            return true;
        case "up":
            root.follow = false;
            if (root.tab === "artist" && root.sideIndex >= 0) {
                if (bio.contentY > 0) {
                    bio.contentY = Math.max(0, bio.contentY - 160);
                    return true;
                }
            }
            if (root.tab === "lyrics" && !root.synced && root.sideIndex >= 0 && plain.contentY > 0) {
                plain.contentY = Math.max(0, plain.contentY - 160);
                return true;
            }
            root.sideIndex = Math.max(-1, root.sideIndex - 1);
            return true;
        case "down":
            root.follow = false;
            if (root.sideIndex < 0) {
                root.sideIndex = 0;
                return true;
            }
            if (root.tab === "artist") {
                bio.contentY = Math.min(Math.max(0, bio.contentHeight - bio.height), bio.contentY + 160);
                return true;
            }
            if (root.tab === "lyrics" && !root.synced) {
                plain.contentY = Math.min(Math.max(0, plain.contentHeight - plain.height), plain.contentY + 160);
                return true;
            }
            root.sideIndex = Math.min(root.sideCount - 1, root.sideIndex + 1);
            return true;
        case "prevPage":
        case "nextPage":
            Music.seek(a === "nextPage" ? 10 : -10);
            return true;
        case "accept":
            if (root.sideIndex < 0)
                root.sideIndex = 0;
            else
                root.sideAccept();
            return true;
        case "x":
            if (root.tab === "queue" && root.sideIndex >= 0) {
                const r = root.queueRows[root.sideIndex];
                if (r && r.index !== Music.index)
                    Music.removeFromQueue(r.index);
            }
            return true;
        case "details":
            Music.toggle();
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.45)
    }

    // ------------------------------------------------------------------ left
    Item {
        id: side

        x: 96
        y: 132
        width: 800
        height: 1080 - y - 120
        visible: root.tabs.length > 0

        Row {
            id: tabRow

            spacing: 12

            SubTabGlyph {
                button: "prevTab"
            }

            Repeater {
                model: root.tabs

                Rectangle {
                    id: chip

                    required property var modelData
                    readonly property bool chosen: root.tab === modelData.id

                    width: chipRow.implicitWidth + 40
                    height: 50
                    radius: 25
                    color: chosen ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, chipArea.containsMouse ? 0.14 : 0.08)

                    FocusRing {
                        anchors.fill: parent
                        radius: height / 2
                        shown: root.zone === "side" && root.sideIndex < 0 && chip.chosen
                    }

                    Row {
                        id: chipRow

                        anchors.centerIn: parent
                        spacing: 10

                        Symbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.modelData.icon
                            size: 22
                            fill: chip.chosen ? 1 : 0
                            color: chip.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.modelData.label
                            font.pixelSize: 19
                            font.weight: chip.chosen ? 600 : 500
                            color: chip.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                        }
                    }

                    MouseArea {
                        id: chipArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.tab = chip.modelData.id
                    }
                }
            }

            SubTabGlyph {
                button: "nextTab"
            }
        }

        // Up next
        ListView {
            id: queueList

            x: -12
            y: tabRow.height + 24
            width: parent.width + 24
            height: parent.height - y
            visible: root.tab === "queue"
            clip: true
            layer.enabled: true
            layer.textureSize: Qt.size(Math.ceil(width * TvState.pixelScale), Math.ceil(height * TvState.pixelScale))
            layer.effect: EdgeFade {
                view: queueList
            }
            leftMargin: 12
            rightMargin: 12
            topMargin: 6
            bottomMargin: 6
            spacing: 6
            model: root.tab === "queue" ? root.queueRows : []
            currentIndex: Math.max(0, root.sideIndex)
            highlight: Item {}
            highlightFollowsCurrentItem: true
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: 120
            preferredHighlightEnd: height - 120
            highlightMoveDuration: 300

            delegate: Rectangle {
                id: qrow

                required property var modelData
                required property int index
                readonly property bool current: modelData.index === Music.index
                readonly property bool played: modelData.pos < Music.orderPos
                readonly property bool on: root.zone === "side" && root.sideIndex === index

                width: queueList.width - 24
                height: 76
                radius: 20
                color: current ? Qt.alpha(Colours.palette.m3primaryContainer, 0.75) : on || qArea.containsMouse ? Qt.alpha(Colours.palette.m3onSurface, 0.12) : "transparent"
                opacity: played && !on ? 0.5 : 1

                FocusRing {
                    anchors.fill: parent
                    radius: 24
                    shown: qrow.on
                }

                ClippingRectangle {
                    id: qart

                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 54
                    height: 54
                    radius: 12
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                    Image {
                        anchors.fill: parent
                        source: qrow.modelData.track.cover ? "file://" + qrow.modelData.track.cover : ""
                        sourceSize.width: Math.ceil(54 * root.pixelScale)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }

                    Symbol {
                        anchors.centerIn: parent
                        visible: qrow.current || !qrow.modelData.track.cover
                        text: qrow.current ? (Music.playing ? "graphic_eq" : "pause") : "music_note"
                        size: 26
                        color: Colours.palette.m3onSurface
                    }
                }

                Column {
                    x: qart.x + qart.width + 16
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 90

                    TText {
                        width: parent.width
                        text: qrow.modelData.track.title
                        elide: Text.ElideRight
                        font.pixelSize: 19
                        font.weight: qrow.current ? 700 : 500
                        color: qrow.current ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                    }

                    TText {
                        width: parent.width
                        text: qrow.modelData.track.artist ?? ""
                        elide: Text.ElideRight
                        font.pixelSize: 15
                        color: Qt.alpha(qrow.current ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface, 0.65)
                    }
                }

                TText {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: qrow.current ? qsTr("Playing") : Music.time(qrow.modelData.track.duration)
                    font.pixelSize: 15
                    font.weight: qrow.current ? 700 : 400
                    color: Qt.alpha(qrow.current ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface, 0.65)
                }

                MouseArea {
                    id: qArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    onClicked: mouse => {
                        root.zone = "side";
                        root.sideIndex = qrow.index;
                        if (mouse.button === Qt.MiddleButton) {
                            if (!qrow.current)
                                Music.removeFromQueue(qrow.modelData.index);
                        } else {
                            Music.jump(qrow.modelData.index);
                        }
                    }
                }
            }
        }

        // Lyrics, timed
        ListView {
            id: lyricList

            // 6 px each side inside the clip, for the focus ring.
            x: -6
            y: tabRow.height + 24
            width: parent.width + 12
            height: parent.height - y
            leftMargin: 6
            rightMargin: 6
            visible: root.tab === "lyrics" && root.synced !== null
            clip: true
            layer.enabled: true
            layer.textureSize: Qt.size(Math.ceil(width * TvState.pixelScale), Math.ceil(height * TvState.pixelScale))
            layer.effect: EdgeFade {
                view: lyricList
            }
            spacing: 4
            model: root.tab === "lyrics" ? (root.synced ?? []) : []
            currentIndex: Math.max(0, root.sideIndex)
            highlight: Item {}
            highlightFollowsCurrentItem: true
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: height * 0.38
            preferredHighlightEnd: height * 0.38 + 60
            // Glides line to line (no jumps).
            highlightMoveDuration: 650
            highlightMoveVelocity: -1

            delegate: Item {
                id: line

                required property var modelData
                required property int index
                readonly property bool sung: index === Music.lyricLine
                readonly property bool on: root.zone === "side" && root.sideIndex === index

                width: lyricList.width - 12
                height: Math.max(40, lineText.implicitHeight + 16)

                Rectangle {
                    anchors.fill: parent
                    radius: 16
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.1)
                    visible: line.on
                }

                FocusRing {
                    anchors.fill: parent
                    radius: 20
                    shown: line.on && !root.follow
                }

                TText {
                    id: lineText

                    x: 16
                    width: parent.width - 32
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: line.modelData[1] || "♪"
                    wrapMode: Text.Wrap
                    // One size, scaled: the line grows smoothly instead of re-wrapping.
                    font.pixelSize: 34
                    font.weight: 700
                    scale: line.sung ? 1 : 0.84
                    color: line.sung ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, line.index < Music.lyricLine ? 0.3 : 0.5)

                    Behavior on scale {
                        NumberAnimation {
                            duration: 520
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
                        }
                    }
                    Behavior on color {
                        ColorAnimation {
                            duration: 420
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.zone = "side";
                        root.sideIndex = line.index;
                        Music.seekTo(line.modelData[0]);
                        root.follow = true;
                    }
                }
            }
        }

        // Lyrics, plain
        Flickable {
            id: plain

            y: tabRow.height + 24
            width: parent.width
            height: parent.height - y
            visible: root.tab === "lyrics" && root.synced === null && !!Music.lyrics?.plain
            clip: true
            layer.enabled: true
            layer.textureSize: Qt.size(Math.ceil(width * TvState.pixelScale), Math.ceil(height * TvState.pixelScale))
            layer.effect: EdgeFade {
                view: plain
            }
            contentHeight: plainText.implicitHeight + 40

            Behavior on contentY {
                NumberAnimation {
                    duration: 220
                }
            }

            TText {
                id: plainText

                width: parent.width - 20
                x: 10
                text: Music.lyrics?.plain ?? ""
                wrapMode: Text.Wrap
                lineHeight: 1.35
                font.pixelSize: 26
                font.weight: 500
                color: Qt.alpha(Colours.palette.m3onSurface, 0.85)
            }
        }

        // No lyrics
        Column {
            y: tabRow.height + 60
            width: parent.width
            spacing: 10
            visible: root.tab === "lyrics" && !Music.hasLyrics

            Symbol {
                text: Music.lyricsLoading ? "hourglass_top" : "lyrics"
                size: 56
                color: Qt.alpha(Colours.palette.m3onSurface, 0.5)
            }

            TText {
                text: Music.lyricsLoading ? qsTr("Looking for lyrics…") : Music.lyrics?.instrumental ? qsTr("This one's instrumental") : qsTr("No lyrics for this song")
                font.pixelSize: 26
                font.weight: 600
            }

            TText {
                width: parent.width
                visible: !Music.lyricsLoading
                wrapMode: Text.Wrap
                text: Music.online ? qsTr("Put a .lrc or .txt file with the same name next to the song, and it shows here.") : qsTr("Put a .lrc or .txt file with the same name next to the song, or turn on looking up details online in Settings.")
                font.pixelSize: 18
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }
        }

        TText {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -36
            visible: root.tab === "lyrics" && Music.hasLyrics
            text: qsTr("Lyrics: %1").arg(Music.lyrics?.source === "tags" ? qsTr("from the song's tags") : Music.lyrics?.source ?? "")
            font.pixelSize: 14
            color: Qt.alpha(Colours.palette.m3onSurface, 0.45)
        }

        // Artist
        Item {
            y: tabRow.height + 30
            width: parent.width
            height: parent.height - y
            visible: root.tab === "artist"

            ClippingRectangle {
                id: face

                width: 150
                height: 150
                radius: 75
                color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                Image {
                    anchors.fill: parent
                    source: root.artistInfo?.picture ? "file://" + root.artistInfo.picture : ""
                    sourceSize.width: Math.ceil(150 * root.pixelScale)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }

                Symbol {
                    anchors.centerIn: parent
                    visible: !root.artistInfo?.picture
                    text: "person"
                    size: 64
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.5)
                }
            }

            Column {
                x: face.width + 30
                anchors.verticalCenter: face.verticalCenter
                width: parent.width - x
                spacing: 6

                TText {
                    width: parent.width
                    text: root.artistName || qsTr("Unknown artist")
                    elide: Text.ElideRight
                    font.pixelSize: 40
                    font.weight: 700
                }

                TText {
                    width: parent.width
                    visible: text !== ""
                    text: root.artistInfo?.about ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: 18
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
                }

                TText {
                    text: [root.artistSongs.length === 1 ? qsTr("1 song in your music") : qsTr("%1 songs in your music").arg(root.artistSongs.length), root.artistInfo?.fans ? qsTr("%1 fans on Deezer").arg(Number(root.artistInfo.fans).toLocaleString(Qt.locale(), "f", 0)) : ""].filter(x => x).join(" · ")
                    font.pixelSize: 16
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.55)
                }

                // Play their songs
                Rectangle {
                    readonly property bool on: root.zone === "side" && root.sideIndex === 0

                    width: playRow.implicitWidth + 36
                    height: 46
                    radius: 23
                    visible: root.artistSongs.length > 0
                    color: on || playArea.containsMouse ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.1)

                    FocusRing {
                        anchors.fill: parent
                        radius: height / 2
                        shown: parent.on
                    }

                    Row {
                        id: playRow

                        anchors.centerIn: parent
                        spacing: 8

                        Symbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "play_arrow"
                            fill: 1
                            size: 24
                            color: parent.parent.on || playArea.containsMouse ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("Play their songs")
                            font.pixelSize: 17
                            font.weight: 600
                            color: parent.parent.on || playArea.containsMouse ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                        }
                    }

                    MouseArea {
                        id: playArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Music.play(root.artistSongs, 0)
                    }
                }
            }

            Flickable {
                id: bio

                y: face.height + 34
                width: parent.width
                height: parent.height - y
                clip: true
                contentHeight: bioText.implicitHeight + 30

                Behavior on contentY {
                    NumberAnimation {
                        duration: 220
                    }
                }

                TText {
                    id: bioText

                    width: parent.width
                    text: root.artistInfo === null ? (Music.online ? qsTr("Looking them up…") : qsTr("Turn on looking up details online in Settings to see who they are.")) : (root.artistInfo.bio || qsTr("Nothing more is known about them."))
                    wrapMode: Text.Wrap
                    lineHeight: 1.3
                    font.pixelSize: 20
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
                }
            }
        }
    }

    // ------------------------------------------------------------------ right
    MusicDeck {
        id: deck

        x: root.tabs.length ? 1000 : (1920 - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -10
        width: 820
        pixelScale: root.pixelScale
        active: root.zone === "deck"
    }
}
