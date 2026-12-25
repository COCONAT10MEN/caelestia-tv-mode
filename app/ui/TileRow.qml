import QtQuick
import qs.services

// A titled row of tiles that scrolls to keep the focused one in view.
//   items     [{ title, cover, badge, tag, progress, ... }]
//   size      "cover" (200x290), "small" (160x230) or "wide" (280x150)
//   addLabel  a dashed "Add ..." tile at the end ("" for none)
Item {
    id: root

    property string title
    property string subtitle
    property var items: []
    property string size: "cover"
    property string addLabel: ""
    property int current: 0
    property bool active
    // The focus is elsewhere: the current tile stays framed (FocusRing.held).
    property bool held: false
    property real pixelScale: 1
    property real titleGap: size === "cover" ? 22 : 16
    // Posters, the focused one opening out into its landscape picture.
    property bool mixed: false

    readonly property int count: items.length + (addLabel ? 1 : 0)
    readonly property var currentItem: current < items.length ? items[current] : null
    // "landscape": 400x225.
    readonly property size tileSize: size === "wide" ? Qt.size(280, 150) : size === "landscape" ? Qt.size(400, 225) : size === "small" ? Qt.size(160, 230) : Qt.size(200, 290)
    // (Wide enough that a focused tile, grown 10%, never touches its neighbours.)
    readonly property real spacing: size === "landscape" ? 44 : size === "cover" ? 28 : 24

    signal activated(int index)
    signal focusRequested(int index)

    function nav(a: string): bool {
        if (a === "left" && root.current > 0) {
            root.current--;
            return true;
        }
        if (a === "right" && root.current < root.count - 1) {
            root.current++;
            return true;
        }
        if (a === "accept") {
            root.activated(root.current);
            return true;
        }
        return a === "left" || a === "right";
    }

    onCountChanged: if (current >= count) current = Math.max(0, count - 1)

    // The list reorders (what you just watched moves to the front): the focus goes with it.
    property string currentKey: ""
    function keyOf(x: var): string {
        return x ? String(x.type ?? "") + ":" + String(x.id ?? x.title ?? "") : "";
    }
    onCurrentChanged: root.currentKey = root.keyOf(root.items[root.current])
    onItemsChanged: {
        const i = root.currentKey ? root.items.findIndex(x => root.keyOf(x) === root.currentKey) : -1;
        if (i >= 0 && i !== root.current)
            root.current = i;
        else
            root.currentKey = root.keyOf(root.items[root.current]);
    }

    implicitHeight: heading.height + titleGap + tileSize.height + 20

    Row {
        id: heading

        x: 96
        spacing: 12

        TText {
            text: root.title
            font.pixelSize: root.size === "cover" ? 26 : 24
            font.weight: 600
        }

        TText {
            anchors.baseline: parent.children[0].baseline
            visible: root.subtitle !== ""
            text: root.subtitle
            font.pixelSize: 16
            color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
        }
    }

    ListView {
        id: list

        y: heading.height + root.titleGap
        width: parent.width
        height: root.tileSize.height + 20
        topMargin: 10
        orientation: ListView.Horizontal
        spacing: root.spacing
        leftMargin: 96
        rightMargin: 96
        interactive: true
        boundsBehavior: Flickable.StopAtBounds
        currentIndex: root.current
        highlightFollowsCurrentItem: true
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: 96
        preferredHighlightEnd: width - 96
        highlightMoveDuration: 380
        highlightMoveVelocity: -1
        cacheBuffer: 1200
        model: root.count

        delegate: Tile {
            id: tile

            required property int index
            readonly property bool isAdd: index >= root.items.length
            readonly property var item: isAdd ? null : root.items[index]
            readonly property bool open: root.mixed && focused && !isAdd && !!item.wideCover

            y: 10
            width: open ? Math.round(root.tileSize.height * 16 / 9) : root.tileSize.width
            height: root.tileSize.height
            focusScale: root.mixed ? 1 : root.size === "landscape" ? 1.06 : 1.1
            sourceWidth: root.mixed ? Math.round(root.tileSize.height * 16 / 9) : width

            Behavior on width {
                enabled: root.mixed
                NumberAnimation {
                    duration: 420
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
                }
            }
            dashed: isAdd
            title: isAdd ? root.addLabel : (item.title || "")
            cover: isAdd ? "" : (root.size === "wide" || root.size === "landscape" || tile.open ? (item.wideCover || item.hero || item.cover || "") : (item.cover || ""))
            icon: isAdd ? "" : (item.icon || "")
            badge: isAdd ? "" : (item.badge || "")
            tag: isAdd ? "" : (item.tag || "")
            from: isAdd ? null : (item.from ?? null)
            progress: isAdd ? 0 : (item.progress || 0)
            showTitle: isAdd ? false : (item.alwaysTitle || noPicture)
            focused: root.active && root.current === index
            held: root.held
            pixelScale: root.pixelScale
            onHovered: root.focusRequested(index)
            onClicked: {
                root.focusRequested(index);
                root.activated(index);
            }
        }
    }
}
