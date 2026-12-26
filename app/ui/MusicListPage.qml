import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components

// An album, an artist or a playlist: cover, Play and Shuffle, and its songs. A playlist's
// name can be changed here, and songs taken out of it (X).
TvPage {
    id: root

    // { title, artist?, year?, cover, tracks: [] } from Music.albums / artists / playlistCards
    property var opened: null
    readonly property bool isPlaylist: root.opened?.kind === "playlist"
    // (A playlist as it is now: it's changed from here, or on a phone.)
    readonly property var collection: root.isPlaylist ? (Music.playlistCards.find(p => p.id === root.opened.id) ?? root.opened) : root.opened
    property bool isArtist: (collection?.id ?? "").startsWith("artist:")
    // -1 the buttons, 0.. a song
    property int index: -1
    property int button: 0
    readonly property var buttons: [{ id: "play", label: qsTr("Play"), icon: "play_arrow", primary: true }, { id: "shuffle", label: qsTr("Shuffle"), icon: "shuffle" }].concat(root.isPlaylist ? [{ id: "rename", label: qsTr("Rename"), icon: "edit" }] : [])
    readonly property bool typing: names.open
    onTracksChanged: if (root.index >= root.tracks.length) root.index = root.tracks.length - 1
    readonly property var tracks: collection?.tracks ?? []

    signal openNowPlaying

    backdrop: collection?.cover ?? ""
    readonly property bool softBackdrop: true
    scrim: "page"
    backLabel: qsTr("Back")
    hints: names.open ? names.hints : [{ button: "accept", label: root.index < 0 ? root.buttons[root.button].label : qsTr("Play") }].concat(root.isPlaylist && root.index >= 0 ? [{ button: "x", label: qsTr("Take out") }] : [], [{ button: "back", label: qsTr("Back") }])

    function typeText(t: string): void {
        names.type(t);
    }

    function run(id: string): void {
        if (id === "rename") {
            names.start(qsTr("Playlist name"), root.collection.title);
        } else if (root.tracks.length && id === "shuffle") {
            Music.shuffleAll(root.tracks);
            root.openNowPlaying();
        } else if (root.tracks.length) {
            root.playFrom(0);
        }
    }

    function playFrom(i: int): void {
        if (Music.shuffle)
            Music.setShuffle(false);
        Music.play(root.tracks, i);
        root.openNowPlaying();
    }

    function nav(a: string): bool {
        if (names.open) {
            names.nav(a);
            return true;
        }
        switch (a) {
        case "left":
        case "right":
            if (root.index < 0)
                root.button = Math.max(0, Math.min(root.buttons.length - 1, root.button + (a === "right" ? 1 : -1)));
            return true;
        case "up":
            root.index = Math.max(-1, root.index - 1);
            return true;
        case "down":
            root.index = Math.min(root.tracks.length - 1, root.index + 1);
            return true;
        case "x":
            if (root.isPlaylist && root.index >= 0)
                Music.removeFromPlaylist(root.collection.id, [root.tracks[root.index]]);
            return true;
        case "accept":
            if (root.index < 0)
                root.run(root.buttons[root.button].id);
            else
                root.playFrom(root.index);
            return true;
        }
        return false;
    }

    ClippingRectangle {
        id: art

        x: 96
        y: 180
        width: 420
        height: 420
        radius: root.isArtist ? 210 : 32
        color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

        Image {
            anchors.fill: parent
            source: root.collection?.cover ? "file://" + root.collection.cover : ""
            sourceSize.width: Math.ceil(420 * root.pixelScale)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }

    Column {
        x: 96
        y: art.y + art.height + 30
        width: 420
        spacing: 6

        TText {
            width: parent.width
            text: root.isArtist ? qsTr("ARTIST") : root.isPlaylist ? qsTr("PLAYLIST") : qsTr("ALBUM")
            font.pixelSize: 14
            font.weight: 700
            font.letterSpacing: 1.4
            color: Colours.palette.m3primary
        }

        TText {
            width: parent.width
            wrapMode: Text.Wrap
            maximumLineCount: 2
            text: root.collection?.title ?? ""
            font.pixelSize: 36
            font.weight: 700
        }

        TText {
            width: parent.width
            text: [root.isArtist || root.isPlaylist ? "" : (root.collection?.artist ?? ""), root.collection?.year ? String(root.collection.year) : "", root.tracks.length === 1 ? qsTr("1 song") : qsTr("%1 songs").arg(root.tracks.length)].filter(x => x).join(" · ")
            font.pixelSize: 19
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }

        Item {
            width: 1
            height: 20
        }

        Flow {
            width: parent.width
            spacing: 14

            Repeater {
                model: root.buttons

                PillButton {
                    required property var modelData
                    required property int index

                    text: modelData.label
                    icon: modelData.icon
                    primary: modelData.primary ?? false
                    focused: root.index < 0 && root.button === index
                    onClicked: {
                        root.index = -1;
                        root.button = index;
                        root.run(modelData.id);
                    }
                }
            }
        }
    }

    ListView {
        id: songs

        x: 640 - 12
        y: 170
        width: 1180 + 24
        height: 1080 - y - 110
        clip: true
        layer.enabled: true
        layer.textureSize: Qt.size(Math.ceil(width * TvState.pixelScale), Math.ceil(height * TvState.pixelScale))
        layer.effect: EdgeFade {
            view: songs
        }
        interactive: false
        leftMargin: 12
        topMargin: 10
        bottomMargin: 10
        spacing: 6
        model: root.tracks
        currentIndex: Math.max(0, root.index)
        highlight: Item {}
        highlightFollowsCurrentItem: true
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: 100
        preferredHighlightEnd: height - 140
        highlightMoveDuration: 260

        delegate: Item {
            id: song

            required property var modelData
            required property int index
            readonly property bool on: root.index === index
            readonly property bool current: Music.active && Music.track?.id === modelData.id

            width: 1180
            height: 72

            Rectangle {
                anchors.fill: parent
                radius: 20
                color: song.on ? Colours.palette.m3surfaceContainerHigh : song.current ? Qt.alpha(Colours.palette.m3primaryContainer, 0.55) : Qt.alpha(Colours.palette.m3surfaceContainer, 0.55)
            }

            FocusRing {
                anchors.fill: parent
                radius: 24
                shown: song.on
            }

            TText {
                x: 24
                width: 40
                anchors.verticalCenter: parent.verticalCenter
                visible: !song.current
                horizontalAlignment: Text.AlignRight
                text: root.isArtist || root.isPlaylist ? String(song.index + 1) : String(song.modelData.track || song.index + 1)
                font.pixelSize: 18
                color: Qt.alpha(Colours.palette.m3onSurface, 0.55)
            }

            Symbol {
                x: 34
                anchors.verticalCenter: parent.verticalCenter
                visible: song.current
                text: Music.playing ? "graphic_eq" : "pause"
                size: 26
                color: Colours.palette.m3primary
            }

            Column {
                x: 88
                anchors.verticalCenter: parent.verticalCenter
                width: 820
                spacing: 2

                TText {
                    width: parent.width
                    text: song.modelData.title
                    font.pixelSize: 20
                    font.weight: song.current ? 600 : 500
                    color: song.current ? Colours.palette.m3primary : Colours.palette.m3onSurface
                }

                TText {
                    width: parent.width
                    visible: root.isArtist || root.isPlaylist || (song.modelData.artist !== (root.collection?.artist ?? ""))
                    text: [song.modelData.artist, root.isArtist ? song.modelData.album : ""].filter(x => x).join(" · ")
                    font.pixelSize: 15
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.62)
                }
            }

            TText {
                anchors.right: parent.right
                anchors.rightMargin: 24
                anchors.verticalCenter: parent.verticalCenter
                text: Music.time(song.modelData.duration)
                font.pixelSize: 17
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: if (TvConfig.data.hoverFocus) root.index = song.index
                onClicked: root.playFrom(song.index)
            }
        }
    }

    TText {
        x: 640
        y: 190
        visible: root.isPlaylist && !root.tracks.length
        text: qsTr("No songs in it yet. Press %1 on a song to add it.").arg(Input.glyph("options"))
        font.pixelSize: 22
        color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
    }

    NameSheet {
        id: names

        onSaved: name => Music.renamePlaylist(root.collection.id, name)
    }
}
