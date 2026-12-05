import QtQuick
import qs.services
import qs.components
import qs.ui

// Watch (Movies.dc.html): movies and shows in one place. Filters All · Movies · Shows ·
// Continue watching and "+ Add" above a grid of 2:3 covers ("Movie · 2024 · local").
// A plays a movie or opens a show; Y (or ≡) opens the details.
Item {
    id: root

    property real pixelScale: 1
    property bool active

    signal play(var card)
    signal openShow(var card)
    signal openDetails(var card)
    signal openAdd

    // all | movie | show | continue
    property string filter: "all"
    // -1: the filter row; 0..: the grid
    property int index: Media.items.length ? 0 : -1
    // In the filter row: 0-3 the filters, 4 "+ Add"
    property int filterIndex: 4

    readonly property var filters: [["all", qsTr("All")], ["movie", qsTr("Movies")], ["show", qsTr("Shows")], ["continue", qsTr("Continue watching")]]

    readonly property var cards: {
        const _ = History.items;
        if (root.filter === "continue")
            return Media.continueItems;
        return Media.items.filter(m => root.filter === "all" || m.kind === root.filter).map(m => Media.card(m));
    }
    readonly property var focused: index >= 0 && index < cards.length ? cards[index] : null
    readonly property string backdrop: focused ? (focused.hero || focused.cover || "") : ""

    readonly property var headerItems: Shared.defaultHeader
    readonly property var hints: root.focused ? [
        { button: "accept", label: root.focused.mediaKind === "show" ? qsTr("Open") : root.focused.cta },
        { button: "details", label: qsTr("Details") },
        { button: "back", label: qsTr("Back") }
    ] : [
        { button: "accept", label: qsTr("Select") },
        { button: "back", label: qsTr("Back") }
    ]

    onCardsChanged: if (index >= cards.length) index = cards.length - 1

    Connections {
        target: Media

        function onAdded(entry: var): void {
            root.filter = "all";
            root.index = 0;
        }
    }

    function nav(a: string): bool {
        const cols = 5;
        if (root.index < 0) {
            switch (a) {
            case "left":
                root.filterIndex = Math.max(0, root.filterIndex - 1);
                return true;
            case "right":
                root.filterIndex = Math.min(4, root.filterIndex + 1);
                return true;
            case "down":
                if (root.cards.length)
                    root.index = Math.min(root.cards.length - 1, Math.min(root.filterIndex, cols - 1));
                return true;
            case "accept":
                if (root.filterIndex === 4) {
                    root.openAdd();
                } else {
                    root.filter = root.filters[root.filterIndex][0];
                    root.index = -1;
                }
                return true;
            case "up":
                return false;
            }
            return false;
        }
        switch (a) {
        case "left":
            if (root.index % cols > 0)
                root.index--;
            return true;
        case "right":
            if (root.index % cols < cols - 1 && root.index < root.cards.length - 1)
                root.index++;
            return true;
        case "up":
            if (root.index >= cols)
                root.index -= cols;
            else {
                root.filterIndex = root.filters.findIndex(f => f[0] === root.filter);
                root.index = -1;
            }
            return true;
        case "down":
            if (root.index + cols < root.cards.length)
                root.index += cols;
            else if (Math.floor(root.index / cols) < Math.floor((root.cards.length - 1) / cols))
                root.index = root.cards.length - 1;
            return true;
        case "accept":
            root.activate(root.focused);
            return true;
        case "details":
        case "options":
            if (root.focused)
                root.openDetails(root.focused);
            return true;
        case "x":
            root.openAdd();
            return true;
        }
        return false;
    }

    function activate(c: var): void {
        if (!c)
            return;
        if (c.mediaKind === "show")
            root.openShow(c);
        else
            root.play(c);
    }

    // Filters and "+ Add"
    Row {
        x: 96
        y: 168
        spacing: 12

        Repeater {
            model: root.filters

            Rectangle {
                id: chip

                required property var modelData
                required property int index
                readonly property bool chosen: root.filter === modelData[0]

                width: chipText.implicitWidth + 40
                height: 46
                radius: 23
                color: chosen ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, 0.08)

                Behavior on color {
                    CAnim {}
                }

                FocusRing {
                    anchors.fill: parent
                    radius: height / 2
                    shown: root.active && TvState.zone === "content" && root.index < 0 && root.filterIndex === chip.index
                }

                TText {
                    id: chipText

                    anchors.centerIn: parent
                    text: chip.modelData[1]
                    font.pixelSize: 18
                    font.weight: 500
                    color: chip.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.filter = chip.modelData[0];
                        root.filterIndex = chip.index;
                        TvState.zone = "content";
                    }
                }
            }
        }
    }

    Rectangle {
        x: 96 + 1080 - width
        y: 166
        width: addText.implicitWidth + 44
        height: 50
        radius: 25
        color: Colours.palette.m3primary

        FocusRing {
            anchors.fill: parent
            radius: height / 2
            shown: root.active && TvState.zone === "content" && root.index < 0 && root.filterIndex === 4
        }

        TText {
            id: addText

            anchors.centerIn: parent
            text: qsTr("+ Add")
            font.pixelSize: 18
            font.weight: 600
            color: Colours.palette.m3onPrimary
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openAdd()
        }
    }

    GridView {
        id: grid

        x: 96 - 14
        y: 244
        width: 1080 + 28 + 28
        height: 1080 - y - 96
        clip: true
        topMargin: 20
        leftMargin: 14
        cellWidth: (1080 + 28) / 5
        cellHeight: 290 + 96
        interactive: false
        currentIndex: Math.max(0, root.index)
        highlightFollowsCurrentItem: false
        model: root.cards.length
        cacheBuffer: 800

        onCurrentIndexChanged: positionTimer.restart()

        Timer {
            id: positionTimer

            interval: 1
            onTriggered: {
                const rowTop = Math.floor(grid.currentIndex / 5) * grid.cellHeight - grid.topMargin;
                const target = Math.max(-grid.topMargin, Math.min(rowTop - (rowTop > 0 ? 40 : 0), grid.contentHeight - grid.height + 20));
                scroll.to = Math.max(-grid.topMargin, target);
                scroll.restart();
            }
        }

        NumberAnimation {
            id: scroll

            target: grid
            property: "contentY"
            duration: 380
            easing.type: Easing.OutCubic
        }

        delegate: Item {
            id: cell

            required property int index
            readonly property var card: root.cards[index] ?? null
            readonly property bool on: root.active && TvState.zone === "content" && root.index === index

            width: grid.cellWidth
            height: grid.cellHeight
            z: on ? 2 : 0

            Tile {
                id: tile

                width: cell.width - 28
                height: 290
                title: cell.card?.title ?? ""
                cover: cell.card?.cover ?? ""
                badge: cell.card?.badge ?? ""
                progress: cell.card?.progress ?? 0
                focused: cell.on
                pixelScale: root.pixelScale
                onClicked: {
                    if (root.index === cell.index)
                        root.activate(cell.card);
                    root.index = cell.index;
                    TvState.zone = "content";
                }
                onHovered: {
                    root.index = cell.index;
                    TvState.zone = "content";
                }
            }

            Column {
                y: 290 + 12 + (cell.on ? 14 : 0)
                width: tile.width
                spacing: 2

                Behavior on y {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                TText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: cell.card?.title ?? ""
                    font.pixelSize: 19
                    font.weight: 500
                }

                TText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: cell.card?.sub ?? ""
                    font.pixelSize: 15
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                }
            }
        }
    }

    // Adds still being built.
    Row {
        x: 96
        y: 1080 - 150
        spacing: 14
        visible: Media.pending.length > 0

        LoadingDots {
            anchors.verticalCenter: parent.verticalCenter
            scale: 0.6
        }

        TText {
            anchors.verticalCenter: parent.verticalCenter
            text: Media.pending.length === 1 ? qsTr("Adding %1…").arg(Media.pending[0].title) : qsTr("Adding %1 items…").arg(Media.pending.length)
            font.pixelSize: 20
        }
    }

    TText {
        x: 96
        y: 1080 - 150
        visible: Media.pending.length === 0 && Media.lastError !== ""
        text: Media.lastError
        font.pixelSize: 20
        color: Colours.palette.m3error
    }

    // Nothing yet
    Column {
        x: 96
        y: 300
        spacing: 14
        visible: root.cards.length === 0

        TText {
            text: root.filter === "continue" ? qsTr("Nothing to pick up") : Media.items.length ? qsTr("Nothing here") : qsTr("Nothing to watch yet")
            font.pixelSize: 48
            font.weight: 700
        }

        TText {
            width: 900
            wrapMode: Text.Wrap
            text: root.filter === "continue" ? qsTr("Movies and shows you stop in the middle of show up here.") : qsTr("Add a movie or a show: a video file, a folder of episodes, or a stream link. Press + Add above.")
            font.pixelSize: 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
        }
    }

    // The focused item, beside the grid.
    Column {
        x: 1260
        width: 564
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 130
        spacing: 14
        visible: root.focused !== null
        opacity: visible ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: 250
            }
        }

        Row {
            spacing: 10

            Chip {
                text: root.focused?.kind ?? ""
                accent: true
                fontSize: 14
            }

            Chip {
                text: root.focused?.sourceLabel ?? ""
                fontSize: 14
            }
        }

        TText {
            width: parent.width
            animate: true
            text: root.focused?.title ?? ""
            font.pixelSize: 48
            font.weight: 700
            font.letterSpacing: -1
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        TText {
            width: parent.width
            visible: text !== ""
            animate: true
            text: root.focused?.meta ?? ""
            font.pixelSize: 20
            color: Qt.alpha(Colours.palette.m3onSurface, 0.78)
        }

        TText {
            width: parent.width
            visible: text !== ""
            animate: true
            text: root.focused?.description ?? ""
            font.pixelSize: 19
            lineHeight: 1.4
            wrapMode: Text.Wrap
            maximumLineCount: 4
            elide: Text.ElideRight
            color: Qt.alpha(Colours.palette.m3onSurface, 0.82)
        }
    }
}
