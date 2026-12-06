import QtQuick
import qs.services
import qs.components

// The navigation bar: one pill with everything on it, icons only. Home is the raised
// circle in the middle; the tabs sit either side of it (Games, Watch | Music, Apps), and
// the ends hold you and the system (Profile, Search | Settings, Leave). LB / RB tips sit
// outside the ends. It goes centre bottom (default), top, left or right (Settings).
//
// The current tab wears a pill that stretches across to the next tab when it changes
// (its leading edge leaves first and the trailing edge catches up) and melts into the
// Home circle when Home is chosen. Icons are outlined, and filled when chosen.
Item {
    id: root

    readonly property string position: ["top", "bottom", "left", "right"].indexOf(TvConfig.data.navPosition) >= 0 ? TvConfig.data.navPosition : "bottom"
    readonly property bool vertical: position === "left" || position === "right"

    readonly property real cell: 56
    readonly property real thickness: 68
    readonly property real homeSize: 84

    readonly property var items: [
        { id: "profile", kind: "profile" },
        { id: "search", kind: "action", icon: "search" },
        { id: "div1", kind: "divider" },
        { id: "games", kind: "tab", tab: 1, icon: "sports_esports" },
        { id: "watch", kind: "tab", tab: 2, icon: "smart_display" },
        { id: "home", kind: "home", tab: 0, icon: "home" },
        { id: "music", kind: "tab", tab: 3, icon: "music_note" },
        { id: "apps", kind: "tab", tab: 4, icon: "apps" },
        { id: "div2", kind: "divider" },
        { id: "settings", kind: "action", icon: "settings" },
        { id: "exit", kind: "action", icon: "power_settings_new" }
    ]
    readonly property var focusables: items.filter(i => i.kind !== "divider")
    // LB / RB walk the tabs in the order they sit on the bar.
    readonly property var tabOrder: [1, 2, 0, 3, 4]

    property int index: focusIndexOfTab(TvState.tab)
    readonly property bool active: TvState.zone === "header"
    readonly property string focusedId: active ? (focusables[index]?.id ?? "") : ""

    signal action(string id)

    function focusIndexOfTab(t: int): int {
        return root.focusables.findIndex(i => i.tab === t);
    }

    function stepTab(d: int): void {
        const i = root.tabOrder.indexOf(TvState.tab);
        TvState.setTab(root.tabOrder[(i + d + root.tabOrder.length) % root.tabOrder.length]);
    }

    function hover(id: string): void {
        const i = root.focusables.findIndex(f => f.id === id);
        if (i < 0)
            return;
        settle.stop();
        TvState.zone = "header";
        root.index = i;
    }

    function activate(id: string): void {
        const it = root.focusables.find(i => i.id === id);
        if (!it)
            return;
        if (it.tab !== undefined) {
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
            const n = Math.max(0, Math.min(root.focusables.length - 1, root.index + (a === next ? 1 : -1)));
            root.index = n;
            // A tab opens once the focus rests on it, so passing over tabs on the
            // way to Search or Settings doesn't flip through them.
            if (root.focusables[n].tab !== undefined)
                settle.restart();
            else
                settle.stop();
            return true;
        }
        switch (a) {
        case root.awayKey:
            {
                settle.stop();
                const t = root.focusables[root.index]?.tab;
                if (t !== undefined)
                    TvState.setTab(t);
                TvState.zone = "content";
                return true;
            }
        case "accept":
            settle.stop();
            root.activate(root.focusables[root.index].id);
            return true;
        case "back":
            if (TvState.tab !== 0) {
                TvState.setTab(0);
                root.index = root.focusIndexOfTab(0);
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
            const t = root.focusables[root.index]?.tab;
            if (t !== undefined && root.active)
                TvState.setTab(t);
        }
    }

    Connections {
        target: TvState

        function onZoneChanged(): void {
            if (TvState.zone === "header")
                root.index = root.focusIndexOfTab(TvState.tab);
        }

        function onTabChanged(): void {
            if (root.focusables[root.index]?.tab !== undefined || !root.active)
                root.index = root.focusIndexOfTab(TvState.tab);
        }
    }

    // ------------------------------------------------------------------ layout

    width: vertical ? homeSize : outer.width
    height: vertical ? outer.height : homeSize

    Grid {
        id: outer

        anchors.centerIn: parent
        columns: root.vertical ? 1 : 3
        rows: root.vertical ? 3 : 1
        columnSpacing: 18
        rowSpacing: 18
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        // LB on the left (or above), RB on the right (or below).
        ButtonGlyph {
            button: "prevTab"
            filled: false
            size: 30
            tint: Qt.alpha(Colours.palette.m3onSurface, 0.75)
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

            width: root.vertical ? root.thickness : cells.width + 20
            height: root.vertical ? cells.height + 20 : root.thickness

            // The pill.
            Rectangle {
                anchors.fill: parent
                radius: root.thickness / 2
                color: Qt.alpha(Colours.palette.m3surfaceContainer, 0.92)
                border.width: 1
                border.color: Qt.alpha(Colours.palette.m3onSurface, 0.06)
            }

            // The current tab's pill (not Home: Home's circle fills instead).
            Rectangle {
                id: ind

                property real a: 0
                property real b: 0
                property bool forward: true
                readonly property bool onHome: TvState.tab === 0

                function retarget(): void {
                    const c = cellRep.itemAt(root.items.findIndex(i => i.tab === TvState.tab));
                    if (!c)
                        return;
                    const p = c.mapToItem(bar, 0, 0);
                    const s = root.vertical ? p.y : p.x;
                    const e = s + (root.vertical ? c.height : c.width);
                    if (ind.onHome) {
                        // Shrinks into the middle of the circle.
                        const mid = (s + e) / 2;
                        ind.forward = mid > ind.a;
                        ind.a = mid;
                        ind.b = mid;
                    } else {
                        ind.forward = s > ind.a;
                        ind.a = s + 2;
                        ind.b = e - 2;
                    }
                }

                x: root.vertical ? (bar.width - width) / 2 : a
                y: root.vertical ? a : (bar.height - height) / 2
                width: root.vertical ? 50 : Math.max(0, b - a)
                height: root.vertical ? Math.max(0, b - a) : 50
                radius: 25
                color: Colours.palette.m3secondaryContainer
                opacity: onHome ? 0 : 1

                // The leading edge goes first, the trailing one follows: a stretch.
                Behavior on a {
                    NumberAnimation {
                        duration: ind.forward ? 460 : 260
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on b {
                    NumberAnimation {
                        duration: ind.forward ? 260 : 460
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: 300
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
                spacing: 4
                horizontalItemAlignment: Grid.AlignHCenter
                verticalItemAlignment: Grid.AlignVCenter

                Repeater {
                    id: cellRep

                    model: root.items

                    Item {
                        id: c

                        required property var modelData
                        readonly property bool divider: modelData.kind === "divider"
                        readonly property bool home: modelData.kind === "home"
                        readonly property bool chosen: modelData.tab !== undefined && TvState.tab === modelData.tab
                        readonly property bool focused: root.focusedId === modelData.id

                        width: divider ? (root.vertical ? 30 : 18) : home ? root.homeSize : root.cell
                        height: divider ? (root.vertical ? 18 : 30) : home ? root.homeSize : root.cell

                        // A short rule between the groups.
                        Rectangle {
                            visible: c.divider
                            anchors.centerIn: parent
                            width: root.vertical ? 22 : 2
                            height: root.vertical ? 2 : 22
                            radius: 1
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.18)
                        }

                        // Home: a raised circle, notched into the pill by a ring of the
                        // pill's colour. It fills when Home is the current tab.
                        Rectangle {
                            visible: c.home
                            anchors.centerIn: parent
                            width: root.homeSize + 12
                            height: width
                            radius: width / 2
                            color: Colours.palette.m3surfaceContainer
                        }

                        Rectangle {
                            id: homeDisc

                            visible: c.home
                            anchors.centerIn: parent
                            width: root.homeSize
                            height: width
                            radius: width / 2
                            color: c.chosen ? Colours.palette.m3primary : Colours.palette.m3surfaceContainerHighest
                            scale: c.chosen ? 1 : 0.9

                            Behavior on color {
                                CAnim {}
                            }
                            Behavior on scale {
                                Anim {
                                    type: Anim.FastSpatial
                                }
                            }
                        }

                        // Hover.
                        Rectangle {
                            visible: !c.divider && !c.home && !c.chosen && area.containsMouse
                            anchors.centerIn: parent
                            width: 48
                            height: 48
                            radius: 24
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.08)
                        }

                        // The icon: outlined, filled when chosen (crossfaded, never warped:
                        // drawn as curves at 3x and scaled down).
                        Item {
                            id: icon

                            readonly property real px: c.home ? 36 : 28
                            readonly property real fill: c.chosen ? 1 : 0

                            visible: !c.divider && c.modelData.kind !== "profile"
                            anchors.centerIn: parent
                            width: px
                            height: px
                            scale: c.home ? homeDisc.scale : 1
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
                                color: c.home ? Colours.palette.m3onSurface : Colours.palette.m3onSurfaceVariant
                            }

                            Symbol {
                                anchors.centerIn: parent
                                text: c.modelData.icon ?? ""
                                size: icon.px
                                fill: 1
                                renderType: Text.CurveRendering
                                opacity: iconFill.v
                                color: c.home ? Colours.palette.m3onPrimary : Colours.palette.m3onSecondaryContainer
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

                        ProfileAvatar {
                            id: avatar

                            // The profile picker's chosen picture flies into this spot.
                            Component.onCompleted: if (c.modelData.kind === "profile") Morph.mark("navProfile", avatar)
                            visible: c.modelData.kind === "profile"
                            // (Hidden while its picture is flying to or from here.)
                            opacity: Morph.profileFlying ? 0 : 1
                            anchors.centerIn: parent
                            width: 40
                            height: 40
                            size: 40
                            profile: Profiles.active
                        }

                        FocusRing {
                            visible: !c.divider
                            anchors.centerIn: parent
                            anchors.margins: 0
                            width: (c.home ? root.homeSize : (c.modelData.kind === "profile" ? 40 : 48)) + 8
                            height: width
                            radius: width / 2
                            shown: c.focused
                        }

                        MouseArea {
                            id: area

                            anchors.fill: parent
                            enabled: !c.divider
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            // Hovering selects, like everywhere else in TV mode (and is where
                            // a page opened from here grows out of).
                            onEntered: root.hover(c.modelData.id)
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
            filled: false
            size: 30
            tint: Qt.alpha(Colours.palette.m3onSurface, 0.75)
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
