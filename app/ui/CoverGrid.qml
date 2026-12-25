import QtQuick
import qs.services
import qs.components

// Covers for Watch, Games and Search: a grid (rows that scroll down), or one row that
// scrolls along (the Home-like layout). Cards carry cover (portrait), wideCover
// (landscape), title, badge and progress.
//
// style "portrait" | "landscape" | "mixed": mixed is posters, the focused one opening
// out into its landscape picture. The rest of its row moves along (one that no longer
// fits starts the next row), and near the end the row slides left so the open one is whole.
GridView {
    id: root

    property var cards: []
    // -1: not in the covers (the focus is elsewhere on the page).
    property int index: -1
    property string style: "portrait"
    // One row along the bottom instead of a grid.
    property bool single: false
    // The selection shows (the page is active and the focus is here).
    property bool shown: false
    // The focus is elsewhere: the current card stays framed (FocusRing.held).
    property bool held: false
    property bool badges: true
    property real pixelScale: 1
    // The second line under a cover.
    property var subtitle: c => c?.kind ?? ""
    // An icon for a card without the picture it needs.
    property var iconFor: c => c?.icon ?? ""

    signal activated(int index)
    // The page sets index from this (moved, clicked or pointed at).
    signal picked(int index)

    readonly property bool wideCovers: style === "landscape"
    readonly property bool mixedCovers: style === "mixed"
    // Episodes are always landscape (a frame from the episode, never a cropped poster):
    // with any among posters, the cards are laid out by width like "mixed".
    function isEpisode(c: var): bool {
        return c?.mediaKind === "episode";
    }
    readonly property bool episodesWide: !wideCovers && cards.some(c => root.isEpisode(c))
    readonly property bool freeLayout: mixedCovers || episodesWide
    // Room around the covers inside the clip, so a focused one (grown 10%, with its
    // ring) is never cut off at the edge. Place the grid at x - pad.
    // (One row runs off the screen's edges, as on Home.)
    readonly property real pad: single ? 96 : 32
    readonly property real rowW: width - 2 * pad - 28
    readonly property int cols: root.single ? root.cards.length : Math.max(1, Math.round(root.rowW / (root.wideCovers ? 360 : 216)))
    readonly property real cellW: root.single ? (root.wideCovers ? root.wideW : root.posterW) + 28 : (root.rowW + 28) / root.cols
    readonly property real tileH: root.single ? (root.wideCovers ? 200 : 260) : (root.wideCovers ? Math.round((root.cellW - 28) * 9 / 16) : 290)
    readonly property real posterW: Math.round(tileH * 2 / 3)
    readonly property real wideW: Math.round(tileH * 16 / 9)
    // (A poster alone opens out too, shown whole in the wide tile.)
    readonly property int openIndex: root.mixedCovers && root.shown && root.index >= 0 && !!(root.cards[root.index]?.wideCover || root.cards[root.index]?.cover) ? root.index : -1
    // Mixed: rows are filled by width, the open one wide; one that doesn't fit whole starts
    // the next row. The open one never wraps: if it's too wide for the end of its row,
    // that row slides left instead.
    readonly property var places: {
        if (!root.freeLayout)
            return null;
        const at = [], slide = {};
        let row = 0, x = 0;
        for (let i = 0; i < root.cards.length; i++) {
            const w = i === root.openIndex || root.isEpisode(root.cards[i]) ? root.wideW : root.posterW;
            if (!root.single && x > 0 && i !== root.openIndex && x + w > root.rowW) {
                row++;
                x = 0;
            }
            at.push({ row: row, x: x, w: w });
            if (!root.single && i === root.openIndex && x + w > root.rowW)
                slide[row] = x + w - root.rowW;
            x += w + 28;
        }
        // By whole covers: the first one left in view starts at the edge.
        for (const r in slide)
            slide[r] = Math.min(...at.filter(p => p.row === Number(r) && p.x >= slide[r]).map(p => p.x));
        return { at: at, slide: slide, rows: row + 1 };
    }
    // The height of one row of covers with their names.
    readonly property real rowHeight: root.tileH + 96

    function rowOf(i: int): int {
        if (root.single)
            return 0;
        return root.places ? (root.places.at[i]?.row ?? 0) : Math.floor(i / root.cols);
    }

    function leftOf(i: int): real {
        return root.places ? (root.places.at[i]?.x ?? 0) : (root.single ? i : i % root.cols) * root.cellWidth;
    }

    // Up/down: the one in that row whose middle is nearest this one's.
    function nearestIn(row: int): int {
        if (!root.places)
            return Math.min(root.cards.length - 1, root.index + (row - root.rowOf(root.index)) * root.cols);
        const f = root.places, me = f.at[root.index];
        const mid = me.x + me.w / 2;
        let best = -1, d = 1e9;
        for (let i = 0; i < f.at.length; i++) {
            if (f.at[i].row !== row)
                continue;
            const dd = Math.abs(f.at[i].x + root.posterW / 2 - mid);
            if (dd < d) {
                d = dd;
                best = i;
            }
        }
        return best;
    }

    // Moves the selection; false at an edge (the page decides where that goes).
    function nav(a: string): bool {
        const i = root.index, r = root.rowOf(i), last = root.cards.length - 1;
        switch (a) {
        case "left":
            if (i > 0 && root.rowOf(i - 1) === r) {
                root.picked(i - 1);
                return true;
            }
            return false;
        case "right":
            if (i < last && root.rowOf(i + 1) === r) {
                root.picked(i + 1);
                return true;
            }
            return false;
        case "up":
            if (r === 0)
                return false;
            root.picked(root.nearestIn(r - 1));
            return true;
        case "down":
            if (r >= root.rowOf(last))
                return false;
            root.picked(Math.max(0, root.nearestIn(r + 1)));
            return true;
        case "accept":
            if (i >= 0 && i <= last)
                root.activated(i);
            return true;
        }
        return false;
    }

    clip: true
    flow: root.single ? GridView.FlowTopToBottom : GridView.FlowLeftToRight
    topMargin: 24
    bottomMargin: 24
    leftMargin: pad
    rightMargin: pad
    cellWidth: root.cellW
    cellHeight: root.rowHeight
    interactive: false
    currentIndex: Math.max(0, root.index)
    highlightFollowsCurrentItem: false
    model: root.cards.length
    cacheBuffer: 800
    // Room for what the flow adds at the end (mixed): a row, or the open one's width.
    footer: Item {
        width: root.single && root.places ? root.wideW - root.posterW : 1
        height: !root.single && root.places && root.places.rows > Math.ceil(root.cards.length / root.cols) ? root.cellHeight : 1
    }

    onCurrentIndexChanged: positionTimer.restart()
    // A new cover style or layout moves everything: scroll the selection back into view.
    onCellWidthChanged: positionTimer.restart()
    onCellHeightChanged: positionTimer.restart()
    onSingleChanged: positionTimer.restart()
    onCardsChanged: {
        root.contentY = -root.topMargin;
        root.contentX = -root.leftMargin;
    }

    // New cards rise in: on a kind switch or a newly added item.
    add: Transition {
        ParallelAnimation {
            NumberAnimation {
                property: "opacity"
                from: 0
                to: 1
                duration: 320
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                property: "scale"
                from: 0.92
                to: 1
                duration: 380
                easing.type: Easing.OutBack
            }
        }
    }

    Timer {
        id: positionTimer

        interval: 1
        onTriggered: {
            if (root.single) {
                // The selection stays at the start of the row, until the row runs out.
                const end = root.contentWidth - root.width + root.rightMargin + (root.places ? root.wideW - root.posterW : 0);
                scroll.property = "contentX";
                scroll.to = Math.max(-root.leftMargin, Math.min(root.leftOf(root.currentIndex) - root.leftMargin, end));
            } else {
                const rowTop = root.rowOf(root.currentIndex) * root.cellHeight - root.topMargin;
                scroll.property = "contentY";
                scroll.to = Math.max(-root.topMargin, Math.min(rowTop - (rowTop > 0 ? 40 : 0), root.contentHeight - root.height + 20));
            }
            scroll.restart();
        }
    }

    NumberAnimation {
        id: scroll

        target: root
        property: "contentY"
        duration: 380
        easing.type: Easing.OutCubic
    }

    delegate: Item {
        id: cell

        required property int index
        readonly property var card: root.cards[index] ?? null
        readonly property bool on: root.shown && root.index === index

        width: root.cellWidth
        height: root.cellHeight
        z: on ? 2 : 0

        readonly property int col: root.single ? index : index % root.cols
        readonly property bool open: root.openIndex === index
        readonly property bool wide: root.wideCovers || root.isEpisode(cell.card) || (open && !!(cell.card?.wideCover || cell.card?.cover))
        // Wide, with only a poster.
        readonly property bool fitPoster: wide && !cell.card?.wideCover && !!cell.card?.cover
        // Where the tile starts along its row.
        readonly property real leftAt: {
            if (!root.places)
                return cell.col * root.cellWidth;
            const p = root.places.at[cell.index];
            return p ? p.x - (root.places.slide[p.row] ?? 0) : 0;
        }
        // Mixed: moved to another row by the flow.
        property real shiftY: root.places && !root.single ? ((root.places.at[cell.index]?.row ?? 0) - Math.floor(cell.index / root.cols)) * root.cellHeight : 0

        Behavior on shiftY {
            Anim {
                type: Anim.DefaultSpatial
            }
        }

        transform: Translate {
            y: cell.shiftY
        }
        readonly property real shift: cell.leftAt - cell.col * root.cellWidth
        // Slid past the start of the row: fades away.
        readonly property real edgeFade: root.freeLayout && !root.single ? (cell.leftAt < 0 ? 0 : 1) : 1
        // Scrolled up out of sight, all but its name: the name goes too, rather than
        // a lone line of captions above the rows.
        property real captionShown: !root.single && cell.y + root.tileH / 2 < root.contentY ? 0 : 1

        Behavior on captionShown {
            NumberAnimation {
                duration: 200
            }
        }

        Tile {
            id: tile

            x: cell.shift
            opacity: cell.edgeFade
            width: root.freeLayout ? (cell.wide ? root.wideW : root.posterW) : cell.width - 28
            // (Decoded once at the open size: no reload while it grows.)
            sourceWidth: root.freeLayout ? root.wideW : width
            focusScale: root.freeLayout ? 1 : 1.1
            radius: root.freeLayout ? 22 : (width >= 200 ? 24 : 20)
            height: root.tileH
            title: cell.card?.title ?? ""
            cover: (cell.wide && !cell.fitPoster ? cell.card?.wideCover : cell.card?.cover) ?? ""
            fit: cell.fitPoster
            icon: cell.card && !(cell.card.wideCover || cell.card.cover) ? root.iconFor(cell.card) : ""
            badge: root.badges ? (cell.card?.badge ?? "") : ""
            from: cell.card?.from ?? null
            progress: cell.card?.progress ?? 0
            focused: cell.on
            held: root.held
            pixelScale: root.pixelScale

            Behavior on opacity {
                enabled: root.freeLayout
                NumberAnimation {
                    duration: 300
                }
            }

            // The open tile and the ones it moves along glide together, no bounce,
            // so the gaps between them never close.
            Behavior on x {
                enabled: root.freeLayout
                NumberAnimation {
                    duration: 420
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
                }
            }

            Behavior on width {
                enabled: root.freeLayout
                NumberAnimation {
                    duration: 420
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
                }
            }

            onClicked: {
                root.picked(cell.index);
                root.activated(cell.index);
            }
            onHovered: root.picked(cell.index)
        }

        Column {
            x: tile.x
            // Over the focused tile's shadow.
            z: 3
            opacity: tile.opacity * cell.captionShown
            y: root.tileH + 12 + (cell.on && !root.freeLayout ? 14 : 0)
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
                text: root.subtitle(cell.card) ?? ""
                font.pixelSize: 15
                color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
            }
        }
    }
}
