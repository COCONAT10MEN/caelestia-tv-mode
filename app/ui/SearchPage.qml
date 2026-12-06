import QtQuick
import qs.services
import qs.components

// Search everything: games, movies, shows and apps. The on-screen keyboard is on the
// left (a physical keyboard types too), results on the right as you type. Move right
// off the keyboard (or press ≡) to reach the results.
TvPage {
    id: root

    property string query: ""
    // "keys" or "results"
    property string zone: "keys"
    property int index: 0
    readonly property bool typing: zone === "keys"

    signal play(var card)
    signal openDetails(var card)

    readonly property var results: {
        const q = root.query.trim().toLowerCase();
        if (q === "")
            return [];
        const _ = History.items;
        const out = [];
        const score = t => {
            const s = (t || "").toLowerCase();
            if (s.startsWith(q))
                return 0;
            if (s.split(/[\s\-_:.]+/).some(w => w.startsWith(q)))
                return 1;
            return s.includes(q) ? 2 : -1;
        };
        for (const g of Library.games) {
            const sc = score(g.title);
            if (sc >= 0)
                out.push([sc, Shared.gameCard(g)]);
        }
        for (const m of Media.items) {
            const sc = score(m.title);
            if (sc >= 0)
                out.push([sc, Media.card(m)]);
        }
        for (const a of Apps.visible) {
            const sc = score(a.title);
            if (sc >= 0)
                out.push([sc + 0.5, a]);
        }
        return out.sort((x, y) => x[0] - y[0] || x[1].title.localeCompare(y[1].title)).slice(0, 40).map(x => x[1]);
    }
    readonly property var focused: zone === "results" && results.length ? results[Math.min(index, results.length - 1)] : null

    backLabel: qsTr("Back")
    hints: zone === "keys" ? [
        { button: "accept", label: qsTr("Type") },
        { button: "x", label: qsTr("Delete") },
        { button: "details", label: qsTr("Space") },
        { button: "options", label: qsTr("Results") },
        { button: "back", label: qsTr("Back") }
    ] : [
        { button: "accept", label: root.focused?.type === "media" && root.focused?.mediaKind === "show" ? qsTr("Open") : (root.focused?.cta ?? qsTr("Open")) },
        { button: "details", label: qsTr("Details") },
        { button: "back", label: qsTr("Keyboard") }
    ]

    onResultsChanged: if (index >= results.length) index = Math.max(0, results.length - 1)

    function typeText(t: string): void {
        keyboard.type(t);
    }

    function activate(c: var): void {
        if (!c)
            return;
        if (c.type === "media" && c.mediaKind === "show")
            root.openDetails(c);
        else
            root.play(c);
    }

    function nav(a: string): bool {
        const cols = 5;
        if (root.zone === "keys") {
            const lastRow = keyboard.row === keyboard.rows.length;
            const atRight = lastRow ? keyboard.col === keyboard.bottomKeys.length - 1 : keyboard.col === 9;
            if ((a === "right" && atRight) || a === "options") {
                if (root.results.length) {
                    root.zone = "results";
                    root.index = 0;
                }
                return true;
            }
            if (a === "back")
                return false;
            keyboard.nav(a);
            return true;
        }
        switch (a) {
        case "left":
            if (root.index % cols > 0)
                root.index--;
            else
                root.zone = "keys";
            return true;
        case "right":
            if (root.index % cols < cols - 1 && root.index < root.results.length - 1)
                root.index++;
            return true;
        case "up":
            if (root.index >= cols)
                root.index -= cols;
            return true;
        case "down":
            if (root.index + cols < root.results.length)
                root.index += cols;
            return true;
        case "accept":
            root.activate(root.focused);
            return true;
        case "details":
            if (root.focused)
                root.openDetails(root.focused);
            return true;
        case "back":
            root.zone = "keys";
            return true;
        }
        return true;
    }

    TText {
        x: 96
        y: 150
        text: qsTr("Search")
        font.pixelSize: 56
        font.weight: 700
    }

    // The query
    Rectangle {
        x: 96
        y: 240
        width: keyboard.implicitWidth
        height: 68
        radius: 34
        color: Colours.palette.m3surfaceContainer
        border.width: root.zone === "keys" ? 3 : 0
        border.color: Colours.palette.m3primary

        Symbol {
            x: 22
            anchors.verticalCenter: parent.verticalCenter
            text: "search"
            size: 28
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }

        TText {
            id: queryText

            x: 64
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 24
            elide: Text.ElideLeft
            text: root.query !== "" ? root.query : qsTr("Games, movies, shows, apps")
            font.pixelSize: 24
            color: root.query !== "" ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.5)
        }

        // Caret
        Rectangle {
            x: queryText.x + (root.query !== "" ? Math.min(queryText.width, queryText.contentWidth) + 3 : 0)
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            height: 30
            radius: 1.5
            color: Colours.palette.m3primary
            visible: root.zone === "keys"

            SequentialAnimation on opacity {
                loops: Animation.Infinite
                // (Only while it shows: a blink that runs unseen redraws the screen forever.)
                running: root.zone === "keys" && root.visible && TvState.onScreen

                NumberAnimation {
                    to: 0
                    duration: 500
                }
                NumberAnimation {
                    to: 1
                    duration: 500
                }
            }
        }
    }

    Keyboard {
        id: keyboard

        x: 96
        y: 340
        text: root.query
        opacity: root.zone === "keys" ? 1 : 0.55
        onEdited: t => {
            root.query = t;
            root.index = 0;
        }
        onDone: {
            if (root.results.length) {
                root.zone = "results";
                root.index = 0;
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }
    }

    // Results
    TText {
        x: 800
        y: 160
        text: root.query.trim() === "" ? "" : root.results.length === 0 ? qsTr("Nothing matches “%1”").arg(root.query.trim()) : root.results.length === 1 ? qsTr("1 result") : qsTr("%1 results").arg(root.results.length)
        font.pixelSize: 24
        font.weight: 600
        color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
    }

    TText {
        x: 800
        y: 250
        width: 900
        visible: root.query.trim() === ""
        wrapMode: Text.Wrap
        text: qsTr("Type to search your games, movies, shows and apps.")
        font.pixelSize: 26
        color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
    }

    GridView {
        id: grid

        x: 800 - 20
        y: 210
        width: 1024 + 40
        height: 1080 - y - 100
        clip: true
        leftMargin: 20
        topMargin: 24
        cellWidth: 200
        cellHeight: 230 + 80
        interactive: false
        currentIndex: root.index
        highlightFollowsCurrentItem: false
        model: root.results.length

        onCurrentIndexChanged: {
            const rowTop = Math.floor(currentIndex / 5) * cellHeight - topMargin;
            scroll.to = Math.max(-topMargin, Math.min(rowTop, Math.max(-topMargin, contentHeight - height + 20)));
            scroll.restart();
        }

        NumberAnimation {
            id: scroll

            target: grid
            property: "contentY"
            duration: 320
            easing.type: Easing.OutCubic
        }

        delegate: Item {
            id: cell

            required property int index
            readonly property var card: root.results[index] ?? null
            readonly property bool on: root.zone === "results" && root.index === index

            width: grid.cellWidth
            height: grid.cellHeight
            z: on ? 2 : 0

            Tile {
                width: 160
                height: 230
                title: cell.card?.title ?? ""
                cover: cell.card?.cover ?? ""
                icon: cell.card?.icon ?? ""
                badge: cell.card?.badge ?? ""
                // The name is under the tile already.
                showTitle: false
                progress: cell.card?.progress ?? 0
                focused: cell.on
                pixelScale: root.pixelScale
                onHovered: {
                    root.zone = "results";
                    root.index = cell.index;
                }
                onClicked: root.activate(cell.card)
            }

            TText {
                y: 230 + 14
                width: 160
                elide: Text.ElideRight
                text: cell.card?.title ?? ""
                font.pixelSize: 17
                font.weight: 500
            }

            TText {
                y: 230 + 38
                width: 160
                elide: Text.ElideRight
                text: cell.card?.kind ?? ""
                font.pixelSize: 14
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }
        }
    }
}
