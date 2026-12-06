import QtQuick
import qs.services
import qs.components
import qs.ui

// Games: one library for every source. Sources are filters (All · Installed · Favorites ·
// Source ▾), not tabs. "Recently played" first, then a row for each connected source.
Item {
    id: root

    property real pixelScale: 1
    property bool active

    signal openDetails(var item)
    signal play(var item)
    signal secondary(var item)
    signal more(var item)
    signal addGame

    // all | installed | favorites
    property string filter: "all"
    // "" (every source) | steam | atlauncher | shortcut
    property string source: ""

    readonly property var favorites: TvConfig.data.favorites ?? []

    function card(g: var): var {
        return Object.assign(Shared.gameCard(g), { badge: "" });
    }

    function keep(g: var): bool {
        if (root.filter === "installed" && !g.installed)
            return false;
        if (root.filter === "favorites" && root.favorites.indexOf(g.id) < 0)
            return false;
        return root.source === "" || g.source === root.source;
    }

    readonly property var rows: {
        const out = [];
        const recent = Library.recentGames.filter(keep).slice(0, 20);
        if (recent.length)
            out.push({ key: "recent", title: qsTr("Recently played"), size: "small", items: recent.map(g => root.card(g)) });
        const steam = Library.bySource("steam").filter(keep);
        if (Library.sources.steam?.available && (root.source === "" || root.source === "steam") && steam.length)
            out.push({ key: "steam", title: "Steam", size: "small", items: steam.map(g => root.card(g)) });
        const atl = Library.bySource("atlauncher").filter(keep);
        if (Library.sources.atlauncher?.available && (root.source === "" || root.source === "atlauncher"))
            out.push({ key: "atlauncher", title: "ATLauncher", size: "wide", items: atl.map(g => root.card(g)) });
        if (root.source === "" || root.source === "shortcut")
            out.push({ key: "shortcut", title: qsTr("Your shortcuts"), size: "wide", add: qsTr("+ Add a game"), items: Library.bySource("shortcut").filter(keep).map(g => root.card(g)) });
        return out;
    }

    // -1: the filter chips at the top.
    property int rowIndex: 0
    property int chipIndex: 0
    readonly property int rowShown: Math.max(0, Math.min(rowIndex, rows.length - 1))
    readonly property var currentRow: rows[rowShown] ?? null
    readonly property Item currentRowItem: rowRepeater.count > 0 ? rowRepeater.itemAt(rowShown) : null
    readonly property var focused: currentRowItem?.currentItem ?? null
    readonly property string backdrop: focused ? (focused.hero || focused.cover || "") : ""

    onRowsChanged: if (rowIndex >= rows.length) rowIndex = Math.max(0, rows.length - 1)

    readonly property string sourceText: root.source === "" ? qsTr("Source") : Library.sourceLabel(root.source)
    readonly property var chips: [
        { id: "all", type: "chip", label: qsTr("All") + "  " + Library.games.length, selected: root.filter === "all" },
        { id: "installed", type: "chip", label: qsTr("Installed"), selected: root.filter === "installed" },
        { id: "favorites", type: "chip", label: qsTr("Favorites"), selected: root.filter === "favorites" },
        { id: "source", type: "chip", label: root.sourceText + " ▾", selected: root.source !== "" }
    ]

    readonly property var hints: [
        { button: "accept", label: root.focused ? root.focused.cta : qsTr("Select") },
        { button: "details", label: root.focused?.secondary?.label ?? qsTr("Details") },
        { button: "options", label: qsTr("Options") },
        { button: "back", label: qsTr("Back") }
    ]

    function headerAction(id: string): void {
        if (id === "source") {
            const order = [""].concat(["steam", "atlauncher", "shortcut"].filter(s => s === "shortcut" || Library.sources[s]?.available));
            root.source = order[(order.indexOf(root.source) + 1) % order.length];
        } else {
            root.filter = id;
        }
        root.rowIndex = 0;
    }

    function nav(a: string): bool {
        if (root.rowIndex < 0) {
            switch (a) {
            case "left":
                root.chipIndex = Math.max(0, root.chipIndex - 1);
                return true;
            case "right":
                root.chipIndex = Math.min(root.chips.length - 1, root.chipIndex + 1);
                return true;
            case "accept":
                root.headerAction(root.chips[root.chipIndex].id);
                root.rowIndex = -1;
                return true;
            case "down":
                if (root.rows.length)
                    root.rowIndex = 0;
                return true;
            }
            return false;
        }
        const row = root.currentRowItem;
        if (!row)
            return false;
        if (a === "up") {
            if (root.rowIndex > 0)
                root.rowIndex--;
            else
                root.rowIndex = -1;
            return true;
        }
        if (a === "down") {
            if (root.rowIndex < root.rows.length - 1)
                root.rowIndex++;
            return true;
        }
        if (a === "accept") {
            activate(row.current);
            return true;
        }
        if (a === "details" && root.focused) {
            if (root.focused.secondary)
                root.secondary(root.focused);
            else
                root.openDetails(root.focused);
            return true;
        }
        if (a === "options" && root.focused) {
            root.more(root.focused);
            return true;
        }
        if (a === "x" && root.focused) {
            root.openDetails(root.focused);
            return true;
        }
        return row.nav(a);
    }

    function activate(i: int): void {
        const row = root.currentRow;
        if (!row)
            return;
        if (i >= row.items.length)
            root.addGame();
        else
            root.play(row.items[i]);
    }

    // Filters.
    Row {
        x: 96
        y: 118
        spacing: 12

        Repeater {
            model: root.chips

            Item {
                id: chip

                required property var modelData
                required property int index

                width: chipText.implicitWidth + 40
                height: 46

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: chip.modelData.selected ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, chipArea.containsMouse ? 0.14 : 0.08)

                    Behavior on color {
                        CAnim {}
                    }
                }

                FocusRing {
                    anchors.fill: parent
                    radius: height / 2
                    shown: root.active && TvState.zone === "content" && root.rowIndex === -1 && root.chipIndex === chip.index
                }

                TText {
                    id: chipText

                    anchors.centerIn: parent
                    text: chip.modelData.label ?? ""
                    font.pixelSize: 18
                    font.weight: 500
                    color: chip.modelData.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                }

                MouseArea {
                    id: chipArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.chipIndex = chip.index;
                        root.headerAction(chip.modelData.id);
                        TvState.zone = "content";
                    }
                }
            }
        }
    }

    Hero {
        x: 96
        y: 190
        width: 900
        titleSize: 80
        chipSize: 15
        buttonSize: 20
        descriptionLines: 0
        kind: root.focused ? qsTr("Game") : ""
        source: root.focused?.sourceLabel ?? ""
        title: root.focused?.title ?? (root.currentRow?.add ? qsTr("Add a game") : qsTr("No games here yet"))
        meta: root.focused?.meta ?? (root.currentRow?.add ? qsTr("Anything with a launch command, with its own cover and backdrop.") : qsTr("Try another filter."))
        description: ""
        primaryText: root.focused?.cta ?? (root.currentRow?.add ? qsTr("Add") : "")
        secondaryText: root.focused?.secondary?.label ?? (root.focused ? qsTr("Details") : "")
        showMore: root.focused !== null
        onPrimary: root.activate(root.currentRowItem?.current ?? 0)
        onSecondary: {
            if (root.focused?.secondary)
                root.secondary(root.focused);
            else if (root.focused)
                root.openDetails(root.focused);
        }
        onMore: if (root.focused) root.more(root.focused)
    }

    // The rows scroll up so the focused one sits in the lower half.
    Item {
        id: viewport

        y: 520
        width: parent.width
        height: parent.height - y - TvState.bottomInset
        clip: true

        Column {
            id: rowsColumn

            y: 16 - root.rowOffset(root.rowIndex)
            width: parent.width
            spacing: 26

            Behavior on y {
                Anim {
                    type: Anim.DefaultSpatial
                }
            }

            Repeater {
                id: rowRepeater

                model: root.rows

                TileRow {
                    required property var modelData
                    required property int index

                    width: rowsColumn.width
                    title: modelData.title
                    subtitle: modelData.key === "atlauncher" && modelData.items.length === 0 ? qsTr("no instances yet") : ""
                    size: modelData.size
                    items: modelData.items
                    addLabel: modelData.add ?? ""
                    active: root.active && TvState.zone === "content" && root.rowIndex === index
                    pixelScale: root.pixelScale
                    // Rows scrolled up under the hero fade out.
                    opacity: y + rowsColumn.y < -40 ? 0 : 1
                    onActivated: i => root.activate(i)
                    onFocusRequested: i => {
                        root.rowIndex = index;
                        current = i;
                        TvState.zone = "content";
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 250
                        }
                    }
                }
            }
        }
    }

    function rowOffset(i: int): real {
        // Scroll just enough for the focused row to sit fully above the button hints.
        let bottom = 16;
        for (let k = 0; k <= i && k < rowRepeater.count; k++)
            bottom += (rowRepeater.itemAt(k)?.height ?? 0) + (k > 0 ? rowsColumn.spacing : 0);
        return Math.max(0, bottom - (viewport.height - (TvState.bottomInset > 0 ? 12 : 70)));
    }
}
