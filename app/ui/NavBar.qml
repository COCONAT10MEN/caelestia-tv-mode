import QtQuick
import qs.services
import qs.components

// The navigation bar: Search, Games | you | Watch, Music. Every icon is a tab; your
// picture sits in the middle in its own raised circle and is Home: resting on it shows
// Home, pressing it opens your menu. The current tab wears a small pill that
// stretches across to the next one when it changes. LB / RB tips sit outside the ends.
// It goes centre bottom (default), top, left or right (Settings).
Item {
    id: root

    readonly property string position: ["top", "bottom", "left", "right"].indexOf(TvConfig.data.navPosition) >= 0 ? TvConfig.data.navPosition : "bottom"
    readonly property bool vertical: position === "left" || position === "right"

    readonly property real cell: 68
    readonly property real thickness: 88
    readonly property real meSize: 96

    readonly property var items: [
        { id: "search", tab: 4, icon: "search" },
        { id: "games", tab: 1, icon: "sports_esports" },
        { id: "profile", kind: "profile", tab: 0 },
        { id: "watch", tab: 2, icon: "smart_display" },
        { id: "music", tab: 3, icon: "music_note" }
    ]
    readonly property int meIndex: 2
    // Where LB / RB stop: every item (you included) or just the tabs.

    property int index: indexOfTab(TvState.tab)
    readonly property bool active: TvState.zone === "header"
    readonly property string focusedId: active ? (items[index]?.id ?? "") : ""

    signal action(string id)

    function indexOfTab(t: int): int {
        return root.items.findIndex(i => i.tab === t);
    }

    // LB / RB go from tab to tab (Home, your picture, included).
    function stepTab(d: int): void {
        const i = ((root.active ? root.index : root.indexOfTab(TvState.tab)) + d + root.items.length) % root.items.length;
        root.index = i;
        TvState.setTab(root.items[i].tab);
        if (root.active && TvState.zone === "header" && Input.mode !== "mouse")
            TvState.zone = "content";
    }

    function hover(id: string): void {
        const i = root.items.findIndex(f => f.id === id);
        if (i < 0)
            return;
        settle.stop();
        TvState.zone = "header";
        root.index = i;
        // Resting the pointer on your picture shows Home (it is Home).
        if (root.items[i].kind === "profile")
            settle.restart();
    }

    function activate(id: string): void {
        const it = root.items.find(i => i.id === id);
        if (!it)
            return;
        if (it.kind === "profile") {
            TvState.setTab(0);
            root.action(id);
        } else if (it.tab !== undefined) {
            TvState.setTab(it.tab);
            TvState.zone = "content";
        } else {
            root.action(id);
        }
    }

    // The direction that leaves the bar for the screen above / beside it.
    readonly property string awayKey: ({ bottom: "up", top: "down", left: "right", right: "left" })[position]
    // The direction from the screen into the bar.
    readonly property string towardKey: ({ bottom: "down", top: "up", left: "left", right: "right" })[position]

    function nav(a: string): bool {
        const prev = root.vertical ? "up" : "left";
        const next = root.vertical ? "down" : "right";
        if (a === prev || a === next) {
            const n = Math.max(0, Math.min(root.items.length - 1, root.index + (a === next ? 1 : -1)));
            root.index = n;
            // A tab opens once the focus rests on it, so passing over tabs doesn't flip
            // through them.
            if (root.items[n].tab !== undefined)
                settle.restart();
            else
                settle.stop();
            return true;
        }
        switch (a) {
        case root.awayKey:
            {
                settle.stop();
                const t = root.items[root.index]?.tab;
                if (t !== undefined)
                    TvState.setTab(t);
                TvState.zone = "content";
                return true;
            }
        case "accept":
            settle.stop();
            root.activate(root.items[root.index].id);
            return true;
        case "back":
            if (TvState.tab !== 0) {
                TvState.setTab(0);
                root.index = root.indexOfTab(0);
            } else {
                TvState.zone = "content";
            }
            return true;
        }
        return true;
    }

    Timer {
        id: settle

        interval: 260
        onTriggered: {
            const t = root.items[root.index]?.tab;
            if (t !== undefined && root.active)
                TvState.setTab(t);
        }
    }

    Connections {
        target: TvState

        function onZoneChanged(): void {
            if (TvState.zone === "header")
                root.index = root.indexOfTab(TvState.tab);
        }

        function onTabChanged(): void {
            root.index = root.indexOfTab(TvState.tab);
        }
    }

    // ------------------------------------------------------------------ layout

    width: vertical ? meSize + 8 : outer.width
    height: vertical ? outer.height : meSize + 8

    // A profile was picked: the bar rises in from its edge while the picture flies down
    // into its circle, and the circle's ring closes round it as it lands.
    property real arrival: 1

    Connections {
        target: Morph

        function onArrive(): void {
            arriveAnim.restart();
        }
    }

    NumberAnimation {
        id: arriveAnim

        target: root
        property: "arrival"
        from: 0
        to: 1
        duration: Morph.arriveMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Morph.arriveCurve
    }

    transform: Translate {
        readonly property real d: (1 - root.arrival) * 90
        x: root.position === "left" ? -d : root.position === "right" ? d : 0
        y: root.position === "bottom" ? d : root.position === "top" ? -d : 0
    }

    Grid {
        id: outer

        anchors.centerIn: parent
        columns: root.vertical ? 1 : 3
        rows: root.vertical ? 3 : 1
        columnSpacing: 18
        rowSpacing: 18
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        // LB on the left (or above), RB on the right (or below): outside the bar.
        ButtonGlyph {
            button: "prevTab"
            size: 30
            opacity: TvConfig.data.showHints ? 1 : 0

            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                onClicked: root.stepTab(-1)
            }
        }

        Item {
            id: bar

            width: root.vertical ? root.thickness : cells.width + 24
            height: root.vertical ? cells.height + 24 : root.thickness

            Component.onCompleted: Morph.mark("navBar", bar)

            // The pill, tinted with the picture's colour. Your picture's menu grows out of
            // it: the pill reaches away from the screen's edge to hold it.
            Rectangle {
                readonly property real reach: Morph.menuExtent
                readonly property real len: Morph.menuLength

                width: root.vertical ? root.thickness + reach : Math.max(bar.width, len)
                height: root.vertical ? Math.max(bar.height, len) : root.thickness + reach
                x: root.vertical ? (root.position === "right" ? bar.width - width : 0) : (bar.width - width) / 2
                y: root.vertical ? (bar.height - height) / 2 : (root.position === "bottom" ? bar.height - height : 0)
                radius: root.thickness / 2
                color: Qt.alpha(Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1)), Math.min(1, 0.94 + reach / 300))
                border.width: 1
                border.color: Qt.alpha(Colours.palette.m3primary, 0.14)
            }

            // The current tab's pill.
            Rectangle {
                id: ind

                property real a: 0
                property real b: 0
                property bool forward: true

                function retarget(): void {
                    const c = cellRep.itemAt(root.indexOfTab(TvState.tab));
                    if (!c)
                        return;
                    const p = c.mapToItem(bar, 0, 0);
                    // On Home it slides in under your circle (and is hidden by it).
                    const inset = c.me ? ((root.vertical ? c.height : c.width) - root.meSize) / 2 : 0;
                    const s = (root.vertical ? p.y : p.x) + inset;
                    const e = (root.vertical ? p.y + c.height : p.x + c.width) - inset;
                    // Hidden (under "Who's watching?" at start-up): straight to its place,
                    // a slide begun out of sight can be left half done.
                    ind.jump = !root.visible || ind.width <= 0;
                    ind.forward = s > ind.a;
                    ind.a = s + 2;
                    ind.b = e - 2;
                    ind.jump = false;
                }

                property bool jump: false

                x: root.vertical ? (bar.width - width) / 2 : a
                y: root.vertical ? a : (bar.height - height) / 2
                width: root.vertical ? 64 : Math.max(0, b - a)
                height: root.vertical ? Math.max(0, b - a) : 64
                radius: 32
                color: Colours.palette.m3primary

                // The leading edge goes first, the trailing one follows: a stretch.
                Behavior on a {
                    enabled: !ind.jump
                    NumberAnimation {
                        duration: ind.forward ? 480 : 280
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
                    }
                }
                Behavior on b {
                    enabled: !ind.jump
                    NumberAnimation {
                        duration: ind.forward ? 280 : 480
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
                    }
                }

                Connections {
                    target: TvState

                    function onTabChanged(): void {
                        Qt.callLater(ind.retarget);
                    }
                }
                Connections {
                    target: root

                    function onVerticalChanged(): void {
                        Qt.callLater(ind.retarget);
                    }

                    function onVisibleChanged(): void {
                        Qt.callLater(ind.retarget);
                    }
                }
                Component.onCompleted: Qt.callLater(() => {
                    ind.a = 0;
                    ind.retarget();
                })
            }

            Grid {
                id: cells

                anchors.centerIn: parent
                columns: root.vertical ? 1 : root.items.length
                rows: root.vertical ? root.items.length : 1
                spacing: 6
                horizontalItemAlignment: Grid.AlignHCenter
                verticalItemAlignment: Grid.AlignVCenter

                Repeater {
                    id: cellRep

                    model: root.items

                    Item {
                        id: c

                        required property var modelData
                        readonly property bool me: modelData.kind === "profile"
                        readonly property bool chosen: modelData.tab !== undefined && TvState.tab === modelData.tab
                        readonly property bool focused: root.focusedId === modelData.id
                        // The tab pill follows its tab's icon whenever the bar lays itself out
                        // (at start-up the icons are placed after the pill first looks).
                        onXChanged: if (chosen) Qt.callLater(ind.retarget)
                        onYChanged: if (chosen) Qt.callLater(ind.retarget)
                        onWidthChanged: if (chosen) Qt.callLater(ind.retarget)

                        width: me ? root.meSize + 20 : root.cell
                        height: me ? root.meSize : root.cell

                        // Hover.
                        Rectangle {
                            visible: !c.me && !c.chosen && area.containsMouse
                            anchors.centerIn: parent
                            width: 52
                            height: 52
                            radius: 26
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.08)
                        }

                        // The icon: outlined, filled when chosen (crossfaded, never warped:
                        // drawn as curves at 3x and scaled down).
                        Item {
                            id: icon

                            readonly property real px: 30
                            readonly property real fill: c.chosen ? 1 : 0

                            visible: !c.me
                            anchors.centerIn: parent
                            width: px
                            height: px
                            layer.enabled: true
                            layer.smooth: true
                            layer.mipmap: true
                            layer.textureSize: Qt.size(Math.ceil(px * 3 * TvState.pixelScale), Math.ceil(px * 3 * TvState.pixelScale))

                            Symbol {
                                anchors.centerIn: parent
                                text: c.modelData.icon ?? ""
                                size: icon.px
                                weight: 400
                                fill: 0
                                renderType: Text.CurveRendering
                                opacity: 1 - iconFill.v
                                color: Colours.palette.m3onSurfaceVariant
                            }

                            Symbol {
                                anchors.centerIn: parent
                                text: c.modelData.icon ?? ""
                                size: icon.px
                                fill: 1
                                renderType: Text.CurveRendering
                                opacity: iconFill.v
                                color: Colours.palette.m3onPrimary
                            }

                            QtObject {
                                id: iconFill

                                property real v: icon.fill

                                Behavior on v {
                                    NumberAnimation {
                                        duration: 220
                                    }
                                }
                            }
                        }

                        // You: a raised circle notched into the pill (a ring of the pill's
                        // colour), with a ring of the picture's colour round your picture.
                        Rectangle {
                            visible: c.me
                            anchors.centerIn: parent
                            width: root.meSize + 12
                            height: width
                            radius: width / 2
                            color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1))
                            scale: 0.8 + 0.2 * root.arrival
                        }

                        Rectangle {
                            id: meDisc

                            visible: c.me
                            anchors.centerIn: parent
                            width: root.meSize
                            height: width
                            radius: width / 2
                            // Your circle is Home's tab: lit in the tab pill's colour on Home,
                            // quiet on the others.
                            color: c.chosen ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurfaceVariant, 0.28)
                            scale: c.focused ? 1.04 : 1

                            // An even fade: a fast-start curve did nearly all of it at once and read as a jump.
                            Behavior on color {
                                ColorAnimation {
                                    duration: 450
                                    easing.type: Easing.InOutQuad
                                }
                            }

                            Behavior on scale {
                                Anim {
                                    type: Anim.FastSpatial
                                }
                            }

                            ProfileAvatar {
                                id: avatar

                                // The profile picker's chosen picture flies into this spot.
                                Component.onCompleted: if (c.me) {
                                    Morph.mark("navProfile", avatar);
                                    Morph.mark("me", meDisc);
                                }
                                // (Hidden while its picture is flying to or from here.)
                                opacity: Morph.profileFlying ? 0 : 1
                                anchors.centerIn: parent
                                width: root.meSize - 12
                                height: width
                                size: width
                                profile: Profiles.active
                            }
                        }

                        FocusRing {
                            anchors.centerIn: parent
                            // Round the tab's pill (or your circle), not on top of it.
                            width: (c.me ? root.meSize + 12 : 64) + 12
                            height: width
                            radius: width / 2
                            shown: c.focused
                        }

                        MouseArea {
                            id: area

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            // Hovering selects, like everywhere else in TV mode (and is where
                            // a page opened from here grows out of).
                            onEntered: if (TvConfig.data.hoverFocus) root.hover(c.modelData.id)
                            onClicked: {
                                root.hover(c.modelData.id);
                                root.activate(c.modelData.id);
                            }
                        }
                    }
                }
            }
        }

        ButtonGlyph {
            button: "nextTab"
            size: 30
            opacity: TvConfig.data.showHints ? 1 : 0

            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                onClicked: root.stepTab(1)
            }
        }
    }
}
