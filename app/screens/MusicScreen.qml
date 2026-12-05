import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components
import qs.ui

// Music: Songs · Albums · Artists from your Music folder, Shuffle all, and what's
// playing (yours, or another app's) on the right. Music keeps playing while you
// browse the rest of TV mode.
Item {
    id: root

    property real pixelScale: 1
    property bool active

    signal openNowPlaying
    signal openCollection(var collection)

    // songs | albums | artists
    property string filter: "songs"
    // -1 the top row, 0.. the list or grid
    property int index: -1
    property string topFocus: "songs"

    readonly property var filters: [
        { id: "songs", label: qsTr("Songs"), count: Music.tracks.length },
        { id: "albums", label: qsTr("Albums"), count: Music.albums.length },
        { id: "artists", label: qsTr("Artists"), count: Music.artists.length }
    ]
    readonly property var topRow: filters.map(f => f.id).concat(Music.tracks.length ? ["shuffle"] : []).concat(Music.now ? ["now"] : [])
    readonly property var items: filter === "songs" ? Music.tracks : filter === "albums" ? Music.albums : Music.artists
    readonly property var focused: index >= 0 ? (items[index] ?? null) : null
    readonly property int cols: 5
    readonly property bool grid: filter !== "songs"

    readonly property string backdrop: Music.now?.cover ?? ""
    readonly property bool softBackdrop: true
    readonly property var headerItems: Shared.defaultHeader
    readonly property var hints: {
        const h = [];
        if (root.index < 0)
            h.push({ button: "accept", label: root.topFocus === "now" ? qsTr("Now playing") : root.topFocus === "shuffle" ? qsTr("Shuffle all") : qsTr("Select") });
        else if (root.filter === "songs")
            h.push({ button: "accept", label: Music.active && Music.track?.id === root.focused?.id ? qsTr("Now playing") : qsTr("Play") });
        else
            h.push({ button: "accept", label: qsTr("Open") });
        if (Music.now)
            h.push({ button: "details", label: Music.now.playing ? qsTr("Pause") : qsTr("Resume") });
        if (Music.tracks.length)
            h.push({ button: "x", label: qsTr("Shuffle all") });
        h.push({ button: "back", label: qsTr("Back") });
        return h;
    }

    onFilterChanged: {
        list.positionViewAtBeginning();
        gridView.positionViewAtBeginning();
        root.index = root.inTop || !root.items.length ? -1 : 0;
    }
    // The top row has the focus because you went there, not because nothing had loaded.
    property bool inTop: false

    onIndexChanged: if (index >= 0) inTop = false
    onItemsChanged: {
        if (index >= items.length)
            index = items.length - 1;
        else if (index < 0 && !inTop && items.length)
            index = 0;
    }

    function activate(): void {
        if (root.index < 0) {
            if (root.topFocus === "now")
                root.openNowPlaying();
            else if (root.topFocus === "shuffle")
                Music.shuffleAll(Music.tracks);
            else if (root.items.length)
                root.index = 0;
            return;
        }
        const it = root.focused;
        if (!it)
            return;
        if (root.filter === "songs") {
            if (Music.active && Music.track?.id === it.id) {
                root.openNowPlaying();
            } else {
                if (Music.shuffle)
                    Music.setShuffle(false);
                Music.play(Music.tracks, root.index);
            }
        } else {
            root.openCollection(it);
        }
    }

    function nav(a: string): bool {
        if (a === "x") {
            Music.shuffleAll(Music.tracks);
            return true;
        }
        if (a === "details") {
            Music.toggle();
            return true;
        }
        if (root.index < 0) {
            const i = root.topRow.indexOf(root.topFocus);
            switch (a) {
            case "left":
            case "right":
                {
                    const j = Math.max(0, Math.min(root.topRow.length - 1, (i < 0 ? 0 : i) + (a === "right" ? 1 : -1)));
                    root.topFocus = root.topRow[j];
                    if (root.filters.some(f => f.id === root.topFocus))
                        root.filter = root.topFocus;
                    return true;
                }
            case "down":
                if (root.items.length)
                    root.index = 0;
                return true;
            case "accept":
                root.activate();
                return true;
            }
            return false;
        }
        const c = root.grid ? root.cols : 1;
        switch (a) {
        case "left":
            if (root.grid && root.index % c > 0)
                root.index--;
            return true;
        case "right":
            if (root.grid && root.index % c < c - 1 && root.index < root.items.length - 1)
                root.index++;
            return true;
        case "up":
            if (root.index >= c) {
                root.index -= c;
            } else {
                root.topFocus = root.filter;
                root.inTop = true;
                root.index = -1;
            }
            return true;
        case "down":
            if (root.index + c < root.items.length)
                root.index += c;
            else if (root.grid && Math.floor(root.index / c) < Math.floor((root.items.length - 1) / c))
                root.index = root.items.length - 1;
            return true;
        case "prevPage":
        case "nextPage":
            root.index = Math.max(0, Math.min(root.items.length - 1, root.index + (a === "nextPage" ? 8 : -8) * c));
            return true;
        case "accept":
            root.activate();
            return true;
        }
        return false;
    }

    readonly property bool topActive: root.active && TvState.zone === "content" && root.index < 0

    // Top row: kinds, Shuffle all, Now playing.
    Row {
        x: 96
        y: 168
        spacing: 12

        Repeater {
            model: root.filters

            Rectangle {
                id: chip

                required property var modelData
                readonly property bool chosen: root.filter === modelData.id

                width: chipRow.implicitWidth + 40
                height: 50
                radius: 25
                color: chosen ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, chipArea.containsMouse ? 0.14 : 0.08)

                Behavior on color {
                    CAnim {}
                }

                FocusRing {
                    anchors.fill: parent
                    radius: height / 2
                    shown: root.topActive && root.topFocus === chip.modelData.id
                }

                Row {
                    id: chipRow

                    anchors.centerIn: parent
                    spacing: 10

                    TText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: chip.modelData.label
                        font.pixelSize: 19
                        font.weight: chip.chosen ? 600 : 500
                        color: chip.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: chip.modelData.count > 0
                        width: Math.max(28, countText.implicitWidth + 14)
                        height: 28
                        radius: 14
                        color: chip.chosen ? Qt.alpha(Colours.palette.m3onSecondaryContainer, 0.14) : Qt.alpha(Colours.palette.m3onSurface, 0.1)

                        TText {
                            id: countText

                            anchors.centerIn: parent
                            text: String(chip.modelData.count)
                            font.pixelSize: 15
                            font.weight: 600
                            color: chip.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                        }
                    }
                }

                MouseArea {
                    id: chipArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.inTop = true;
                        root.index = -1;
                        root.filter = chip.modelData.id;
                        root.topFocus = chip.modelData.id;
                        TvState.zone = "content";
                    }
                }
            }
        }

        Repeater {
            model: [
                { id: "shuffle", icon: "shuffle", label: qsTr("Shuffle all"), shown: Music.tracks.length > 0 },
                { id: "now", icon: "graphic_eq", label: qsTr("Now playing"), shown: Music.now !== null }
            ]

            Rectangle {
                id: pill

                required property var modelData

                visible: modelData.shown
                width: pillRow.implicitWidth + 40
                height: 50
                radius: 25
                color: modelData.id === "now" ? Colours.palette.m3primaryContainer : Qt.alpha(Colours.palette.m3onSurface, pillArea.containsMouse ? 0.14 : 0.08)

                FocusRing {
                    anchors.fill: parent
                    radius: height / 2
                    shown: root.topActive && root.topFocus === pill.modelData.id
                }

                Row {
                    id: pillRow

                    anchors.centerIn: parent
                    spacing: 8

                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: pill.modelData.icon
                        size: 22
                        color: pill.modelData.id === "now" ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                    }

                    TText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: pill.modelData.label
                        font.pixelSize: 19
                        font.weight: 500
                        color: pill.modelData.id === "now" ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                    }
                }

                MouseArea {
                    id: pillArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.index = -1;
                        root.topFocus = pill.modelData.id;
                        TvState.zone = "content";
                        root.activate();
                    }
                }
            }
        }
    }

    // Songs
    ListView {
        id: list

        x: 96 - 12
        y: 246
        width: 1100 + 24
        height: 1080 - y - 110
        visible: root.filter === "songs" && Music.tracks.length > 0
        clip: true
        interactive: false
        leftMargin: 12
        topMargin: 8
        bottomMargin: 20
        spacing: 6
        model: root.filter === "songs" ? Music.tracks : []
        currentIndex: Math.max(0, root.index)
        highlight: Item {}
        highlightFollowsCurrentItem: true
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: 120
        preferredHighlightEnd: height - 140
        highlightMoveDuration: 260

        delegate: Item {
            id: song

            required property var modelData
            required property int index
            readonly property bool on: root.active && TvState.zone === "content" && root.index === index
            readonly property bool current: Music.active && Music.track?.id === modelData.id

            width: 1100
            height: 78

            Rectangle {
                anchors.fill: parent
                radius: 22
                color: song.on ? Colours.palette.m3surfaceContainerHigh : song.current ? Qt.alpha(Colours.palette.m3primaryContainer, 0.55) : Qt.alpha(Colours.palette.m3surfaceContainer, 0.55)

                Behavior on color {
                    CAnim {}
                }
            }

            FocusRing {
                anchors.fill: parent
                radius: 26
                shown: song.on
            }

            ClippingRectangle {
                id: art

                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 56
                height: 56
                radius: 12
                color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                Image {
                    anchors.fill: parent
                    source: song.modelData.cover ? "file://" + song.modelData.cover : ""
                    sourceSize.width: Math.ceil(56 * root.pixelScale)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }

            Symbol {
                anchors.centerIn: art
                visible: !song.modelData.cover || song.current
                text: song.current ? (Music.playing ? "graphic_eq" : "pause") : "music_note"
                size: 28
                color: song.current ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }

            Column {
                x: 88
                anchors.verticalCenter: parent.verticalCenter
                width: 560
                spacing: 2

                TText {
                    width: parent.width
                    text: song.modelData.title
                    font.pixelSize: 21
                    font.weight: song.current ? 600 : 500
                    color: song.current ? Colours.palette.m3primary : Colours.palette.m3onSurface
                }

                TText {
                    width: parent.width
                    text: song.modelData.artist || qsTr("Unknown artist")
                    font.pixelSize: 16
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                }
            }

            TText {
                x: 680
                anchors.verticalCenter: parent.verticalCenter
                width: 300
                text: song.modelData.album
                font.pixelSize: 17
                color: Qt.alpha(Colours.palette.m3onSurface, 0.55)
            }

            TText {
                anchors.right: parent.right
                anchors.rightMargin: 26
                anchors.verticalCenter: parent.verticalCenter
                text: Music.time(song.modelData.duration)
                font.pixelSize: 17
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: {
                    root.index = song.index;
                    TvState.zone = "content";
                }
                onClicked: {
                    root.index = song.index;
                    root.activate();
                }
            }
        }
    }

    // Albums / Artists
    GridView {
        id: gridView

        x: 96 - 14
        y: 246
        width: 1150 + 28
        height: 1080 - y - 110
        visible: root.grid && root.items.length > 0
        clip: true
        interactive: false
        leftMargin: 14
        topMargin: 14
        cellWidth: (1150 + 28) / root.cols
        cellHeight: cellWidth - 28 + 84
        model: root.grid ? root.items : []
        currentIndex: Math.max(0, root.index)
        highlight: Item {}
        highlightFollowsCurrentItem: true
        highlightRangeMode: GridView.ApplyRange
        preferredHighlightBegin: 0
        preferredHighlightEnd: height - 40
        highlightMoveDuration: 280

        delegate: Item {
            id: cell

            required property var modelData
            required property int index
            readonly property bool on: root.active && TvState.zone === "content" && root.index === index
            readonly property bool isArtist: root.filter === "artists"

            width: gridView.cellWidth
            height: gridView.cellHeight

            Item {
                id: cover

                width: cell.width - 28
                height: width
                scale: cell.on ? 1.05 : 1

                Behavior on scale {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                ClippingRectangle {
                    anchors.fill: parent
                    radius: cell.isArtist ? width / 2 : 20
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                    Image {
                        anchors.fill: parent
                        source: cell.modelData.cover ? "file://" + cell.modelData.cover : ""
                        sourceSize.width: Math.ceil(cover.width * 1.05 * root.pixelScale)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }

                Symbol {
                    anchors.centerIn: parent
                    visible: !cell.modelData.cover
                    text: cell.isArtist ? "person" : "album"
                    size: 56
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                }

                FocusRing {
                    anchors.fill: parent
                    radius: cell.isArtist ? width / 2 : 24
                    gap: 1
                    shown: cell.on
                }
            }

            Column {
                y: cover.height + 14 + (cell.on ? 8 : 0)
                width: cover.width
                spacing: 2

                Behavior on y {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                TText {
                    width: parent.width
                    horizontalAlignment: cell.isArtist ? Text.AlignHCenter : Text.AlignLeft
                    text: cell.modelData.title
                    font.pixelSize: 19
                    font.weight: 500
                }

                TText {
                    width: parent.width
                    horizontalAlignment: cell.isArtist ? Text.AlignHCenter : Text.AlignLeft
                    text: cell.isArtist ? (cell.modelData.tracks.length === 1 ? qsTr("1 song") : qsTr("%1 songs").arg(cell.modelData.tracks.length)) : [cell.modelData.artist, cell.modelData.year ? String(cell.modelData.year) : ""].filter(x => x).join(" · ")
                    font.pixelSize: 15
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: {
                    root.index = cell.index;
                    TvState.zone = "content";
                }
                onClicked: {
                    root.index = cell.index;
                    root.activate();
                }
            }
        }
    }

    // Nothing here yet
    Column {
        x: 96
        y: 300
        width: 1000
        spacing: 18
        visible: Music.scanned && root.items.length === 0

        TText {
            text: Music.tracks.length === 0 ? qsTr("No music yet") : root.filter === "albums" ? qsTr("No albums") : qsTr("No artists")
            font.pixelSize: 48
            font.weight: 700
        }

        TText {
            width: 960
            wrapMode: Text.Wrap
            lineHeight: 1.3
            text: Music.tracks.length === 0 ? qsTr("Put songs in %1 and they show up here by themselves. Another folder can be picked in Settings → Music.").arg(Music.folder.replace(/^\/home\/[^/]+/, "~")) : root.filter === "albums" ? qsTr("Songs show up as albums when their tags name one.") : ""
            font.pixelSize: 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
        }
    }

    // What's playing on the right; when nothing is, the focused song, album or artist.
    readonly property var panel: Music.now ?? (root.focused ? {
            idle: true,
            title: root.focused.title,
            artist: root.filter === "artists" ? (root.focused.tracks.length === 1 ? qsTr("1 song") : qsTr("%1 songs").arg(root.focused.tracks.length)) : (root.focused.artist ?? ""),
            album: root.filter === "songs" ? (root.focused.album ?? "") : "",
            cover: root.focused.cover ? "file://" + root.focused.cover : "",
            length: 0
        } : null)

    Item {
        x: 1300
        y: 246
        width: 524
        height: 640
        visible: root.panel !== null
        opacity: visible ? 1 : 0

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        ClippingRectangle {
            id: nowArt

            width: 360
            height: 360
            radius: 28
            color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

            Image {
                anchors.fill: parent
                source: root.panel?.cover ?? ""
                sourceSize.width: Math.ceil(360 * root.pixelScale)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }

        Symbol {
            anchors.centerIn: nowArt
            visible: !(root.panel?.cover)
            text: root.filter === "artists" && !Music.now ? "person" : root.filter === "albums" && !Music.now ? "album" : "music_note"
            size: 96
            color: Qt.alpha(Colours.palette.m3onSurface, 0.5)
        }

        Column {
            y: nowArt.height + 26
            width: parent.width
            spacing: 6

            TText {
                visible: Music.now !== null
                text: (Music.now?.playing ? qsTr("NOW PLAYING") : qsTr("PAUSED")) + " · " + (Music.now?.source ?? "").toUpperCase()
                font.pixelSize: 14
                font.weight: 700
                font.letterSpacing: 1.4
                color: Colours.palette.m3primary
            }

            TText {
                width: parent.width
                text: root.panel?.title ?? ""
                wrapMode: Text.Wrap
                maximumLineCount: 2
                font.pixelSize: 30
                font.weight: 700
            }

            TText {
                width: parent.width
                text: [root.panel?.artist ?? "", root.panel?.idle ? (root.panel?.album ?? "") : ""].filter(x => x).join(" · ")
                font.pixelSize: 19
                color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
            }

            Item {
                width: parent.width
                height: 34
                visible: (Music.now?.length ?? 0) > 0

                Rectangle {
                    y: 16
                    width: parent.width
                    height: 6
                    radius: 3
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.16)

                    Rectangle {
                        width: parent.width * Math.min(1, (Music.now?.position ?? 0) / Math.max(1, Music.now?.length ?? 1))
                        height: parent.height
                        radius: 3
                        color: Colours.palette.m3primary

                        Behavior on width {
                            NumberAnimation {
                                duration: 500
                            }
                        }
                    }
                }
            }

            Row {
                width: parent.width
                visible: (Music.now?.length ?? 0) > 0

                TText {
                    width: parent.width / 2
                    text: Music.time(Music.now?.position ?? 0)
                    font.pixelSize: 15
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                }

                TText {
                    width: parent.width / 2
                    horizontalAlignment: Text.AlignRight
                    text: Music.time(Music.now?.length ?? 0)
                    font.pixelSize: 15
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                }
            }
        }
    }
}
