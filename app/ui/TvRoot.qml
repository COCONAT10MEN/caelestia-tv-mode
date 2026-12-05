import QtQuick
import Quickshell
import qs.services
import qs.components
import qs.screens

// Everything on the TV. Laid out at 1920x1080 and scaled to the output (4K included);
// text is drawn as curves and images are loaded at the real pixel size, so nothing
// blurs. Every action from the controller, keyboard or mouse comes through dispatch().
FocusScope {
    id: root

    readonly property real s: Math.min(width / 1920, height / 1080)
    readonly property real pixelScale: s * (Window.window?.devicePixelRatio ?? 1)
    readonly property var screens: [home, games, watch, apps]
    readonly property Item currentScreen: screens[TvState.tab]
    readonly property Item topPage: pageStack.children.length > 0 ? pageStack.children[pageStack.children.length - 1] : null
    readonly property string backdrop: TvState.booting ? "" : (topPage ? (topPage.backdrop ?? "") : (currentScreen?.backdrop ?? ""))

    focus: true

    onBackdropChanged: Colours.accentFrom(backdrop, false)

    // ------------------------------------------------------------------ input

    function dispatch(a: string, repeat: bool): void {
        if (TvState.leaving)
            return;
        if (a === "homeHold") {
            TvState.exit();
            return;
        }
        if (TvState.steppedAside) {
            // Over a running game only Home does anything: bring TV mode back.
            if (a === "homeTap")
                TvState.steppedAside = false;
            return;
        }
        if (TvState.booting) {
            if (a === "accept" || a === "back")
                boot.skip();
            return;
        }
        if (Launcher.starting) {
            if (a === "back")
                Launcher.cancel();
            return;
        }
        if (a === "homeTap") {
            root.closeAllPages();
            TvState.setTab(0);
            TvState.zone = "content";
            return;
        }
        if (root.topPage) {
            if (!root.topPage.nav(a) && a === "back")
                root.closePage();
            return;
        }
        if (a === "prevTab" || a === "nextTab") {
            TvState.setTab(TvState.tab + (a === "nextTab" ? 1 : -1));
            return;
        }
        if (TvState.zone === "header") {
            header.nav(a);
            return;
        }
        const scr = root.currentScreen;
        if (scr && scr.nav(a))
            return;
        if (a === "up")
            TvState.zone = "header";
        else if (a === "back") {
            if (TvState.tab !== 0)
                TvState.setTab(0);
            else
                TvState.zone = "header";
        } else if (a === "options") {
            root.openPage(settingsPage, {});
        }
    }

    Connections {
        target: Input

        function onAction(name: string, repeat: bool): void {
            root.dispatch(name, repeat);
        }
    }

    // Keyboard: arrows, Enter/Space, Esc/Backspace, Tab, Menu; hold Esc to leave.
    Keys.onPressed: event => {
        Input.usingPad = false;
        let a = "";
        switch (event.key) {
        case Qt.Key_Up: a = "up"; break;
        case Qt.Key_Down: a = "down"; break;
        case Qt.Key_Left: a = "left"; break;
        case Qt.Key_Right: a = "right"; break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space: a = "accept"; break;
        case Qt.Key_Backspace: a = "back"; break;
        case Qt.Key_Escape:
            if (!event.isAutoRepeat) {
                escHold.restart();
                a = "back";
            }
            break;
        case Qt.Key_Tab: a = "nextTab"; break;
        case Qt.Key_Backtab: a = "prevTab"; break;
        case Qt.Key_Menu:
        case Qt.Key_O: a = "options"; break;
        case Qt.Key_I:
        case Qt.Key_Y: a = "details"; break;
        case Qt.Key_X: a = "x"; break;
        case Qt.Key_Home: a = "homeTap"; break;
        case Qt.Key_PageUp: a = "prevPage"; break;
        case Qt.Key_PageDown: a = "nextPage"; break;
        }
        if (a !== "") {
            root.dispatch(a, event.isAutoRepeat);
            event.accepted = true;
        }
    }
    Keys.onReleased: event => {
        if (event.key === Qt.Key_Escape && !event.isAutoRepeat)
            escHold.stop();
    }

    Timer {
        id: escHold

        interval: 900
        onTriggered: root.dispatch("homeHold", false)
    }

    // ------------------------------------------------------------------ pages

    function openPage(comp: Component, props: var): void {
        const page = comp.createObject(pageStack, Object.assign({ pixelScale: root.pixelScale }, props ?? {}));
        if (page) {
            page.closed.connect(() => root.closePage());
        }
    }

    function closePage(): void {
        const p = root.topPage;
        if (p)
            p.dismiss();
    }

    function closeAllPages(): void {
        for (let i = pageStack.children.length - 1; i >= 0; i--)
            pageStack.children[i].dismiss();
    }

    function play(card: var): void {
        if (!card)
            return;
        if (card.type === "game") {
            if (card.item.installed === false && card.item.install)
                Quickshell.execDetached(card.item.install);
            else
                Launcher.launch(card.item, { fullscreen: false });
        }
    }

    function secondary(card: var): void {
        const s = card?.secondary;
        if (!s)
            return;
        if (s.launch)
            Launcher.launch(Object.assign({}, card.item, { id: card.item.id + ":secondary", launch: s.launch }), { loose: true });
    }

    // ------------------------------------------------------------------ layers

    Backdrop {
        anchors.fill: parent
        source: root.backdrop
        scrim: root.topPage ? (root.topPage.scrim ?? "page") : "hero"
        pixelScale: root.pixelScale
        opacity: TvState.booting ? 0 : 1
    }

    Item {
        id: canvas

        width: 1920
        height: 1080
        scale: root.s
        transformOrigin: Item.TopLeft
        x: (root.width - 1920 * root.s) / 2
        y: (root.height - 1080 * root.s) / 2
        opacity: TvState.booting ? 0 : 1

        Behavior on opacity {
            NumberAnimation {
                duration: 600
                easing.type: Easing.InOutQuad
            }
        }

        Item {
            id: tabsLayer

            anchors.fill: parent
            opacity: root.topPage ? 0 : 1
            visible: opacity > 0

            Behavior on opacity {
                NumberAnimation {
                    duration: 250
                }
            }

            Repeater {
                model: [homeComp, gamesComp, watchComp, appsComp]

                Item {
                    required property int index
                    required property var modelData
                    readonly property bool current: TvState.tab === index

                    anchors.fill: parent
                    opacity: current ? 1 : 0
                    visible: opacity > 0
                    z: current ? 1 : 0

                    transform: Translate {
                        x: parent.current ? 0 : 40

                        Behavior on x {
                            Anim {
                                type: Anim.DefaultSpatial
                            }
                        }
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 260
                            easing.type: Easing.OutCubic
                        }
                    }

                    Loader {
                        anchors.fill: parent
                        sourceComponent: parent.modelData
                    }
                }
            }

            Header {
                id: header

                width: parent.width
                rightItems: root.currentScreen?.headerItems ?? Shared.defaultHeader
                onRightAction: id => {
                    if (id === "settings")
                        root.openPage(settingsPage, {});
                    else if (id === "search")
                        root.openPage(searchPage, {});
                    else if (id === "profile")
                        root.openPage(settingsPage, { section: "profile" });
                    else if (root.currentScreen?.headerAction)
                        root.currentScreen.headerAction(id);
                }
            }

            Hints {
                anchors.right: parent.right
                anchors.rightMargin: 96
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 34
                hints: root.currentScreen?.hints ?? []
            }
        }

        Item {
            id: pageStack

            anchors.fill: parent
        }

        Hints {
            anchors.right: parent.right
            anchors.rightMargin: 96
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 34
            visible: root.topPage !== null
            hints: root.topPage?.hints ?? []
        }
    }

    // "Starting ..." while a game or app opens.
    Item {
        anchors.fill: parent
        opacity: Launcher.starting ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 300
            }
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.82)
        }

        Column {
            anchors.centerIn: parent
            spacing: 26 * root.s

            LoadingDots {
                anchors.horizontalCenter: parent.horizontalCenter
                scale: root.s
            }

            TText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Starting %1").arg(Launcher.current?.title ?? "")
                font.pixelSize: 40 * root.s
                font.weight: 600
            }

            TText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("TV mode steps aside while you play. Press %1 to cancel.").arg(Input.glyph("back"))
                font.pixelSize: 22 * root.s
                color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
            }
        }
    }

    BootScreen {
        id: boot

        anchors.fill: parent
        visible: opacity > 0
        opacity: TvState.booting ? 1 : 0
        started: true
        scale: 1
        onFinished: TvState.booting = false

        Behavior on opacity {
            NumberAnimation {
                duration: 600
                easing.type: Easing.InOutQuad
            }
        }

        // The boot screen is laid out at 1920x1080 too.
        transform: Scale {
            xScale: root.s
            yScale: root.s
        }
        width: root.width / root.s
        height: root.height / root.s
    }

    // Leaving: fade to black.
    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: TvState.leaving ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 380
                easing.type: Easing.InQuad
            }
        }
    }

    // ------------------------------------------------------------------ components

    property HomeScreen home
    property GamesScreen games
    property WatchScreen watch
    property AppsScreen apps

    Component {
        id: homeComp

        HomeScreen {
            pixelScale: root.pixelScale
            active: TvState.tab === 0 && !root.topPage
            Component.onCompleted: root.home = this
            onPlay: card => root.play(card)
            onOpenDetails: card => root.openPage(detailsPage, { card: card })
            onOpenAdd: TvState.setTab(2)
        }
    }

    Component {
        id: gamesComp

        GamesScreen {
            pixelScale: root.pixelScale
            active: TvState.tab === 1 && !root.topPage
            Component.onCompleted: root.games = this
            onPlay: card => root.play(card)
            onSecondary: card => root.secondary(card)
            onOpenDetails: card => root.openPage(detailsPage, { card: card })
            onMore: card => root.openPage(detailsPage, { card: card })
        }
    }

    Component {
        id: watchComp

        WatchScreen {
            pixelScale: root.pixelScale
            active: TvState.tab === 2 && !root.topPage
            Component.onCompleted: root.watch = this
        }
    }

    Component {
        id: appsComp

        AppsScreen {
            pixelScale: root.pixelScale
            active: TvState.tab === 3 && !root.topPage
            Component.onCompleted: root.apps = this
        }
    }

    Component {
        id: detailsPage

        DetailsPage {
            onPlay: card => root.play(card)
            onSecondary: card => root.secondary(card)
        }
    }

    Component {
        id: settingsPage

        SettingsPage {}
    }

    Component {
        id: searchPage

        SearchPage {
            onPlay: card => root.play(card)
        }
    }
}
