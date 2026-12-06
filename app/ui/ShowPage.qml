import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.services
import qs.components

// A show (Show.dc.html): backdrop, hero (chips, title, details, description, Resume /
// + Add episodes / Remove), season tabs, and a row of 16:9 episode cards with their
// source, length and progress.
TvPage {
    id: root

    property var card: null
    readonly property var show: Media.find(card?.id ?? "") ?? card?.item ?? null
    readonly property var live: {
        const _ = History.items;
        return root.show ? Media.card(root.show) : root.card;
    }
    readonly property var seasons: show?.seasons ?? []
    property int season: 0
    property int episode: 0
    // 0 buttons, 1 season tabs, 2 episodes
    property int zone: 2
    property int button: 0
    property bool confirmRemove: false

    signal play(var playlist)
    signal addEpisodes(var show)
    signal edit(var show)

    readonly property var eps: seasons[season]?.episodes ?? []
    // Settings: one season at a time behind tabs, or every season's row under the last.
    readonly property bool stacked: TvConfig.data.seasonLayout === "stacked" && seasons.length > 1
    readonly property real rowH: 350
    // Stacked: the page moves up to keep the focused season's row in view.
    // (Never past the last row sitting at the bottom.)
    property real scrollY: root.stacked && root.zone === 2 && root.season > 0 ? Math.max(0, Math.min(616 + root.season * root.rowH - 330, 616 + root.seasons.length * root.rowH - 1010)) : 0

    Behavior on scrollY {
        NumberAnimation {
            duration: 460
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }
    readonly property var buttons: [
        { id: "resume", label: live?.cta ?? qsTr("Play"), primary: true },
        { id: "add", label: qsTr("Add episodes"), icon: "add" },
        { id: "edit", label: qsTr("Edit"), icon: "edit" },
        { id: "remove", label: confirmRemove ? qsTr("Press again to remove") : qsTr("Remove show"), icon: "delete" }
    ]

    backdrop: show?.backdrop || show?.cover || ""
    backLabel: qsTr("Back to Watch")
    hints: [
        { button: "accept", label: zone === 2 ? qsTr("Play") : qsTr("Select") },
        { button: "back", label: qsTr("Back") }
    ]

    Component.onCompleted: {
        // Start on the episode that is up next.
        const up = root.live?.upNext;
        if (up) {
            const si = root.seasons.findIndex(s => s.number === up.season);
            if (si >= 0) {
                root.season = si;
                root.episode = Math.max(0, root.seasons[si].episodes.findIndex(e => e.id === up.id));
            }
        }
        root.zone = root.live?.lastPlayed > 0 ? 0 : 2;
    }

    function playEpisode(e: var, fromStart: bool): void {
        if (!root.show || !e)
            return;
        root.play(Media.playlistFor(root.show, Object.assign({ season: root.seasons[root.season].number }, e), fromStart));
    }

    function run(id: string): void {
        if (id !== "remove")
            root.confirmRemove = false;
        if (id === "resume") {
            const up = root.live?.upNext ?? Media.episodes(root.show)[0];
            if (up)
                root.play(Media.playlistFor(root.show, up, !root.live?.upNext));
        } else if (id === "add") {
            root.addEpisodes(root.show);
        } else if (id === "edit") {
            root.edit(root.show);
        } else if (id === "remove") {
            if (root.confirmRemove) {
                Media.remove(root.show.id);
                root.closed();
            } else {
                root.confirmRemove = true;
            }
        }
    }

    function nav(a: string): bool {
        switch (a) {
        case "up":
            if (root.stacked && root.zone === 2 && root.season > 0) {
                root.season--;
                root.episode = Math.min(root.episode, Math.max(0, root.eps.length - 1));
            } else
                root.zone = root.stacked && root.zone === 2 ? 0 : Math.max(0, root.zone - 1);
            return true;
        case "down":
            if (root.stacked && root.zone === 2) {
                if (root.season >= root.seasons.length - 1)
                    return true;
                root.season++;
                root.episode = Math.min(root.episode, Math.max(0, root.eps.length - 1));
            } else
                root.zone = root.stacked ? 2 : Math.min(2, root.zone + 1);
            return true;
        case "left":
            if (root.zone === 0)
                root.button = Math.max(0, root.button - 1);
            else if (root.zone === 1 && root.season > 0) {
                root.season--;
                root.episode = 0;
            } else if (root.zone === 2)
                root.episode = Math.max(0, root.episode - 1);
            root.confirmRemove = false;
            return true;
        case "right":
            if (root.zone === 0)
                root.button = Math.min(root.buttons.length - 1, root.button + 1);
            else if (root.zone === 1 && root.season < root.seasons.length - 1) {
                root.season++;
                root.episode = 0;
            } else if (root.zone === 2)
                root.episode = Math.min(root.eps.length - 1, root.episode + 1);
            root.confirmRemove = false;
            return true;
        case "accept":
            if (root.zone === 0)
                root.run(root.buttons[root.button].id);
            else if (root.zone === 1)
                root.zone = 2;
            else
                root.playEpisode(root.eps[root.episode], false);
            return true;
        case "x":
            if (root.zone === 2)
                root.playEpisode(root.eps[root.episode], true);
            return true;
        case "prevTab":
            if (root.season > 0) {
                root.season--;
                root.episode = 0;
            }
            return true;
        case "nextTab":
            if (root.season < root.seasons.length - 1) {
                root.season++;
                root.episode = 0;
            }
            return true;
        }
        return false;
    }

    Column {
        x: 96
        y: 150 - root.scrollY
        width: 900
        spacing: 18
        opacity: 1 - Math.min(1, root.scrollY / 180)

        Row {
            spacing: 10

            Chip {
                text: qsTr("TV show")
                accent: true
                fontSize: 15
            }

            Chip {
                text: root.show ? Media.mixedLabel(root.show) : ""
                fontSize: 15
            }
        }

        TText {
            width: parent.width
            text: root.show?.title ?? ""
            font.pixelSize: 96
            font.weight: 700
            font.letterSpacing: -2.9
            lineHeight: 1
            wrapMode: Text.NoWrap
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 56
        }

        TText {
            text: root.live?.meta ?? ""
            font.pixelSize: 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
        }

        TText {
            width: 760
            visible: text !== ""
            text: root.show?.description ?? ""
            font.pixelSize: 22
            lineHeight: 1.45
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            color: Qt.alpha(Colours.palette.m3onSurface, 0.86)
        }

        Row {
            spacing: 14
            topPadding: 6

            Repeater {
                model: root.buttons

                PillButton {
                    required property var modelData
                    required property int index

                    text: modelData.label
                    primary: modelData.primary ?? false
                    button: modelData.primary ? "accept" : ""
                    icon: modelData.icon ?? ""
                    fontSize: 21
                    focused: root.zone === 0 && root.button === index
                    onClicked: {
                        root.zone = 0;
                        root.button = index;
                        root.run(modelData.id);
                    }
                }
            }
        }
    }

    // Season tabs
    Row {
        x: 96
        y: 616
        spacing: 10
        visible: !root.stacked

        Repeater {
            model: root.seasons

            Rectangle {
                id: tab

                required property var modelData
                required property int index
                readonly property bool chosen: root.season === index

                width: tabText.implicitWidth + 52
                height: 50
                radius: 25
                color: chosen ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.1)

                Behavior on color {
                    CAnim {}
                }

                FocusRing {
                    anchors.fill: parent
                    radius: height / 2
                    shown: root.zone === 1 && tab.chosen
                }

                TText {
                    id: tabText

                    anchors.centerIn: parent
                    // The season's own name when it has one.
                    text: tab.modelData.name || qsTr("Season %1").arg(tab.modelData.number)
                    font.pixelSize: 20
                    font.weight: 600
                    color: tab.chosen ? Colours.palette.m3surface : Colours.palette.m3onSurface
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.season = tab.index;
                        root.episode = 0;
                    }
                }
            }
        }
    }

    // Episodes: the chosen season's row, or (stacked) every season's row under its name.
    Repeater {
        model: root.stacked ? root.seasons.length : 1

        Item {
            id: block

            required property int index
            readonly property int si: root.stacked ? index : root.season
            readonly property var list: root.seasons[si]?.episodes ?? []

            y: (root.stacked ? 616 + index * root.rowH : 616 + 50 + 24) - root.scrollY
            width: 1920
            height: epList.y + epList.height
            // Rows that pass the top (under "Back") fade away.
            opacity: y < 110 ? 0 : !root.stacked || root.zone !== 2 || root.season === index ? 1 : 0.55

            Behavior on opacity {
                NumberAnimation {
                    duration: 240
                }
            }

            TText {
                x: 96
                visible: root.stacked
                text: root.seasons[block.si]?.name || qsTr("Season %1").arg(root.seasons[block.si]?.number ?? block.si + 1)
                font.pixelSize: 24
                font.weight: 700
            }

            ListView {
                id: epList

                y: root.stacked ? 48 : 0
                width: 1920
                height: 191 + 80 + 40
                orientation: ListView.Horizontal
                spacing: 28
                leftMargin: 96
                rightMargin: 96
                topMargin: 14
                clip: false
                interactive: false
                currentIndex: 0
                highlightRangeMode: ListView.ApplyRange
                preferredHighlightBegin: 96
                preferredHighlightEnd: width - 96
                highlightMoveDuration: 380
                model: block.list

                // Each row keeps its own place; it follows the focus only while focused.
                Connections {
                    target: root

                    function onEpisodeChanged(): void {
                        if (root.season === block.si)
                            epList.currentIndex = root.episode;
                    }

                    function onSeasonChanged(): void {
                        if (root.season === block.si)
                            epList.currentIndex = root.episode;
                    }
                }

                Component.onCompleted: if (root.season === block.si) currentIndex = root.episode

                delegate: Item {
                    id: ep

                    required property var modelData
                    required property int index
                    readonly property bool on: root.zone === 2 && root.season === block.si && root.episode === index
                    readonly property real progress: {
                        const _ = History.items;
                        return History.progress(modelData.id);
                    }
                    readonly property bool watched: {
                        const _ = History.items;
                        return History.get(modelData.id)?.watched === true;
                    }

                    width: 340
                    height: 191 + 80
                    z: on ? 2 : 0

                    Item {
                        id: thumbBox

                        width: 340
                        height: 191
                        scale: ep.on ? 1.06 : 1
                        transformOrigin: Item.Bottom

                        Behavior on scale {
                            Anim {
                                type: Anim.FastSpatial
                            }
                        }

                        RectangularShadow {
                            anchors.fill: parent
                            radius: 20
                            offset.y: ep.on ? 20 : 8
                            blur: ep.on ? 44 : 24
                            color: Qt.rgba(0, 0, 0, ep.on ? 0.6 : 0.4)
                        }

                        ClippingRectangle {
                            anchors.fill: parent
                            radius: 20
                            color: "#1a1418"

                            Image {
                                anchors.fill: parent
                                source: ep.modelData.thumb ? (ep.modelData.thumb.startsWith("/") ? "file://" + ep.modelData.thumb : ep.modelData.thumb) : ""
                                fillMode: Image.PreserveAspectCrop
                                sourceSize.width: Math.ceil(340 * 1.06 * root.pixelScale)
                                asynchronous: true
                            }

                            Rectangle {
                                x: 12
                                y: 12
                                width: srcText.implicitWidth + 18
                                height: srcText.implicitHeight + 10
                                radius: height / 2
                                color: Qt.rgba(0, 0, 0, 0.5)

                                TText {
                                    id: srcText

                                    anchors.centerIn: parent
                                    text: ep.modelData.source === "link" ? qsTr("STREAM") : qsTr("LOCAL")
                                    font.pixelSize: 11
                                    font.weight: 700
                                    font.letterSpacing: 1.3
                                }
                            }

                            Rectangle {
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: 12
                                anchors.bottomMargin: 14
                                visible: lenText.text !== ""
                                width: lenText.implicitWidth + 18
                                height: lenText.implicitHeight + 8
                                radius: 8
                                color: Qt.rgba(0, 0, 0, 0.55)

                                TText {
                                    id: lenText

                                    anchors.centerIn: parent
                                    text: ep.watched ? "✓ " + Media.len(ep.modelData.runtime) : Media.len(ep.modelData.runtime)
                                    font.pixelSize: 14
                                    font.weight: 600
                                }
                            }

                            // Watched so far: a flat, still line with round ends.
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: 14
                                height: 6
                                radius: 3
                                visible: ep.progress > 0
                                color: Qt.rgba(1, 1, 1, 0.3)

                                Rectangle {
                                    width: Math.max(parent.height, parent.width * ep.progress)
                                    height: parent.height
                                    radius: 3
                                    color: Colours.palette.m3primary
                                }
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: -4
                            radius: 24
                            color: "transparent"
                            border.width: 4
                            border.color: Colours.palette.m3onSurface
                            opacity: ep.on ? 1 : 0

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: 160
                                }
                            }
                        }
                    }

                    Column {
                        y: 191 + 14
                        width: 340
                        spacing: 4

                        TText {
                            text: qsTr("EPISODE %1").arg(ep.modelData.number)
                            font.pixelSize: 15
                            font.weight: 600
                            font.letterSpacing: 1.2
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                        }

                        TText {
                            width: parent.width
                            elide: Text.ElideRight
                            visible: TvConfig.data.episodeNames
                            text: ep.modelData.title
                            font.pixelSize: 21
                            font.weight: 600
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: {
                            root.zone = 2;
                            root.season = block.si;
                            root.episode = ep.index;
                        }
                        onClicked: {
                            root.season = block.si;
                            root.playEpisode(ep.modelData, false);
                        }
                    }
                }
            }
        }
    }
}
