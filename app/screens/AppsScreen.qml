import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.services
import qs.components
import qs.ui

// Apps (Apps.dc.html): categories with counts on the left; on the right a card for the
// focused app (category, desktop or Waydroid, how well it works with a controller) above
// a 6-column grid. A opens the app full screen on the TV, ≡ is Favorite · Pin to Home ·
// Hide on TV, Y searches.
Item {
    id: root

    property real pixelScale: 1
    property bool active

    signal search

    readonly property string backdrop: ""
    readonly property var headerItems: Shared.defaultHeader

    property string category: Apps.count("favorites") > 0 ? "favorites" : "all"
    // "cats" or "grid"
    property string zone: "grid"
    property int index: 0
    // The options menu over the focused app.
    property bool menuOpen: false
    property int menuIndex: 0
    property string toast: ""

    readonly property var shownCategories: Apps.categories.filter(c => c.key === "favorites" || c.key === "all" || c.key === root.category || Apps.count(c.key) > 0)
    readonly property int catIndex: Math.max(0, shownCategories.findIndex(c => c.key === category))
    readonly property var apps: Apps.list(category)
    readonly property var focused: apps.length ? apps[Math.min(index, apps.length - 1)] : null

    readonly property var menu: {
        const a = root.focused;
        if (!a)
            return [];
        return [
            { id: "favourite", icon: a.favourite ? "favorite" : "favorite_border", label: a.favouriteByRegex ? qsTr("Favorite (set by a launcher rule)") : a.favourite ? qsTr("Remove from Favorites") : qsTr("Add to Favorites"), enabled: !a.favouriteByRegex },
            { id: "pin", icon: "push_pin", label: a.pinned ? qsTr("Unpin from Home") : qsTr("Pin to Home"), enabled: true },
            { id: "hide", icon: "visibility_off", label: qsTr("Hide on TV"), enabled: true }
        ];
    }

    readonly property var hints: menuOpen ? [
        { button: "accept", label: qsTr("Select") },
        { button: "back", label: qsTr("Close") }
    ] : focused && zone === "grid" ? [
        { button: "accept", label: TvConfig.data.appsFullscreen ? qsTr("Open fullscreen") : qsTr("Open") },
        { button: "options", label: qsTr("Favorite · Pin to Home · Hide on TV") },
        { button: "details", label: qsTr("Search") }
    ] : [
        { button: "accept", label: qsTr("Select") },
        { button: "details", label: qsTr("Search") },
        { button: "back", label: qsTr("Back") }
    ]

    onAppsChanged: if (index >= apps.length) index = Math.max(0, apps.length - 1)
    onActiveChanged: if (!active) menuOpen = false
    onCategoryChanged: {
        index = 0;
        menuOpen = false;
    }

    function setCategory(i: int): void {
        const c = root.shownCategories[Math.max(0, Math.min(root.shownCategories.length - 1, i))];
        if (c)
            root.category = c.key;
    }

    function say(t: string): void {
        root.toast = t;
        toastTimer.restart();
    }

    function runMenu(id: string): void {
        const a = root.focused;
        if (!a)
            return;
        root.menuOpen = false;
        if (id === "favourite" && !a.favouriteByRegex) {
            Apps.setFavourite(a, !a.favourite);
            root.say(a.favourite ? qsTr("%1 removed from Favorites").arg(a.title) : qsTr("%1 added to Favorites, here and in the launcher").arg(a.title));
        } else if (id === "pin") {
            Apps.setPinned(a, !a.pinned);
            root.say(a.pinned ? qsTr("%1 unpinned from Home").arg(a.title) : qsTr("%1 pinned to Home").arg(a.title));
        } else if (id === "hide") {
            Apps.setHidden(a, true);
            root.say(qsTr("%1 is hidden on TV. Bring it back from Settings.").arg(a.title));
        }
    }

    function nav(a: string): bool {
        const cols = 6;
        if (root.menuOpen) {
            switch (a) {
            case "up":
                root.menuIndex = Math.max(0, root.menuIndex - 1);
                return true;
            case "down":
                root.menuIndex = Math.min(root.menu.length - 1, root.menuIndex + 1);
                return true;
            case "accept":
                if (root.menu[root.menuIndex]?.enabled)
                    root.runMenu(root.menu[root.menuIndex].id);
                return true;
            case "back":
            case "options":
                root.menuOpen = false;
                return true;
            }
            return true;
        }
        if (a === "details") {
            root.search();
            return true;
        }
        if (root.zone === "cats") {
            switch (a) {
            case "up":
                if (root.catIndex === 0)
                    return false;
                root.setCategory(root.catIndex - 1);
                return true;
            case "down":
                root.setCategory(root.catIndex + 1);
                return true;
            case "right":
            case "accept":
                if (root.apps.length)
                    root.zone = "grid";
                return true;
            case "left":
                return true;
            }
            return false;
        }
        switch (a) {
        case "left":
            if (root.index % cols > 0)
                root.index--;
            else
                root.zone = "cats";
            return true;
        case "right":
            if (root.index % cols < cols - 1 && root.index < root.apps.length - 1)
                root.index++;
            return true;
        case "up":
            if (root.index >= cols) {
                root.index -= cols;
                return true;
            }
            return false;
        case "down":
            if (root.index + cols < root.apps.length)
                root.index += cols;
            else if (Math.floor(root.index / cols) < Math.floor((root.apps.length - 1) / cols))
                root.index = root.apps.length - 1;
            return true;
        case "accept":
            Apps.launch(root.focused);
            return true;
        case "options":
            if (root.focused) {
                root.menuIndex = 0;
                root.menuOpen = true;
            }
            return true;
        case "back":
            root.zone = "cats";
            return true;
        }
        return false;
    }

    // An app's icon, or its first letter on a colour when it has none.
    component AppIcon: Item {
        id: ic

        property var app
        property real size: 68
        property real pixelScale: 1

        width: size
        height: size

        Rectangle {
            anchors.fill: parent
            radius: ic.size * 0.29
            visible: img.status !== Image.Ready
            color: ic.app?.colour ?? "#888"

            TText {
                anchors.centerIn: parent
                text: ic.app?.mono ?? ""
                font.pixelSize: ic.size * 0.42
                font.weight: 700
                color: "#0b0d16"
            }
        }

        Image {
            id: img

            anchors.fill: parent
            source: ic.app?.icon ?? ""
            sourceSize.width: Math.ceil(ic.size * 1.1 * ic.pixelScale)
            sourceSize.height: Math.ceil(ic.size * 1.1 * ic.pixelScale)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
            mipmap: true
        }
    }

    // Categories
    Column {
        x: 96
        y: 176
        width: 340
        spacing: 6

        Repeater {
            model: root.shownCategories

            Rectangle {
                id: cat

                required property var modelData
                required property int index
                readonly property bool chosen: root.category === modelData.key

                width: 340
                height: 52
                radius: 26
                color: chosen ? Colours.palette.m3secondaryContainer : "transparent"

                Behavior on color {
                    CAnim {}
                }

                FocusRing {
                    anchors.fill: parent
                    radius: height / 2
                    shown: root.active && TvState.zone === "content" && root.zone === "cats" && cat.chosen && !root.menuOpen
                }

                TText {
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: cat.modelData.label
                    font.pixelSize: 20
                    font.weight: cat.chosen ? 600 : 400
                    color: cat.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                }

                TText {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: Apps.count(cat.modelData.key)
                    font.pixelSize: 16
                    opacity: 0.75
                    color: cat.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.category = cat.modelData.key;
                        root.zone = "cats";
                        TvState.zone = "content";
                    }
                }
            }
        }
    }

    // The focused app
    Rectangle {
        id: card

        x: 500
        y: 176
        width: 1324
        height: 116
        radius: 28
        color: Colours.palette.m3surfaceContainer
        visible: root.focused !== null

        AppIcon {
            x: 28
            anchors.verticalCenter: parent.verticalCenter
            app: root.focused
            size: 72
            pixelScale: root.pixelScale
        }

        Column {
            x: 28 + 72 + 22
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - ctrlChip.width - 28 - 22
            spacing: 6

            TText {
                width: parent.width
                elide: Text.ElideRight
                animate: true
                text: root.focused?.title ?? ""
                font.pixelSize: 30
                font.weight: 700
            }

            TText {
                width: parent.width
                elide: Text.ElideRight
                animate: true
                text: root.focused ? [root.focused.categoryLabel, root.focused.fromLabel].concat(root.focused.favourite ? [qsTr("Favorite")] : []).concat(root.focused.pinned ? [qsTr("Pinned to Home")] : []).join(" · ") : ""
                font.pixelSize: 17
                color: Qt.alpha(Colours.palette.m3onSurface, 0.72)
            }
        }

        Rectangle {
            id: ctrlChip

            readonly property int level: root.focused?.controller ?? 0

            anchors.right: parent.right
            anchors.rightMargin: 28
            anchors.verticalCenter: parent.verticalCenter
            width: ctrlText.implicitWidth + 32
            height: ctrlText.implicitHeight + 18
            radius: height / 2
            color: level === 2 ? "#1f5a28" : level === 1 ? "#594400" : Qt.alpha(Colours.palette.m3onSurface, 0.1)

            TText {
                id: ctrlText

                anchors.centerIn: parent
                animate: true
                text: root.focused?.controllerLabel ?? ""
                font.pixelSize: 16
                font.weight: 600
                color: ctrlChip.level === 2 ? "#aaf5a3" : ctrlChip.level === 1 ? "#ffdf9e" : Colours.palette.m3onSurface
            }
        }
    }

    // Nothing in this category
    Column {
        x: 500
        y: 200
        spacing: 12
        visible: root.apps.length === 0

        TText {
            text: root.category === "favorites" ? qsTr("No favorites yet") : qsTr("Nothing here")
            font.pixelSize: 44
            font.weight: 700
        }

        TText {
            width: 1100
            wrapMode: Text.Wrap
            text: root.category === "favorites" ? qsTr("Press ≡ on an app and choose Add to Favorites. Favorites are shared with the desktop launcher.") : Apps.hiddenCount > 0 ? qsTr("Apps you hide on TV can be brought back from Settings.") : ""
            font.pixelSize: 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
        }
    }

    GridView {
        id: grid

        readonly property int cols: 6
        readonly property real gap: 22

        x: 500 - 18
        y: 176 + 116 + 26 - 18
        width: 18 + cols * cellWidth + 18
        height: 1080 - y - 100
        clip: true
        leftMargin: 18
        topMargin: 18
        cellWidth: (1324 + gap) / cols
        cellHeight: 168 + gap
        interactive: false
        highlightFollowsCurrentItem: false
        currentIndex: root.index
        model: root.apps.length
        cacheBuffer: 600

        onCurrentIndexChanged: positionTimer.restart()

        Timer {
            id: positionTimer

            interval: 1
            onTriggered: {
                const row = Math.floor(grid.currentIndex / grid.cols);
                const rowTop = row * grid.cellHeight - grid.topMargin;
                const visibleRows = Math.floor((grid.height - grid.topMargin) / grid.cellHeight);
                let target = grid.contentY;
                if (rowTop < grid.contentY + grid.topMargin)
                    target = rowTop;
                else if (rowTop + grid.cellHeight > grid.contentY + grid.height - grid.topMargin)
                    target = (row - visibleRows + 1) * grid.cellHeight - grid.topMargin;
                scroll.to = Math.max(-grid.topMargin, target);
                scroll.restart();
            }
        }

        NumberAnimation {
            id: scroll

            target: grid
            property: "contentY"
            duration: 340
            easing.type: Easing.OutCubic
        }

        delegate: Item {
            id: cell

            required property int index
            readonly property var app: root.apps[index] ?? null
            readonly property bool on: root.active && TvState.zone === "content" && root.zone === "grid" && root.index === index

            width: grid.cellWidth
            height: grid.cellHeight
            z: on ? 2 : 0

            Item {
                width: cell.width - grid.gap
                height: 168
                scale: cell.on ? 1.07 : 1

                Behavior on scale {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                RectangularShadow {
                    anchors.fill: parent
                    radius: 26
                    visible: cell.on
                    offset.y: 18
                    blur: 40
                    color: Qt.rgba(0, 0, 0, 0.55)
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 26
                    color: cell.on ? Colours.palette.m3surfaceContainerHigh : Qt.alpha(Colours.palette.m3surfaceContainer, 0.85)

                    Behavior on color {
                        CAnim {}
                    }
                }

                FocusRing {
                    anchors.fill: parent
                    radius: 30
                    shown: cell.on && !root.menuOpen
                }

                Column {
                    anchors.centerIn: parent
                    width: parent.width - 24
                    spacing: 14

                    AppIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        app: cell.app
                        size: 68
                        pixelScale: root.pixelScale
                    }

                    TText {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: cell.app?.title ?? ""
                        font.pixelSize: 18
                        font.weight: 500
                        lineHeight: 1.15
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }

                Symbol {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    visible: cell.app?.pinned ?? false
                    text: "push_pin"
                    size: 18
                    fill: 1
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: {
                        if (root.menuOpen)
                            return;
                        root.index = cell.index;
                        root.zone = "grid";
                        TvState.zone = "content";
                    }
                    onClicked: {
                        root.index = cell.index;
                        root.zone = "grid";
                        Apps.launch(cell.app);
                    }
                }
            }
        }
    }

    // Options: Favorite · Pin to Home · Hide on TV
    Rectangle {
        id: menuPanel

        x: 1824 - width
        y: 176 + 116 + 26
        width: 460
        height: menuCol.implicitHeight + 28
        radius: 28
        color: Colours.palette.m3surfaceContainerHigh
        opacity: root.menuOpen ? 1 : 0
        visible: opacity > 0
        scale: root.menuOpen ? 1 : 0.96
        transformOrigin: Item.TopRight
        z: 10

        Behavior on opacity {
            NumberAnimation {
                duration: 180
            }
        }
        Behavior on scale {
            Anim {
                type: Anim.FastSpatial
            }
        }

        RectangularShadow {
            anchors.fill: parent
            z: -1
            radius: 28
            offset.y: 20
            blur: 50
            color: Qt.rgba(0, 0, 0, 0.6)
        }

        Column {
            id: menuCol

            x: 14
            y: 14
            width: parent.width - 28
            spacing: 4

            TText {
                leftPadding: 18
                topPadding: 8
                bottomPadding: 8
                width: parent.width
                elide: Text.ElideRight
                animate: true
                text: root.focused?.title ?? ""
                font.pixelSize: 18
                font.weight: 600
                color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
            }

            Repeater {
                model: root.menu

                Rectangle {
                    id: mi

                    required property var modelData
                    required property int index
                    readonly property bool on: root.menuIndex === index

                    width: menuCol.width
                    height: 58
                    radius: 20
                    color: on ? Colours.palette.m3secondaryContainer : "transparent"
                    opacity: modelData.enabled ? 1 : 0.5

                    Behavior on color {
                        CAnim {}
                    }

                    Row {
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 16

                        Symbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: mi.modelData.icon
                            size: 24
                            color: mi.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: mi.modelData.label
                            font.pixelSize: 20
                            font.weight: mi.on ? 600 : 400
                            color: mi.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.menuIndex = mi.index
                        onClicked: if (mi.modelData.enabled) root.runMenu(mi.modelData.id)
                    }
                }
            }
        }
    }

    // What just changed.
    Rectangle {
        x: 96
        y: 1080 - 34 - height
        width: toastText.implicitWidth + 44
        height: 48
        radius: 24
        color: Colours.palette.m3surfaceContainerHigh
        opacity: root.toast !== "" && toastTimer.running ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 220
            }
        }

        TText {
            id: toastText

            anchors.centerIn: parent
            text: root.toast
            font.pixelSize: 18
        }
    }

    Timer {
        id: toastTimer

        interval: 3200
    }
}
