import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.components
import qs.screens

// Everything on the TV. Laid out at 1920x1080 and scaled to the output (4K included);
// text is pixel-sharp at 1080p and drawn as curves when scaled up, and images are
// loaded at the real pixel size, so nothing blurs. Every action from the controller, keyboard or mouse comes through dispatch().
FocusScope {
    id: root

    readonly property real s: Math.min(width / 1920, height / 1080)
    readonly property real pixelScale: s * (Window.window?.devicePixelRatio ?? 1)
    readonly property var screens: [home, games, watch, music, search]
    readonly property Item currentScreen: screens[TvState.tab]
    readonly property Item topPage: pageStack.children.length > 0 ? pageStack.children[pageStack.children.length - 1] : null
    // Overlay pages (the link sheet) keep what's behind them, backdrop included. The tabs
    // are hidden as soon as any full page is open, even under an overlay.
    readonly property Item coverPage: {
        for (let i = pageStack.children.length - 1; i >= 0; i--) {
            const p = pageStack.children[i];
            if (!(p.overlay ?? false) && !(p.leaving ?? false))
                return p;
        }
        return null;
    }
    readonly property bool pageCovers: coverPage !== null
    // The same, a moment later: the tab's focused card holds still while MorphBox
    // photographs it. Uncovered at once.
    property bool tabCovered: false

    onPageCoversChanged: {
        if (pageCovers) {
            coverTimer.restart();
        } else {
            coverTimer.stop();
            tabCovered = false;
        }
    }

    Timer {
        id: coverTimer

        interval: 150
        onTriggered: root.tabCovered = true
    }

    // Room for the navigation bar: the screens are never scaled (that softens text);
    // they shift over whole pixels beside a side bar and stop short of a bottom one.
    readonly property string navPosition: navBar.position
    readonly property real contentShift: navPosition === "left" ? 40 : navPosition === "right" ? -40 : 0
    // Tips sit by the clock on every screen; on the tabs, a navigation bar at the top takes
    // that room, so there they go on a second line right under it.
    readonly property var tabHints: currentScreen?.typing && !Input.usingPad ? [] : root.plainHints(currentScreen?.hints ?? [])
    readonly property string backdrop: TvState.booting ? "" : (topPage && (topPage.backdrop || !(topPage.overlay ?? false)) ? (topPage.backdrop ?? "") : coverPage ? (coverPage.backdrop ?? "") : (currentScreen?.backdrop ?? ""))

    focus: true
    // A wheel step is being handled (it never moves the focus onto the bar).
    property bool wheeling: false

    // Fades in over the desktop on start, out to a game while it runs, and out to the
    // desktop when leaving. With the video player the curtain (black) does the hiding.
    readonly property bool present: !TvState.leaving && !TvState.background && !(TvState.steppedAside && !Player.running)
    property real presence: 0
    opacity: presence
    // (Stepped aside for a game it stays as it was, frozen behind it.)
    Component.onCompleted: presence = Qt.binding(() => root.present || (TvState.steppedAside && !TvState.leaving) ? 1 : 0)

    Behavior on presence {
        NumberAnimation {
            duration: root.present ? 520 : 440
            easing.type: root.present ? Easing.OutCubic : Easing.InCubic
        }
    }

    transform: Scale {
        origin.x: root.width / 2
        origin.y: root.height / 2
        xScale: 1.035 - 0.035 * root.presence
        yScale: 1.035 - 0.035 * root.presence
    }

    Binding {
        target: TvState
        property: "presence"
        value: root.presence
    }

    Binding {
        target: TvState
        property: "uiScale"
        value: root.s
    }

    Binding {
        target: TvState
        property: "bottomInset"
        value: root.navPosition === "bottom" ? navBar.height + 18 : 0
    }

    Binding {
        target: TvState
        property: "topInset"
        value: root.navPosition === "top" ? 14 : 0
    }

    Binding {
        target: TvState
        property: "pixelScale"
        value: root.pixelScale
    }

    onBackdropChanged: Colours.accentFrom(backdrop, false)

    // ------------------------------------------------------------------ where

    // What's on screen, as a short name that stays the same: "boot", "home", "tab:games",
    // "profiles", "settings:system", "setup:welcome", "player" ... (IPC `where`: tests).
    function where(): string {
        if (TvState.booting)
            return "boot";
        const pages = pageStack.children;
        let p = null;
        for (let i = pages.length - 1; i >= 0 && !p; i--)
            if (!(pages[i].leaving ?? false))
                p = pages[i];
        if (!p) {
            const key = TvState.tabs[TvState.tab]?.key ?? "";
            return key === "home" ? key : "tab:" + key;
        }
        if (p.where)
            return p.where;
        // "ProfilesPage_QMLTYPE_12(0x...)" -> "profiles"
        const type = String(p).replace(/(_QML.*|\(.*)$/, "").replace(/Page$/, "").toLowerCase();
        return type === "settings" ? "settings:" + p.tabs[p.tabIndex].id : type;
    }

    // ------------------------------------------------------------------ input

    function dispatch(a: string, repeat: bool): void {
        Input.held = repeat;
        if (TvState.leaving)
            return;
        // Caelestia TV OS: nothing gets past the first setup, and nothing turns it off
        // while it installs itself or an update.
        if ((a === "homeHold" && Os.busy) || (Os.needsSetup && (a === "homeTap" || a === "quick" || a === "view")))
            return;
        // Plain mpv (the fallback player) has the screen.
        if (Player.external)
            return;
        // The screensaver: any button only wakes it.
        if (screensaver.on) {
            screensaver.wake();
            return;
        }
        if (a === "homeHold") {
            if (Os.enabled) {
                // The Power menu, over whatever is on screen (a terminal stays open under it).
                if (TvState.booting || Launcher.starting)
                    return;
                TvState.steppedAside = false;
                if (Launcher.playing)
                    Launcher.browse();
            }
            TvState.exit(false);
            return;
        }
        if (TvState.steppedAside) {
            // Over a running game only Home does anything: "You're playing ...".
            if (a === "homeTap") {
                if (Launcher.playing)
                    Launcher.show();
                else
                    TvState.steppedAside = false;
            }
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
        Sounds.forAction(a);
        if (Launcher.playing) {
            if (Launcher.closing)
                Launcher.finish();
            else if (Launcher.arriving)
                return;
            else if (a === "accept" || a === "homeTap")
                Launcher.play();
            else if (a === "back")
                Launcher.browse();
            return;
        }
        if (a === "homeTap" && Launcher.current && !Player.running) {
            Launcher.show();
            return;
        }
        if (a === "homeTap") {
            // The start-up profile picker can't be skipped: it explains instead.
            if (root.topPage?.forced ?? false) {
                root.topPage.nav("back");
                return;
            }
            // Home / Guide: your picture's menu over whatever is on screen, or closes it.
            if (root.topPage?.isQuickMenu ?? false) {
                Sounds.play("back");
                root.closePage();
            } else {
                Sounds.play("open");
                root.openProfileMenu();
            }
            return;
        }
        // Q / View: your picture's menu, like Home / Guide (which Steam often keeps for
        // itself). View still does its own thing where a page has one (the player hides
        // its controls with it), and the menu closes with the same button.
        if (a === "quick" || a === "view") {
            if (root.topPage?.isQuickMenu ?? false) {
                Sounds.play("back");
                root.closePage();
                return;
            }
            if (root.topPage && ((root.topPage.forced ?? false) || (a === "view" && root.topPage.nav(a))))
                return;
            Sounds.play("open");
            root.openProfileMenu();
            return;
        }
        if (root.topPage) {
            if (!root.topPage.nav(a) && a === "back")
                root.closePage();
            return;
        }
        if (a === "prevTab" || a === "nextTab") {
            navBar.stepTab(a === "nextTab" ? 1 : -1);
            return;
        }
        // R3: the tab's own search (Games, Watch, Music), or the Search tab from elsewhere.
        if (a === "search") {
            if (root.currentScreen?.search && TvState.tab !== 4 && !(Launchers.none && TvState.tab === 1)) {
                TvState.zone = "content";
                root.currentScreen.search();
            } else {
                TvState.setTab(4);
                TvState.zone = "content";
            }
            return;
        }
        // "header" is the navigation bar.
        if (TvState.zone === "header") {
            navBar.nav(a);
            return;
        }
        const scr = root.currentScreen;
        // Pushing toward the bar at the screen's edge (nothing else took the focus)
        // lands on the bar.
        const ringBefore = Morph.ring;
        const handled = scr ? scr.nav(a) : false;
        // (The mouse wheel never lands on the bar: scrolling past the end stays put.)
        // (Not from an open menu: its rows aren't framed, so the frame never moves there.)
        if (a === navBar.towardKey && !root.wheeling && !(scr?.menuOpen ?? false) && (!handled || (ringBefore !== null && Morph.ring === ringBefore))) {
            TvState.zone = "header";
            return;
        }
        if (handled)
            return;
        if (a === "back") {
            TvState.zone = "header";
        } else if (a === "options") {
            root.openPage(settingsPage, { morphFrom: null });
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
        if (screensaver.on) {
            screensaver.wake();
            event.accepted = true;
            return;
        }
        Input.use("keys");
        // The volume keys, on every screen.
        if (event.key === Qt.Key_VolumeUp || event.key === Qt.Key_VolumeDown) {
            Volume.step(event.key === Qt.Key_VolumeUp ? 1 : -1);
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_VolumeMute) {
            Volume.toggleMute();
            event.accepted = true;
            return;
        }
        // Pages with keys of their own (the player: Space, J/L, N/P ...).
        if (root.topPage?.key && !root.topPage.leaving && root.topPage.key(event)) {
            event.accepted = true;
            return;
        }
        // / or Ctrl+F: the tab's search.
        if (!root.topPage && !(Launchers.none && TvState.tab === 1) && root.currentScreen?.search && (event.key === Qt.Key_Slash || (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)))) {
            root.currentScreen.search();
            event.accepted = true;
            return;
        }
        // A text field is open: the keyboard types into it (a page's).
        const typer = root.topPage ? root.topPage : root.currentScreen;
        if (typer?.typing) {
            if (event.key === Qt.Key_Backspace) {
                typer.typeText("\b");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                // (On Caelestia TV OS Enter may be a remote's OK, on the key picked: Keyboard.)
                root.dispatch(Os.enabled && !event.isAutoRepeat && (Link.keyboard?.picking ?? false) ? "accept" : "options", event.isAutoRepeat);
                event.accepted = true;
                return;
            }
            if (event.text.length === 1 && event.text.charCodeAt(0) >= 32 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                typer.typeText(event.text);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_V && (event.modifiers & Qt.ControlModifier)) {
                typer.typeText(Quickshell.clipboardText.trim());
                event.accepted = true;
                return;
            }
        }
        // + / -: the volume too (the player has its own keys first, the same).
        if (!TvState.booting && !TvState.steppedAside && (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal || event.key === Qt.Key_Minus)) {
            Volume.step(event.key === Qt.Key_Minus ? -1 : 1);
            event.accepted = true;
            return;
        }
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
                Input.homeDown = true;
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
        case Qt.Key_S: a = "view"; break;
        case Qt.Key_Q: a = "quick"; break;
        case Qt.Key_Home: a = "homeTap"; break;
        case Qt.Key_PageUp: a = "prevPage"; break;
        case Qt.Key_PageDown: a = "nextPage"; break;
        default:
            // Number keys (the PIN pad).
            if (/^[0-9]$/.test(event.text))
                a = "digit" + event.text;
        }
        if (a !== "") {
            root.dispatch(a, event.isAutoRepeat);
            event.accepted = true;
        }
    }
    Keys.onReleased: event => {
        if (event.key === Qt.Key_Escape && !event.isAutoRepeat) {
            escHold.stop();
            Input.homeDown = false;
        }
    }

    Timer {
        id: escHold

        interval: 900
        onTriggered: {
            Input.homeDown = false;
            root.dispatch("homeHold", false);
        }
    }

    // Mouse. Moving it switches the hints to keys (and makes them clickable); right click
    // or the mouse's back button is B; the wheel moves up and down (sideways: left/right).
    HoverHandler {
        id: hover

        property point first: Qt.point(-1, -1)

        onPointChanged: {
            const p = hover.point.position;
            // The window opening under a resting pointer isn't the mouse being used.
            if (hover.first.x < 0) {
                hover.first = p;
                return;
            }
            if (Math.abs(p.x - hover.first.x) + Math.abs(p.y - hover.first.y) > 12) {
                hover.first = p;
                Input.use("mouse");
            }
            // Pointing at the screen's top or bottom edge (or only the bar's own edge, by
            // the setting) goes to the bar.
            if (Input.mode === "mouse" && !root.topPage && !TvState.booting) {
                const edge = 36 * root.s;
                const atTop = p.y < edge, atBottom = p.y > root.height - edge;
                const barSide = navBar.position === "top" ? atTop : navBar.position === "bottom" ? atBottom : navBar.position === "left" ? p.x < edge : p.x > root.width - edge;
                if ((TvConfig.data.navMouse ?? "edges") === "bar" ? barSide : (atTop || atBottom || barSide))
                    TvState.zone = "header";
            }
        }
    }

    // Controller in hand: no mouse pointer on screen. Over everything so no button's own
    // pointer shows through; moving the mouse switches to mouse mode and brings it back.
    Item {
        anchors.fill: parent
        z: 100000
        visible: Input.usingPad

        HoverHandler {
            cursorShape: Qt.BlankCursor
        }
    }

    MouseArea {
        property real wheelY: 0
        property real wheelX: 0

        anchors.fill: parent
        z: -1
        acceptedButtons: Qt.RightButton | Qt.BackButton
        onClicked: {
            Input.use("mouse");
            root.dispatch("back", false);
        }
        onWheel: wheel => {
            Input.use("mouse");
            wheelY += wheel.angleDelta.y;
            wheelX += wheel.angleDelta.x;
            root.wheeling = true;
            // A single row of covers (the Home-like layouts): the wheel moves along it.
            const sideways = !root.topPage && TvState.zone === "content" && (root.currentScreen?.wheelSideways ?? false);
            while (Math.abs(wheelY) >= 120) {
                // Scrolling moves through the tab, not up into the bar.
                if (TvState.zone !== "header" || root.topPage)
                    root.dispatch(sideways ? (wheelY > 0 ? "left" : "right") : (wheelY > 0 ? "up" : "down"), false);
                wheelY -= Math.sign(wheelY) * 120;
            }
            root.wheeling = false;
            while (Math.abs(wheelX) >= 120) {
                root.dispatch(wheelX > 0 ? "left" : "right", false);
                wheelX -= Math.sign(wheelX) * 120;
            }
        }
    }

    // ------------------------------------------------------------------ pages

    // Tips worth showing: B (Back) and a plain "Select" go without saying.
    function plainHints(list: var): var {
        return (list ?? []).filter(h => h && h.button !== "back" && !(h.button === "accept" && h.label === qsTr("Select")));
    }

    function openPage(comp: Component, props: var): var {
        const src = Morph.source(pageStack);
        const srcItem = Morph.item();
        const page = comp.createObject(pageStack, Object.assign({
            pixelScale: root.pixelScale,
            morphFrom: src
        }, props ?? {}));
        if (page) {
            page.closed.connect(() => root.closePage());
            if (page.morphing) {
                morphBox.open(src, srcItem, page);
                page.dismissing.connect(() => morphBox.close(page.morphFrom, page));
            }
        }
        return page;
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
        // On your wishlist: its store page.
        if (card.type === "wish") {
            Launcher.openSteamUrl("wish:" + card.appid, "steam://store/" + card.appid);
            return;
        }
        if (card.type === "media") {
            const m = Media.shown(card) ?? card.item;
            if (m)
                Player.play(Media.playlistFor(m, card.upNext ?? null, false));
            return;
        }
        if (card.type === "game") {
            // On a controller, a game Steam lists without controller support asks first
            // (only once its details are known: `genres` comes with them).
            const needsKeys = card.item.source === "steam" && card.item.installed !== false && Input.usingPad && card.item.genres !== undefined && !(card.item.controller ?? "");
            if (needsKeys && !card.keysOk) {
                const check = root.openPage(controllerCheck, { game: card.item });
                if (check)
                    check.confirmed.connect(() => root.play(Object.assign({}, card, { keysOk: true })));
                return;
            }
            if (card.item.installed === false && card.item.install && !Launcher.dryRun) {
                Quickshell.execDetached(card.item.install);
            } else if (card.item.source === "steam") {
                // The profile's Steam accounts: ask which, a set one, or whatever Steam uses.
                const choice = Profiles.steamChoice();
                if (choice.mode === "ask") {
                    // Out of the Play button on the tab (A on a tile is that Play), or out
                    // of whatever has the focus on a page (Details' Play).
                    const playBtn = Morph.marks["play"];
                    const fromPlay = !root.topPage && playBtn && playBtn.visible ? Morph.rectOf("play", pageStack) : null;
                    const page = root.openPage(steamAccountPage, Object.assign({ game: card.item, accounts: choice.accounts }, fromPlay ? { morphFrom: fromPlay } : {}));
                    if (page)
                        page.picked.connect(account => Launcher.launchSteamAs(card.item, account));
                } else if (choice.mode === "account") {
                    Launcher.launchSteamAs(card.item, choice.account);
                } else {
                    Launcher.launch(card.item, { fullscreen: false });
                }
            } else {
                Launcher.launch(card.item, { fullscreen: false });
            }
        }
    }

    function playFromStart(card: var): void {
        const m = card ? (Media.shown(card) ?? card.item) : null;
        if (m)
            Player.play(Media.playlistFor(m, card.upNext ?? null, true));
    }

    // Details for anything: shows get their own page.
    function details(card: var): void {
        if (card?.type === "media" && card.mediaKind === "show")
            root.openPage(showPage, { card: card });
        else
            root.openPage(detailsPage, { card: card });
    }

    // A tab's search (Games, Watch, or a plugin's library online, Music).
    function openSearch(scope: string, plugin: string): void {
        root.openPage(searchPage, { scope: scope, plugin: plugin, morphFrom: null });
    }

    function addMedia(props: var): void {
        root.openPage(addSheet, props ?? {});
    }

    function importMedia(props: var): void {
        root.openPage(importPage, props ?? {});
    }

    // Edit page for any card.
    function edit(card: var): void {
        if (!card)
            return;
        // (On another device: nothing of its own here to edit.)
        if (card.item?.source === "device")
            return;
        const mode = card.type === "media" ? "media" : "game";
        root.openPage(editPage, { mode: mode, itemId: card.id });
    }

    function browse(mode: string, title: string, folder: string, done: var, cancelled: var): void {
        const props = { mode: mode, title: title ?? "" };
        if (folder)
            props.folder = folder;
        const picker = root.openPage(filePicker, props);
        if (picker) {
            picker.picked.connect(done);
            if (cancelled)
                picker.cancelled.connect(cancelled);
        }
    }

    function changeMatch(props: var, done: var): void {
        const page = root.openPage(matchPage, props);
        if (page)
            page.picked.connect(done);
    }

    function secondary(card: var): void {
        const s = card?.secondary;
        if (!s)
            return;
        if (s.launch)
            Launcher.launch(Object.assign({}, card.item, { id: card.item.id + ":secondary", launch: s.launch }), { loose: true });
    }

    Connections {
        target: Player

        function onRequested(playlist: var): void {
            const page = root.openPage(playerPage, { playlist: playlist });
            if (!page)
                Player.closed();
        }
    }

    // Home Link: what a phone types into, and a game picked on it.
    Binding {
        target: Link
        property: "typer"
        value: root.topPage ? root.topPage : root.currentScreen
    }

    Connections {
        target: Link

        function onGameWanted(game: var): void {
            TvState.background = false;
            root.play(Shared.gameCard(game));
        }
    }

    // ------------------------------------------------------------------ layers

    Backdrop {
        id: backdropLayer

        anchors.fill: parent
        Component.onCompleted: TvState.backdropItem = backdropLayer
        source: root.backdrop
        scrim: root.pageCovers ? ((root.topPage.overlay ? root.coverPage : root.topPage).scrim ?? "page") : "hero"
        soft: (root.pageCovers ? (root.topPage.overlay ? root.coverPage : root.topPage).softBackdrop : root.currentScreen?.softBackdrop) ?? false
        pixelScale: root.pixelScale
        reach: root.pageCovers ? (root.topPage.overlay ? root.coverPage : root.topPage).reach ?? 0 : 0
        shadeTo: root.pageCovers ? 194 : Math.max(root.currentScreen?.shadeTo ?? 194, root.navPosition === "top" ? 244 : 194)
        opacity: TvState.booting ? 0 : 1
        visible: blackout.opacity < 1
    }

    // Black all round under the video player (the picture is letterboxed on odd screens).
    Rectangle {
        id: blackout

        anchors.fill: parent
        color: "black"
        opacity: root.coverPage?.bare ?? false ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 260
            }
        }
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
            opacity: root.pageCovers || (root.topPage?.coversScreen ?? false) ? 0 : 1
            visible: opacity > 0

            Behavior on opacity {
                NumberAnimation {
                    duration: 250
                }
            }

            // The tabs' screens, moved clear of a side bar.
            Item {
                id: screensBox

                width: parent.width
                height: parent.height
                x: root.contentShift
                // Comes back out to the tabs (a profile picked): settles from closer in.
                property real entry: 1

                scale: entry

                Behavior on x {
                    Anim {
                        type: Anim.DefaultSpatial
                    }
                }

                Connections {
                    target: Morph

                    function onArrive(): void {
                        arrival.restart();
                    }
                }

                NumberAnimation {
                    id: arrival

                    target: screensBox
                    property: "entry"
                    from: 1.05
                    to: 1
                    duration: Morph.arriveMs + 120
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Morph.arriveCurve
                }

                Repeater {
                    model: [homeComp, gamesComp, watchComp, musicComp, searchComp]

                    Item {
                        id: tabItem

                        required property int index
                        required property var modelData
                        readonly property bool current: TvState.tab === index

                        anchors.fill: parent
                        opacity: current ? 1 : 0
                        visible: opacity > 0
                        z: current ? 1 : 0

                        // Each tab waits on the side its icon sits on the bar: moving along
                        // the bar slides the screens with it, with a little depth.
                        readonly property real side: navBar.indexOfTab(index) < navBar.indexOfTab(TvState.tab) ? -1 : 1

                        transform: [
                            Translate {
                                x: tabItem.current || navBar.vertical ? 0 : tabItem.side * 70
                                y: tabItem.current || !navBar.vertical ? 0 : tabItem.side * 50

                                Behavior on x {
                                    Anim {
                                        type: Anim.DefaultSpatial
                                    }
                                }
                                Behavior on y {
                                    Anim {
                                        type: Anim.DefaultSpatial
                                    }
                                }
                            },
                            Scale {
                                origin.x: 960
                                origin.y: 540
                                xScale: tabItem.current ? 1 : 0.96
                                yScale: xScale

                                Behavior on xScale {
                                    Anim {
                                        type: Anim.DefaultSpatial
                                    }
                                }
                            }
                        ]

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 260
                                easing.type: Easing.OutCubic
                            }
                        }

                        Loader {
                            anchors.fill: parent
                            sourceComponent: tabItem.modelData
                        }
                    }
                }
            }

            // Rows scroll under a side bar: they fade into the dark there.
            Rectangle {
                visible: navBar.vertical
                x: navBar.position === "left" ? 0 : parent.width - width
                width: 140
                height: parent.height
                gradient: Gradient {
                    orientation: Gradient.Horizontal

                    GradientStop {
                        position: navBar.position === "left" ? 0.7 : 0.3
                        color: Qt.alpha(Colours.palette.m3surface, 0.9)
                    }
                    GradientStop {
                        position: navBar.position === "left" ? 1 : 0
                        color: Qt.alpha(Colours.palette.m3surface, 0)
                    }
                }
            }

            TopCorners {
                width: parent.width
                onOpenNotifications: root.openNotifications()
                onOpenDownloads: root.openDownloads()
                // The tab's tips, by the bell and the clock. With something open over the tab,
                // only Hold Home: Desktop, which never leaves its place.
                tipsShown: true
                hints: root.topPage || root.currentScreen?.typing && !Input.usingPad ? [] : root.tabHints.concat([{ button: "quick", label: qsTr("Menu") }])
                secondLine: root.navPosition === "top"
            }

            NavBar {
                id: navBar

                // Placed by position (anchors switched at run time leave a stretched size).
                x: position === "left" ? 16 : position === "right" ? parent.width - width - 16 : (parent.width - width) / 2
                y: position === "top" ? 22 : position === "bottom" ? parent.height - height - 14 : (parent.height - height) / 2
                onAction: id => {
                    if (id === "profile")
                        root.openProfileMenu();
                }
            }

        }

        MorphBox {
            id: morphBox

            anchors.fill: parent
            behind: backdropLayer
            pixelScale: root.pixelScale
        }

        Item {
            id: pageStack

            anchors.fill: parent
        }

        ProfileFlight {
            anchors.fill: parent
        }

        // A desktop notification, under the clock, while you're browsing.
        NotifToast {
            x: parent.width - width - 96
            y: 118
            allowed: root.present && !Player.running && !TvState.steppedAside && !Launcher.covering && !TvState.booting && !(root.topPage?.forced ?? false)
            onOpen: root.openNotifications()
        }

        // Over full pages: their tips, and the clock, downloads and the bell, in the same place
        // as the tabs' (whose own copy fades with them).
        TopCorners {
            readonly property var page: root.coverPage !== null && root.topPage === root.coverPage && !(root.topPage.bare ?? false) && !root.topPage.leaving ? root.topPage : null

            width: parent.width
            brandShown: false
            statusShown: !(page?.forced ?? false)
            tipsShown: true
            // Typing on a real keyboard: the entry itself says Enter / Esc / Ctrl+V.
            hints: root.plainHints(page?.typing && !Input.usingPad ? [] : (page?.hints ?? []))
            opacity: page ? 1 : 0
            visible: opacity > 0
            onOpenNotifications: root.openNotifications()
            onOpenDownloads: root.openDownloads()

            Behavior on opacity {
                NumberAnimation {
                    duration: 250
                }
            }
        }
    }

    // "Starting ..." while a game or app opens: the game's picture grows out of the
    // Play button (or its tile, or the Steam account picked) into a big card. Once the
    // game is up it says "You're playing ...", and stays behind it until the game closes.
    Item {
        id: launchLayer

        anchors.fill: parent
        opacity: shown ? 1 : 0
        visible: opacity > 0

        readonly property bool shown: Launcher.covering
        property var from: null
        property real k: shown ? 1 : 0
        // Both kept while it goes away.
        property var item: null
        property bool playing: false
        // Over a running game: what you can do.
        readonly property bool asking: Launcher.playing && !TvState.steppedAside && !Launcher.closing && !Launcher.arriving
        readonly property string art: item ? (item.hero || item.header || item.cover || "") : ""

        function lerp(a: real, b: real, t: real): real {
            return a + (b - a) * t;
        }

        Connections {
            target: Launcher

            function onCurrentChanged(): void {
                if (Launcher.current)
                    launchLayer.item = Launcher.current;
            }
            function onCoveringChanged(): void {
                if (Launcher.covering)
                    launchLayer.from = Morph.source(launchLayer);
            }
            function onStartingChanged(): void {
                if (Launcher.starting)
                    launchLayer.playing = false;
            }
            function onPlayingChanged(): void {
                if (Launcher.playing)
                    launchLayer.playing = true;
            }
        }

        Behavior on k {
            NumberAnimation {
                duration: launchLayer.shown ? 620 : 420
                easing.type: Easing.BezierSpline
                easing.bezierCurve: launchLayer.shown ? [0.05, 0.7, 0.1, 1, 1, 1] : [0.4, 0, 0.2, 1, 1, 1]
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: 300
            }
        }

        // Nothing behind it reacts to the mouse; right click is B.
        MouseArea {
            anchors.fill: parent
            enabled: launchLayer.shown
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton || mouse.button === Qt.BackButton)
                    root.dispatch("back", false);
            }
            onWheel: wheel => wheel.accepted = true
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.93)
        }

        ClippingRectangle {
            id: launchCard

            readonly property real endW: 760 * root.s
            readonly property real endH: 428 * root.s
            readonly property var src: launchLayer.from ?? ({
                    x: (launchLayer.width - endW * 0.8) / 2,
                    y: (launchLayer.height - endH * 0.8) / 2 - 80 * root.s,
                    width: endW * 0.8,
                    height: endH * 0.8,
                    radius: 36 * root.s
                })

            visible: launchLayer.art !== ""
            x: launchLayer.lerp(src.x, (launchLayer.width - endW) / 2, launchLayer.k)
            y: launchLayer.lerp(src.y, launchLayer.height / 2 - endH - 10 * root.s, launchLayer.k)
            width: launchLayer.lerp(src.width, endW, launchLayer.k)
            height: launchLayer.lerp(src.height, endH, launchLayer.k)
            radius: launchLayer.lerp(src.radius, 36 * root.s, launchLayer.k)
            color: Colours.palette.m3surfaceContainer

            Image {
                anchors.fill: parent
                source: launchLayer.art ? (launchLayer.art.startsWith("/") ? "file://" + launchLayer.art : launchLayer.art) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                // Decoded at the size it ends up (not the file's full size).
                sourceSize.width: Math.ceil(Math.max(launchCard.endW, 400) * root.pixelScale)
            }
        }

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: launchLayer.art !== "" ? parent.height / 2 + 30 * root.s : (parent.height - height) / 2
            spacing: 26 * root.s
            opacity: Math.max(0, (launchLayer.k - 0.4) / 0.6)

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 60 * root.s
                height: 18 * root.s

                LoadingDots {
                    anchors.centerIn: parent
                    visible: !launchLayer.playing
                    scale: root.s
                }

                Symbol {
                    anchors.centerIn: parent
                    visible: launchLayer.playing
                    text: Launcher.game ? "sports_esports" : "open_in_new"
                    fill: 1
                    size: 44 * root.s
                    color: Colours.palette.m3primary
                }
            }

            TText {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, launchLayer.width - 192 * root.s)
                elide: Text.ElideRight
                text: (!launchLayer.playing ? qsTr("Starting %1") : Launcher.game ? qsTr("You're playing %1") : qsTr("%1 is open")).arg(launchLayer.item?.title ?? "")
                font.pixelSize: 40 * root.s
                font.weight: 600
            }

            TText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: !launchLayer.playing ? (Launcher.status || qsTr("Press %1 to cancel").arg(Input.glyph("back"))) : qsTr("TV mode is back as soon as you close it")
                font.pixelSize: 22 * root.s
                color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
            }

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: playHints.width * root.s
                height: playHints.height * root.s
                opacity: launchLayer.asking ? 1 : 0
                visible: opacity > 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: 200
                    }
                }

                Hints {
                    id: playHints

                    scale: root.s
                    transformOrigin: Item.TopLeft
                    showHome: false
                    hints: [{ button: "accept", label: Launcher.game ? qsTr("Back to the game") : qsTr("Back to it") }, { button: "back", label: qsTr("TV mode") }]
                }
            }
        }
    }

    // A launch that went wrong ("Couldn't switch Steam accounts" ...).
    Rectangle {
        id: toast

        property string text: ""

        anchors.horizontalCenter: parent.horizontalCenter
        y: (toast.text ? 120 : 90) * root.s
        width: toastText.implicitWidth + 64 * root.s
        height: 64 * root.s
        radius: height / 2
        color: Colours.palette.m3errorContainer
        opacity: toast.text ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 250
            }
        }

        Behavior on y {
            NumberAnimation {
                duration: 250
                easing.type: Easing.OutCubic
            }
        }

        TText {
            id: toastText

            anchors.centerIn: parent
            text: toast.text
            font.pixelSize: 22 * root.s
            color: Colours.palette.m3onErrorContainer
        }

        Timer {
            id: toastTimer

            interval: 6000
            onTriggered: toast.text = ""
        }

        Connections {
            target: Launcher

            function onErrorChanged(): void {
                if (Launcher.error) {
                    Sounds.play("error");
                    toast.text = Launcher.error;
                    toastTimer.restart();
                }
            }
        }
    }

    BootScreen {
        id: boot

        // (Once the settings are read: it may be turned off.)
        started: TvConfig.loaded && TvConfig.data.opening
        property bool rang: false
        function ring(): void {
            if (boot.started && !boot.rang) {
                boot.rang = true;
                Sounds.play("boot");
            }
        }
        onStartedChanged: boot.ring()
        Component.onCompleted: boot.ring()

        // Off: straight in, once your library has had a moment to load.
        Timer {
            interval: 300
            running: TvConfig.loaded && !TvConfig.data.opening && TvState.booting
            onTriggered: boot.skip()
        }

        // (No anchors.fill: it would win over the size below, and on a screen that
        // isn't 1080p the scaled splash then covered only part of it.)
        x: 0
        y: 0
        visible: opacity > 0
        opacity: TvState.booting ? 1 : 0
        scale: 1
        onFinished: {
            TvState.booting = false;
            if (!osRoot.begin())
                root.enter();
        }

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

    // The curtain: black while handing over to the video player and back.
    Rectangle {
        anchors.fill: parent
        z: 100
        color: "black"
        opacity: TvState.curtain ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: TvState.curtain ? 300 : 520
                easing.type: TvState.curtain ? Easing.InQuad : Easing.OutCubic
            }
        }
    }

    // Over everything, laid out at 1920x1080 like the pages: the notes, the volume bar.
    Item {
        z: 200
        width: 1920
        height: 1080
        scale: root.s
        transformOrigin: Item.TopLeft
        x: (root.width - 1920 * root.s) / 2
        y: (root.height - 1080 * root.s) / 2

        Notice {
            anchors.fill: parent
            visible: !TvState.steppedAside && !TvState.booting
        }

        VolumeOsd {
            anchors.fill: parent
        }
    }

    Screensaver {
        id: screensaver

        anchors.fill: parent
        z: 300
        s: root.s
        allowed: !TvState.booting && !Os.busy && !TvState.steppedAside && !Player.running && !Launcher.covering
    }

    // Past the boot animation (and the first setup): who's watching, or straight in.
    function enter(): void {
        if (Profiles.askAtStart)
            root.openPage(profilesPage, { atStart: true });
        else
            Morph.arrive(); // Home settles in and the bar rises as the logo goes
    }

    // Caelestia TV OS's own pages.
    readonly property bool resting: screensaver.on

    OsRoot {
        id: osRoot

        tv: root
    }

    // ------------------------------------------------------------------ components

    property HomeScreen home
    property GamesScreen games
    property WatchScreen watch
    property MusicScreen music

    property SearchScreen search

    Component {
        id: searchComp

        SearchScreen {
            pixelScale: root.pixelScale
            active: root.showsTab(4)
            Component.onCompleted: root.search = this
            onPlay: card => root.play(card)
            onOpenDetails: card => root.details(card)
            onOpenCollection: c => root.openPage(musicListPage, { opened: c })
        }
    }

    Component {
        id: homeComp

        HomeScreen {
            pixelScale: root.pixelScale
            active: root.showsTab(0)
            Component.onCompleted: root.home = this
            onPlay: card => root.play(card)
            onOpenDetails: card => root.details(card)
            onOpenEdit: card => root.edit(card)
            onOpenAdd: {
                TvState.setTab(2);
                Qt.callLater(() => {
                    if (root.watch) {
                        root.watch.index = -1;
                        root.watch.topFocus = "new";
                        root.watch.menuIndex = 0;
                        root.watch.menuOpen = true;
                    }
                });
            }
        }
    }

    Component {
        id: gamesComp

        GamesScreen {
            pixelScale: root.pixelScale
            active: root.showsTab(1)
            Component.onCompleted: root.games = this
            onPlay: card => root.play(card)
            onSecondary: card => root.secondary(card)
            onOpenDetails: card => root.openPage(detailsPage, { card: card })
            onMore: card => root.openPage(detailsPage, { card: card })
            onSearch: root.openSearch("games", "")
        }
    }

    Component {
        id: watchComp

        WatchScreen {
            pixelScale: root.pixelScale
            active: root.showsTab(2)
            Component.onCompleted: root.watch = this
            onPlay: card => root.play(card)
            onOpenShow: card => root.openPage(showPage, { card: card })
            onOpenDetails: card => root.details(card)
            onOpenEdit: card => root.edit(card)
            onOpenImport: kind => root.importMedia({ kind: kind })
            onOpenReview: root.importMedia({ kind: "auto" })
            onSearch: root.openSearch("watch", root.watch?.plugin ?? "")
        }
    }

    Component {
        id: musicComp

        MusicScreen {
            pixelScale: root.pixelScale
            active: root.showsTab(3)
            Component.onCompleted: root.music = this
            onOpenNowPlaying: root.openPage(nowPlayingPage, {})
            onOpenNowPlayingAt: tab => root.openPage(nowPlayingPage, { tab: tab, zone: tab === "queue" ? "deck" : "side" })
            onOpenCollection: c => root.openPage(musicListPage, { opened: c })
            onSearch: root.openSearch("music", "")
        }
    }

    Component {
        id: playerPage

        PlayerPage {
            id: pp

            onPickSubtitle: folder => root.browse("subtitle", qsTr("Choose a subtitle file"), folder, path => pp.addSubtitle(path), null)
        }
    }

    Component {
        id: nowPlayingPage

        NowPlayingPage {}
    }

    Component {
        id: musicListPage

        MusicListPage {
            onOpenNowPlaying: root.openPage(nowPlayingPage, {})
        }
    }

    Component {
        id: detailsPage

        DetailsPage {
            onFixMatch: card => root.openPage(editPage, { mode: "media", itemId: card.id, tab: "match" })
            onEdit: card => root.edit(card)
            onPlay: card => root.play(card)
            onPlayFromStart: card => root.playFromStart(card)
            onSecondary: card => root.secondary(card)
            onOpenDownload: movie => root.openPage(downloadPopup, { show: movie, morphFrom: Morph.rectOf("download", pageStack) })
            onOpenMenu: (mark, props) => root.openButtonMenu(mark, props)
        }
    }

    Component {
        id: showPage

        ShowPage {
            objectName: "showPage"
            onPlay: playlist => Player.play(playlist)
            onAddEpisodes: show => root.importMedia({ kind: "show", mergeInto: Media.sources(show)[0].id })
            onEdit: show => root.openPage(editPage, { mode: "media", itemId: show.id })
            onCombine: show => root.openPage(editPage, { mode: "media", itemId: show.id, tab: "episodes", startAt: "combine" })
            onFixMatch: show => root.openPage(editPage, { mode: "media", itemId: show.id, tab: "match" })
            onOpenDownload: show => root.openPage(downloadPopup, { show: show, morphFrom: Morph.rectOf("download", pageStack) })
            onOpenMenu: (mark, props) => root.openButtonMenu(mark, props)
        }
    }

    Component {
        id: leavePage

        LeavePage {}
    }

    Connections {
        target: TvState

        function onAskLeave(): void {
            if (!(root.topPage?.isLeave ?? false))
                root.openPage(leavePage, {});
        }
    }

    Component {
        id: artPage

        ArtPage {}
    }

    Component {
        id: downloadPopup

        DownloadPopup {}
    }

    Component {
        id: buttonMenu

        ButtonMenu {}
    }

    // A menu opening out of the button marked `mark` (Morph.mark).
    function openButtonMenu(mark: string, props: var): void {
        if ((props?.items ?? []).length)
            root.openPage(buttonMenu, Object.assign({ mark: mark, morphFrom: Morph.rectOf(mark, pageStack) }, props));
    }

    function goHome(): void {
        root.closeAllPages();
        TvState.setTab(0);
        TvState.zone = "content";
    }

    function openDownloads(): void {
        if (root.topPage?.isDownloads ?? false)
            return;
        if (root.topPage?.isQuickMenu ?? false)
            root.closePage();
        root.openPage(downloadsPage, {});
    }

    function openNotifications(): void {
        if (root.topPage?.isNotifs ?? false)
            return;
        if (root.topPage?.isQuickMenu ?? false)
            root.closePage();
        root.openPage(notifsPage, {});
    }

    // ------------------------------------------------ first-visit questions

    // The first time you reach a page with a look of your choosing, ask how you'd like
    // it (once ever, answered or not).
    // Questions added after a part was first asked: asked on their own next time.
    // A tab keeps its selection showing (focus ring, a mixed cover opened out) under a
    // pop-up that leaves it in view, like the Steam account picker growing out of Play.
    // (Input goes to the page meanwhile.) Back as soon as a page starts closing, so the
    // cover is open by the time the page lands in it.
    function showsTab(tab: int): bool {
        return TvState.tab === tab && !root.tabCovered;
    }

    readonly property var addedQuestions: ({ show: ["seasonPosters"], watch: ["watchLayout", "detailsSide"], home: ["homeCovers"] })

    function askOnce(set: string): bool {
        const done = (TvConfig.data.asked ?? "").split(",").filter(x => x);
        const fresh = (root.addedQuestions[set] ?? []).filter(k => !done.includes(k));
        if ((done.includes(set) && fresh.length === 0) || TvState.booting || Player.running || (root.topPage?.isChoice ?? false) || (root.topPage?.isTour ?? false))
            return false;
        // (It counts as asked once answered or skipped: see ChoicePopup.)
        root.openPage(choicePopup, { set: set, only: done.includes(set) ? fresh : null, morphFrom: null });
        return true;
    }

    Timer {
        id: askTimer

        interval: 900
        // (Also once at start, for when there is no boot screen.)
        running: true
        onTriggered: {
            if (TvState.booting || !root.present || Os.needsSetup || (Os.enabled && !Os.infoLoaded))
                return;
            if (!root.topPage && !TvConfig.data.toured && (TvConfig.data.asked ?? "") === "" && !Player.running) {
                // New here: the tour, which asks the look questions as it goes.
                root.startTour();
            } else if (!root.topPage && (!TvConfig.data.showsFolder || !TvConfig.data.moviesFolder) && !Player.running) {
                // Required: where shows and movies live (after the tour, on a first start).
                root.openPage(foldersPage, {});
            } else if (!root.topPage && TvConfig.data.seenVersion !== WhatsNew.version && !Player.running) {
                // Updated since last time: what's new, once.
                root.openPage(whatsNewPage, {});
            } else if (!root.topPage) {
                const set = ({ 0: "home", 1: Launchers.none ? "" : "games", 2: "watch", 3: "music" })[TvState.tab];
                if (set && !root.askOnce(set) && TvState.tab === 0)
                    root.teaseRecap();
            } else if (root.topPage.objectName === "showPage" && !root.topPage.leaving) {
                root.askOnce("show");
            }
        }
    }

    onTopPageChanged: askTimer.restart()

    Connections {
        target: TvState

        function onTabChanged(): void {
            askTimer.restart();
        }

        function onBootingChanged(): void {
            askTimer.restart();
        }
    }

    Component {
        id: foldersPage

        FoldersPage {
            onBrowseFolder: (done, start) => root.browse("folder", qsTr("Choose a folder"), start, done, null)
        }
    }

    Component {
        id: choicePopup

        ChoicePopup {}
    }

    // ------------------------------------------------ the tour

    function startTour(): void {
        root.closeAllPages();
        root.openPage(tourPage, {});
    }

    Component {
        id: tourPage

        TourPage {
            id: tour

            onAsk: set => {
                const p = root.openPage(choicePopup, { set: set, morphFrom: null });
                if (p)
                    p.closed.connect(() => tour.next());
                else
                    tour.next();
            }
        }
    }

    Component {
        id: statsPage

        StatsPage {
            onOpenRecap: year => root.openPage(recapPage, { year: year })
        }
    }

    Component {
        id: recapPage

        RecapPage {}
    }

    Component {
        id: recapTeaser

        RecapTeaser {
            onWatch: {
                root.closePage();
                root.openPage(recapPage, { year: String(Stats.thisYear) });
            }
        }
    }

    // December: this year's recap is ready. Asked on Home, at most once a day, until
    // you've seen it (Settings can turn it off).
    function teaseRecap(): bool {
        if (!TvConfig.data.recapTeaser || !Stats.recapSeason || Stats.data.recapSeen === Stats.thisYear)
            return false;
        if (Stats.data.recapTeased === Qt.formatDate(new Date(), "yyyy-MM-dd") || !Stats.recapReady())
            return false;
        root.openPage(recapTeaser, {});
        return true;
    }

    function openProfileMenu(): void {
        // It grows out of the bar itself (drawn by its own pill when a page hides the bar).
        root.openPage(quickMenu, { morphFrom: Morph.rectOf("navBar", pageStack), barHidden: root.pageCovers });
    }

    Timer {
        id: switchUserLater

        interval: 260
        onTriggered: root.openPage(profilesPage, { fromBar: true })
    }

    Component {
        id: quickMenu

        QuickMenu {
            onOpenSettings: root.openPage(settingsPage, { morphFrom: Morph.rectOf("menuSettings", pageStack) })
            onOpenPhones: root.openPage(Link.devices.length ? linkDevicesPage : linkPairPage, {})
            onOpenStats: root.openPage(statsPage, { morphFrom: Morph.rectOf("menuStats", pageStack) })
            // The menu folds back into your picture, then the picture flies up into
            // "Who's watching?".
            onSwitchUser: {
                root.closePage();
                switchUserLater.restart();
            }
            onGoHome: root.goHome()
            onOpenNotifications: root.openNotifications()
            onOpenDownloads: root.openDownloads()
        }
    }

    Component {
        id: downloadsPage

        DownloadsPage {}
    }

    Component {
        id: whatsNewPage

        WhatsNewPage {}
    }

    Component {
        id: controllerCheck

        ControllerCheck {}
    }

    Component {
        id: notifsPage

        NotifsPage {}
    }

    Component {
        id: addSheet

        AddSheet {
            onBrowse: (mode, done) => {
                const picker = root.openPage(filePicker, { mode: mode });
                if (picker)
                    picker.picked.connect(done);
            }
        }
    }

    Component {
        id: filePicker

        FilePicker {}
    }

    Component {
        id: importPage

        ImportPage {
            onBrowse: (mode, title, folder, done, cancelled) => root.browse(mode, title, folder, done, cancelled)
            onChangeMatch: (c, done) => root.changeMatch({ kind: c.kind, query: c.guess?.title ?? c.title, year: c.guess?.year ?? 0, currentId: c.tmdb ?? 0, askSeason: c.kind === "show" && c.seasons?.length === 1, currentSeason: c.seasons?.[0]?.number ?? 0 }, pick => {
                const i = Importer.candidates.findIndex(x => x.key === c.key);
                if (i >= 0)
                    Importer.setCandidate(i, Object.assign({}, c, { notes: [qsTr("Matching…")] }));
                Importer.rematch(c, pick, done);
            })
            onEditCandidate: (c, done) => root.openPage(editPage, { mode: "candidate", candidate: c, done: done })
        }
    }

    Component {
        id: matchPage

        MatchPage {}
    }

    Component {
        id: editPage

        EditPage {
            onBrowseImage: done => root.browse("image", qsTr("Choose a picture"), "", done, null)
            onBrowseVideo: done => root.openPage(filePicker, { mode: "video", title: qsTr("Choose a video"), filesOnly: true })?.picked.connect(done)
            onPickArt: (field, item, done) => {
                const page = root.openPage(artPage, { field: field, item: item, done: done });
                if (page)
                    page.browseOwn.connect(d => root.browse("image", qsTr("Choose a picture"), "", d, null));
            }
            onChangeMatch: (props, done) => root.changeMatch(props, done)
            onOpenEpisodes: showId => root.openPage(episodesPage, { showId: showId })
            onRemoved: root.closeAllPages()
        }
    }

    Component {
        id: episodesPage

        EpisodesPage {}
    }

    Component {
        id: settingsPage

        SettingsPage {
            onBrowseFolder: (done, start) => root.browse("folder", qsTr("Choose a folder"), start || Quickshell.env("HOME"), done, null)
            onOpenProfiles: root.openPage(profilesPage, {})
            onStartTour: root.startTour()
            onBrowseSettings: done => root.browse("settings", qsTr("Choose a settings file"), Quickshell.env("HOME"), done, null)
            onLinkPair: root.openPage(linkPairPage, {})
            onLinkDevices: root.openPage(linkDevicesPage, {})
            onOpenSystem: id => osRoot.open(id)
        }
    }

    Component {
        id: linkPairPage

        LinkPairPage {}
    }

    Component {
        id: linkDevicesPage

        LinkDevicesPage {
            onConnect: root.openPage(linkPairPage, {})
        }
    }

    Component {
        id: profilesPage

        ProfilesPage {
            onEditProfile: id => root.openPage(profileEditPage, { profileId: id })
            onAddProfile: root.openPage(profileEditPage, { profileId: Profiles.add({}), isNew: true })
        }
    }

    Component {
        id: profileEditPage

        ProfileEditPage {
            onEditSteam: id => root.openPage(steamAccessPage, { profileId: id })
            onBrowseImage: done => root.browse("image", qsTr("Choose a picture"), "", done, null)
        }
    }

    Component {
        id: steamAccessPage

        SteamAccessPage {}
    }

    Component {
        id: steamAccountPage

        SteamAccountPage {}
    }

    Component {
        id: searchPage

        SearchPage {
            onPlay: card => root.play(card)
            onOpenDetails: card => root.details(card)
            onOpenCollection: c => root.openPage(musicListPage, { opened: c })
        }
    }
}
