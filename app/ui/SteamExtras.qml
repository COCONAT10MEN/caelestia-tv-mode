import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.components

// A Steam game's page, below its buttons (helpers/steam.py game): achievements,
// trailers, your screenshots, the store's screenshots, news and patch notes, and
// managing the game in Steam. Each is a row; up/down moves between them.
Item {
    id: root

    property int appid: 0
    property var game: null
    property bool active
    property real pixelScale: 1
    // A picture for news without its own.
    property string fallbackArt: ""

    property var info: null
    property int section: 0
    // Where you are in each row.
    property var at: ({})
    property string confirm: ""

    signal openAchievements
    signal playTrailers(var list, int index)
    signal viewImages(var list, int index)
    signal readNews(var item)

    readonly property bool installed: root.game?.installed ?? false

    function date(unix: real): string {
        return unix > 0 ? new Date(unix * 1000).toLocaleDateString(Qt.locale(), "d MMM yyyy") : "";
    }

    readonly property var sections: {
        const d = root.info, out = [];
        if (!d)
            return out;
        const a = d.achievements;
        if (a && a.total > 0)
            out.push({ key: "ach", title: qsTr("Achievements"), subtitle: qsTr("%1 of %2").arg(a.achieved).arg(a.total), items: [{ summary: true }].concat(a.list) });
        const movies = d.store?.movies ?? [];
        if (movies.length)
            out.push({ key: "movies", title: qsTr("Trailers"), items: movies.map(m => ({ title: m.title, cover: m.thumb, url: m.url })) });
        if ((d.shots ?? []).length)
            out.push({ key: "shots", title: qsTr("Your screenshots"), subtitle: String(d.shots.length), items: d.shots.map(s => ({ title: root.date(s.time), cover: s.thumb, full: s.full })) });
        const store = d.store?.screenshots ?? [];
        if (store.length)
            out.push({ key: "store", title: qsTr("Screenshots"), items: store.map(s => ({ title: "", cover: s.thumb, full: s.full })) });
        if ((d.news ?? []).length)
            out.push({ key: "news", title: qsTr("News and patch notes"), items: d.news.map(n => ({ title: n.title, cover: n.image || root.fallbackArt, sub: root.date(n.date), news: n })) });
        if (root.installed && root.appid > 0)
            out.push({ key: "manage", title: qsTr("Manage in Steam"), items: [
                    { id: "controller", title: qsTr("Controller layout"), icon: "sports_esports" },
                    { id: "verify", title: qsTr("Verify files"), icon: "verified" },
                    { id: "uninstall", title: root.confirm === "uninstall" ? qsTr("Press again to uninstall") : qsTr("Uninstall"), icon: "delete" }
                ] });
        return out;
    }
    readonly property var current: sections[section] ?? null
    readonly property int index: current ? Math.min(root.at[current.key] ?? 0, current.items.length - 1) : 0
    readonly property var focusedItem: current?.items[index] ?? null
    // The current row's top, for the page to scroll it into view.
    readonly property real focusY: rows.itemAt(root.section)?.y ?? 0

    function setIndex(key: string, i: int): void {
        const m = Object.assign({}, root.at);
        m[key] = i;
        root.at = m;
    }

    function nav(a: string): bool {
        const c = root.current;
        if (!c)
            return false;
        switch (a) {
        case "left":
        case "right":
            {
                const i = root.index + (a === "right" ? 1 : -1);
                if (i >= 0 && i < c.items.length)
                    root.setIndex(c.key, i);
                root.confirm = "";
                return true;
            }
        case "up":
            root.confirm = "";
            if (root.section === 0)
                return false;
            root.section--;
            return true;
        case "down":
            root.confirm = "";
            if (root.section < root.sections.length - 1)
                root.section++;
            return true;
        case "accept":
            root.activate(root.section, root.index);
            return true;
        }
        return false;
    }

    function activate(s: int, i: int): void {
        const c = root.sections[s], it = c?.items[i];
        if (!it)
            return;
        switch (c.key) {
        case "ach":
            root.openAchievements();
            break;
        case "movies":
            root.playTrailers(c.items, i);
            break;
        case "shots":
        case "store":
            root.viewImages(c.items.map(x => x.full), i);
            break;
        case "news":
            root.readNews(it.news);
            break;
        case "manage":
            if (it.id === "uninstall" && root.confirm !== "uninstall") {
                root.confirm = "uninstall";
                return;
            }
            root.confirm = "";
            Launcher.openSteamUrl(root.game?.id ?? ("steam:" + root.appid), ({ controller: "steam://controllerconfig/", verify: "steam://validate/", uninstall: "steam://uninstall/" })[it.id] + root.appid);
            break;
        }
    }

    // The Store's details, news, Deck rating and achievements: what's on this PC first,
    // then what's fetched.
    Process {
        id: proc

        running: root.appid > 0 && !!Steam.pluginDir
        command: Steam.command(["game", String(root.appid)].concat(Steam.accountArgs(Steam.ids)))
        environment: Steam.env()
        stdout: SplitParser {
            onRead: line => {
                try {
                    root.info = JSON.parse(line);
                } catch (e) {}
            }
        }
    }

    onSectionsChanged: if (section >= sections.length) section = Math.max(0, sections.length - 1)

    implicitHeight: col.implicitHeight

    Column {
        id: col

        width: parent.width
        spacing: 34

        Repeater {
            id: rows

            model: root.sections.length

            Item {
                id: rowItem

                required property int index
                readonly property var sec: root.sections[index] ?? ({ items: [] })
                readonly property bool here: root.section === index
                readonly property bool ach: sec.key === "ach"
                readonly property bool manage: sec.key === "manage"
                readonly property real tileW: ach ? 170 : manage ? 280 : 320
                readonly property real tileH: ach ? 170 : manage ? 158 : 180
                readonly property int at: here ? root.index : Math.min(root.at[sec.key] ?? 0, sec.items.length - 1)

                width: col.width
                height: heading.height + 10 + list.height + caption.height
                // Rows scrolled up past go away, rather than being cut at the top.
                opacity: root.active && rowItem.index < root.section ? 0 : 1

                Behavior on opacity {
                    NumberAnimation {
                        duration: 220
                    }
                }

                Row {
                    id: heading

                    x: 96
                    spacing: 14

                    TText {
                        text: rowItem.sec.title ?? ""
                        font.pixelSize: 26
                        font.weight: 600
                        opacity: rowItem.here && root.active ? 1 : 0.8
                    }

                    TText {
                        anchors.baseline: parent.children[0].baseline
                        visible: text !== ""
                        text: rowItem.sec.subtitle ?? ""
                        font.pixelSize: 18
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                    }
                }

                ListView {
                    id: list

                    y: heading.height + 10
                    width: parent.width
                    // Room for a focused tile (grown 10%, with its ring) inside the clip.
                    height: rowItem.tileH + 2 * 22
                    orientation: ListView.Horizontal
                    clip: true
                    interactive: false
                    leftMargin: 96
                    rightMargin: 96
                    spacing: 26
                    model: rowItem.sec.items.length
                    currentIndex: Math.max(0, rowItem.at)
                    highlight: Item {}
                    highlightFollowsCurrentItem: true
                    highlightRangeMode: ListView.ApplyRange
                    preferredHighlightBegin: 96
                    preferredHighlightEnd: width - 96 - rowItem.tileW
                    highlightMoveDuration: 300

                    delegate: Item {
                        id: cell

                        required property int index
                        readonly property var it: rowItem.sec.items[index] ?? ({})
                        readonly property bool on: root.active && rowItem.here && root.index === index

                        // Centred in the room left for a grown tile and its ring (ListView
                        // pins a tile's y to 0, so a transform moves it).
                        transform: Translate {
                            y: 22
                        }
                        width: rowItem.tileW
                        height: rowItem.tileH

                        function pick(): void {
                            root.section = rowItem.index;
                            root.setIndex(rowItem.sec.key, cell.index);
                        }

                        // Achievements (the count first, then each one) and Manage.
                        Rectangle {
                            id: achCard

                            visible: rowItem.ach || rowItem.manage
                            anchors.fill: parent
                            radius: 24
                            color: Qt.alpha(Colours.palette.m3surfaceContainerHighest, 0.7)
                            scale: cell.on ? 1.08 : achArea.containsMouse ? 1.04 : 1

                            Behavior on scale {
                                Anim {
                                    type: Anim.FastSpatial
                                }
                            }

                            FocusRing {
                                anchors.fill: parent
                                radius: 28
                                shown: cell.on
                            }

                            // The count
                            Column {
                                visible: rowItem.ach && (cell.it.summary ?? false)
                                anchors.centerIn: parent
                                width: parent.width - 36
                                spacing: 10

                                TText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: root.info?.achievements ? Math.round(100 * root.info.achievements.achieved / root.info.achievements.total) + "%" : ""
                                    font.pixelSize: 40
                                    font.weight: 700
                                }

                                Rectangle {
                                    width: parent.width
                                    height: 8
                                    radius: 4
                                    color: Qt.alpha(Colours.palette.m3onSurface, 0.14)

                                    Rectangle {
                                        width: parent.width * (root.info?.achievements ? root.info.achievements.achieved / root.info.achievements.total : 0)
                                        height: parent.height
                                        radius: 4
                                        color: Colours.palette.m3primary
                                    }
                                }

                                TText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: qsTr("All in Steam")
                                    font.pixelSize: 15
                                    color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
                                }
                            }

                            // Manage: what it does, with its icon.
                            Symbol {
                                visible: rowItem.manage
                                x: 24
                                y: 24
                                text: cell.it.icon ?? ""
                                size: 40
                                color: cell.it.id === "uninstall" && root.confirm === "uninstall" ? Colours.palette.m3error : Colours.palette.m3primary
                            }

                            TText {
                                visible: rowItem.manage
                                x: 24
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 22
                                width: parent.width - 48
                                elide: Text.ElideRight
                                text: cell.it.title ?? ""
                                font.pixelSize: 21
                                font.weight: 600
                                color: cell.it.id === "uninstall" && root.confirm === "uninstall" ? Colours.palette.m3error : Colours.palette.m3onSurface
                            }

                            // One achievement
                            Image {
                                visible: rowItem.ach && !(cell.it.summary ?? false)
                                anchors.centerIn: parent
                                width: 104
                                height: 104
                                source: rowItem.ach ? (cell.it.icon ?? "") : ""
                                sourceSize.width: Math.ceil(104 * root.pixelScale)
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                opacity: cell.it.achieved ? 1 : 0.32
                            }

                            Rectangle {
                                visible: rowItem.ach && !(cell.it.summary ?? false) && !(cell.it.achieved ?? false)
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: 12
                                width: 34
                                height: 34
                                radius: 17
                                color: Qt.alpha(Colours.palette.m3surface, 0.85)

                                Symbol {
                                    anchors.centerIn: parent
                                    text: "lock"
                                    size: 20
                                    fill: 1
                                    color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
                                }
                            }

                            MouseArea {
                                id: achArea

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: if (TvConfig.data.hoverFocus) cell.pick()
                                onClicked: {
                                    cell.pick();
                                    root.activate(rowItem.index, cell.index);
                                }
                            }
                        }

                        // Everything else: a picture (or an icon) with its name below.
                        Tile {
                            visible: !rowItem.ach && !rowItem.manage
                            width: parent.width
                            height: parent.height
                            title: cell.it.title ?? ""
                            showTitle: rowItem.manage || cover === ""
                            cover: rowItem.ach ? "" : (cell.it.cover ?? "")
                            icon: cell.it.icon ?? ""
                            focused: cell.on
                            pixelScale: root.pixelScale
                            onClicked: {
                                cell.pick();
                                root.activate(rowItem.index, cell.index);
                            }
                            onHovered: if (TvConfig.data.hoverFocus) cell.pick()

                            // Trailers play here, in TV mode's player.
                            Rectangle {
                                visible: rowItem.sec.key === "movies"
                                anchors.centerIn: parent
                                width: 64
                                height: 64
                                radius: 32
                                color: Qt.alpha("#000000", 0.55)

                                Symbol {
                                    anchors.centerIn: parent
                                    text: "play_arrow"
                                    size: 38
                                    fill: 1
                                    color: "white"
                                }
                            }
                        }
                    }
                }

                // About the selected one: its name and details.
                TText {
                    id: caption

                    x: 96
                    y: list.y + list.height
                    width: parent.width - 192
                    height: text !== "" ? implicitHeight + 4 : 0
                    elide: Text.ElideRight
                    text: {
                        const it = rowItem.sec.items[rowItem.at];
                        if (!it || rowItem.manage)
                            return "";
                        if (rowItem.ach) {
                            if (it.summary)
                                return qsTr("Unlocked %1 of %2 · open the full list in Steam").arg(root.info?.achievements?.achieved ?? 0).arg(root.info?.achievements?.total ?? 0);
                            const bits = [it.name + (it.desc ? " — " + it.desc : "")];
                            if (it.rarity > 0)
                                bits.push(qsTr("%1% of players").arg(it.rarity));
                            if (it.achieved && it.unlocked)
                                bits.push(qsTr("unlocked %1").arg(root.date(it.unlocked)));
                            return bits.join(" · ");
                        }
                        if (rowItem.sec.key === "news")
                            return [it.sub, it.title].filter(x => x).join(" · ");
                        return it.title ?? "";
                    }
                    font.pixelSize: 19
                    color: Qt.alpha(Colours.palette.m3onSurface, rowItem.here && root.active ? 0.9 : 0.6)
                }
            }
        }
    }
}
