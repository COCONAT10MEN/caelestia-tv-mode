import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components

// "Change match": search TMDB, AniList and TVmaze for the right movie or show and pick it
// from its poster, or keep the entry as the file names say. Every option shows how well
// it fits (its name, year and length against what the files say) and where it's from:
// the best guess is only a guess, and you know it when you see it. A show that's only one
// season here (askSeason) may be a later one of the show you pick: then that's asked too.
TvPage {
    id: root

    property string kind: "movie"
    property string query: ""
    property int year: 0
    property int currentId: 0
    property var results: []
    property bool searching: false
    property bool searched: false
    // -1 the search field, 0 "keep the names", 1.. results
    property int index: 1
    property bool editing: false

    // "Keep the file names" ("source": the online source's own details).
    property string keepLabel: qsTr("Keep the file names")
    property string keepSub: qsTr("No TMDB details; frames from the video")
    property bool askSeason: false
    // The season it's matched to now (of currentId).
    property int currentSeason: 0
    // Straight to the seasons of this TMDB show ("Which season is it?").
    property int seasonsOf: 0
    // The show whose seasons are shown (step two), and those.
    property var show: null
    property var parts: []
    // Something else to pick, from these ([{ title, sub, poster, overview, ... }]):
    // the shows to combine with, or what to separate. picked() gives the one chosen.
    property var choices: null
    property string heading: ""
    property string explain: ""

    // {source, id, accuracy, season}, or null: keep the file names.
    signal picked(var pick)

    readonly property var sourceNames: ({ tmdb: "TMDB", anilist: "AniList", tvmaze: "TVmaze" })

    function grade(a: int): color {
        return a >= 85 ? Colours.palette.m3primary : a >= 65 ? Colours.palette.m3tertiary : Colours.palette.m3error;
    }

    readonly property bool hasKey: (TvConfig.data.metadataKey ?? "") !== ""
    readonly property bool typing: editing
    // More than one row: smaller, so that two whole rows fit.
    readonly property bool many: tiles.length > 7
    readonly property int cols: many ? 9 : 7
    readonly property var tiles: root.choices ? root.choices : root.show ? root.parts.map(p => ({ season: p.number, title: qsTr("Season %1").arg(p.number), sub: [p.name, p.year ? String(p.year) : "", qsTr("%1 eps").arg(p.episodes)].filter(x => x).join(" · "), poster: p.poster, overview: p.overview, year: p.year, name: p.name })) : [{ keep: true }].concat(results)

    scrim: "page"
    backLabel: qsTr("Back")
    hints: root.editing ? [
        { button: "accept", label: qsTr("Type") },
        { button: "x", label: qsTr("Delete") },
        { button: "options", label: qsTr("Search") },
        { button: "back", label: qsTr("Cancel") }
    ] : [
        { button: "accept", label: root.index < 0 ? qsTr("Type") : qsTr("Pick") },
        { button: "back", label: qsTr("Back") }
    ]

    function run(): void {
        if (!root.query.trim())
            return;
        root.searching = true;
        Importer.search(root.kind, root.query.trim(), root.year, list => {
            root.results = list;
            root.searching = false;
            root.searched = true;
            root.index = list.length ? 1 : 0;
        });
    }

    function choose(i: int): void {
        const t = root.tiles[i];
        if (!t || root.searching)
            return;
        if (root.choices) {
            root.picked(t);
            root.closed();
            return;
        }
        if (root.show) {
            root.picked({ source: "tmdb", id: root.show.id, accuracy: root.show.accuracy ?? 0, season: t.season });
            root.closed();
            return;
        }
        if (root.askSeason && !t.keep && (t.source ?? "tmdb") === "tmdb") {
            root.askWhich(t);
            return;
        }
        root.picked(t.keep ? null : { source: t.source ?? "tmdb", id: t.id, accuracy: t.accuracy ?? 0 });
        root.closed();
    }

    // Its seasons, the likeliest one focused; a show with one season needs no asking.
    function askWhich(t: var): void {
        root.searching = true;
        Importer.parts(t.id, (parts, title) => {
            if (!root)
                return;
            root.searching = false;
            if (parts.length < 2 && !root.seasonsOf) {
                root.picked({ source: "tmdb", id: t.id, accuracy: t.accuracy ?? 0 });
                root.closed();
                return;
            }
            root.resultIndex = root.index;
            root.parts = parts;
            root.show = Object.assign({}, t, { title: title || t.title });
            const words = root.query.toLowerCase();
            const named = parts.findIndex(p => p.name && words.includes(p.name.toLowerCase()) && p.name.toLowerCase() !== root.show.title.toLowerCase());
            const now = t.id === root.currentId ? parts.findIndex(p => p.number === root.currentSeason) : -1;
            root.index = Math.max(0, named >= 0 ? named : now);
        });
    }
    property int resultIndex: 1

    function typeText(t: string): void {
        keyboard.type(t);
    }

    function nav(a: string): bool {
        if (root.editing) {
            if (a === "back") {
                root.editing = false;
                return true;
            }
            if (a === "options") {
                root.editing = false;
                root.run();
                return true;
            }
            keyboard.nav(a);
            return true;
        }
        // Back from the seasons to the results.
        if (a === "back" && root.show && !root.seasonsOf) {
            root.show = null;
            root.index = root.resultIndex;
            return true;
        }
        switch (a) {
        case "up":
            if (root.index >= root.cols)
                root.index -= root.cols;
            else if (!root.show && !root.choices)
                root.index = -1;
            return true;
        case "down":
            if (root.index < 0)
                root.index = 0;
            else if (root.index + root.cols < root.tiles.length)
                root.index += root.cols;
            return true;
        case "left":
            if (root.index > 0)
                root.index--;
            return true;
        case "right":
            if (root.index >= 0 && root.index < root.tiles.length - 1)
                root.index++;
            return true;
        case "accept":
            if (root.index < 0) {
                keyboard.text = root.query;
                keyboard.row = 1;
                keyboard.col = 0;
                root.editing = true;
            } else {
                root.choose(root.index);
            }
            return true;
        case "x":
            if (root.index < 0)
                root.query = "";
            return true;
        }
        return false;
    }

    Component.onCompleted: root.choices ? root.index = 0 : root.seasonsOf ? root.askWhich({ id: root.seasonsOf, title: root.query }) : root.run()

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.6)
    }

    TText {
        x: 96
        y: 128
        width: 1728
        elide: Text.ElideRight
        text: root.heading ? root.heading : root.show || root.seasonsOf ? qsTr("Which season of %1 is it?").arg(root.show?.title ?? root.query) : root.kind === "show" ? qsTr("Which show is it?") : qsTr("Which movie is it?")
        font.pixelSize: 56
        font.weight: 700
        font.letterSpacing: -1.2
    }

    // Search field
    Rectangle {
        id: field

        x: 96
        y: 214
        width: 820
        height: 64
        radius: 32
        color: Qt.alpha(Colours.palette.m3surfaceContainerHigh, 0.9)
        border.width: root.editing ? 3 : 0
        border.color: Colours.palette.m3primary
        visible: !root.show && !root.seasonsOf && !root.choices

        FocusRing {
            anchors.fill: parent
            radius: height / 2
            shown: root.index < 0 && !root.editing
        }

        Symbol {
            x: 22
            anchors.verticalCenter: parent.verticalCenter
            text: "search"
            size: 28
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }

        TText {
            x: 64
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 90
            elide: Text.ElideLeft
            text: (root.editing ? keyboard.text : root.query) || (root.kind === "show" ? qsTr("Search TMDB, AniList and TVmaze") : qsTr("Search TMDB and AniList"))
            font.pixelSize: 22
            color: (root.editing ? keyboard.text : root.query) ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.5)
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.IBeamCursor
            onClicked: {
                root.index = -1;
                root.nav("accept");
            }
        }
    }

    TText {
        x: 96
        anchors.verticalCenter: field.verticalCenter
        visible: root.show !== null || root.explain !== ""
        width: 1728
        elide: Text.ElideRight
        text: root.explain ? root.explain : qsTr("“%1” has one season here. Pick the one it really is, and it gets that season's names, pictures and skip times.").arg(root.query)
        font.pixelSize: 21
        color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
    }

    Row {
        x: root.seasonsOf ? 96 : field.x + field.width + 24
        anchors.verticalCenter: field.verticalCenter
        spacing: 12
        visible: root.searching

        LoadingDots {
            anchors.verticalCenter: parent.verticalCenter
            scale: 0.5
        }

        TText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.seasonsOf ? qsTr("Getting its seasons…") : qsTr("Searching…")
            font.pixelSize: 19
        }
    }

    TText {
        x: field.x + field.width + 24
        anchors.verticalCenter: field.verticalCenter
        visible: !root.hasKey && !root.choices && !root.searching && !root.show && !root.seasonsOf
        width: 800
        wrapMode: Text.Wrap
        text: qsTr("No TMDB key, so only AniList and TVmaze. Add one in Settings → Watch for the most results.")
        font.pixelSize: 19
        color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
    }

    GridView {
        id: grid

        x: 96 - 14
        y: 328 - topMargin
        width: 1728 + 28
        height: root.many ? 20 + 2 * cellHeight : 1080 - y - 100
        clip: true
        interactive: false
        topMargin: root.many ? 20 : 36
        leftMargin: 14
        cellWidth: (1728 + 14) / root.cols
        cellHeight: Math.round((cellWidth - 28) * 1.5) + 86
        model: root.tiles.length
        currentIndex: Math.max(0, root.index)
        highlight: Item {}
        highlightFollowsCurrentItem: true
        highlightRangeMode: GridView.ApplyRange
        preferredHighlightBegin: topMargin
        preferredHighlightEnd: height
        highlightMoveDuration: 300
        opacity: root.searching ? 0.4 : 1

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        delegate: Item {
            id: cell

            required property int index
            readonly property var t: root.tiles[index] ?? {}
            readonly property bool on: root.index === index && !root.editing

            width: grid.cellWidth
            height: grid.cellHeight
            z: on ? 2 : 0

            Item {
                id: poster

                width: cell.width - 28
                height: Math.round(width * 1.5)
                scale: cell.on ? 1.05 : 1
                transformOrigin: Item.Bottom

                Behavior on scale {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                ClippingRectangle {
                    anchors.fill: parent
                    radius: 18
                    color: cell.t.keep ? Qt.alpha(Colours.palette.m3onSurface, 0.08) : Colours.palette.m3surfaceContainerHigh

                    Image {
                        anchors.fill: parent
                        visible: !cell.t.keep
                        source: cell.t.poster ? (cell.t.poster.startsWith("/") ? "file://" : "") + cell.t.poster : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: Math.ceil(poster.width * 1.05 * root.pixelScale)
                        asynchronous: true
                    }

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 30
                        spacing: 10
                        visible: cell.t.keep || !cell.t.poster

                        Symbol {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: cell.t.keep ? "description" : "image_not_supported"
                            size: 44
                            opacity: 0.75
                        }

                        TText {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: cell.t.keep ? root.keepLabel : qsTr("No poster")
                            font.pixelSize: 17
                            font.weight: 600
                        }

                        TText {
                            width: parent.width
                            visible: cell.t.keep === true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: root.keepSub
                            font.pixelSize: 14
                            opacity: 0.65
                        }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -5
                    radius: 23
                    color: "transparent"
                    border.width: 4
                    border.color: Colours.palette.m3primary
                    opacity: cell.on ? 1 : 0

                    Behavior on opacity {
                        Anim {
                            type: Anim.FastEffects
                        }
                    }
                }

                // How well it fits: green-ish (primary) is a close match, then amber, then red.
                Rectangle {
                    visible: !cell.t.keep && (cell.t.accuracy ?? 0) > 0
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 10
                    width: accText.implicitWidth + 20
                    height: 30
                    radius: 15
                    color: Qt.rgba(0, 0, 0, 0.72)

                    TText {
                        id: accText

                        anchors.centerIn: parent
                        text: qsTr("%1% match").arg(cell.t.accuracy ?? 0)
                        font.pixelSize: 15
                        font.weight: 700
                        color: root.grade(cell.t.accuracy ?? 0)
                    }
                }

                Rectangle {
                    visible: root.currentId > 0 && !root.choices && (cell.t.season ? root.show?.id === root.currentId && cell.t.season === root.currentSeason : !cell.t.keep && (cell.t.source ?? "tmdb") === "tmdb" && cell.t.id === root.currentId)
                    x: 10
                    y: 10
                    width: curText.implicitWidth + 18
                    height: 28
                    radius: 14
                    color: Colours.palette.m3primary

                    TText {
                        id: curText

                        anchors.centerIn: parent
                        text: qsTr("CURRENT")
                        font.pixelSize: 12
                        font.weight: 700
                        font.letterSpacing: 1.2
                        color: Colours.palette.m3onPrimary
                    }
                }
            }

            Column {
                y: poster.height + 12 + (cell.on ? 10 : 0)
                width: poster.width
                spacing: 2

                Behavior on y {
                    Anim {
                        type: Anim.FastSpatial
                    }
                }

                TText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: cell.t.keep ? root.query : (cell.t.title ?? "")
                    font.pixelSize: 18
                    font.weight: 600
                }

                TText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: cell.t.sub !== undefined ? cell.t.sub : cell.t.keep ? qsTr("As it is now") : [cell.t.year ? String(cell.t.year) : qsTr("Year unknown"), root.sourceNames[cell.t.source ?? "tmdb"]].join(" · ")
                    font.pixelSize: 15
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: if (TvConfig.data.hoverFocus) if (!root.editing) root.index = cell.index
                onClicked: root.choose(cell.index)
            }
        }
    }

    TText {
        x: 96
        y: 330 + 380
        visible: !root.searching && !root.show && (root.searched && root.results.length === 0)
        text: qsTr("Nothing found for “%1”. Try another name.").arg(root.query)
        font.pixelSize: 22
        color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
    }

    // Overview of the focused result
    TText {
        x: 96
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 100
        width: 1100
        visible: (root.index > 0 || root.show !== null || root.choices !== null) && !root.editing && !root.many
        text: root.tiles[root.index]?.overview ?? ""
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        font.pixelSize: 18
        color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
    }

    // On-screen keyboard (controller only: a real keyboard types straight into the field)
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 96
        width: keyboard.implicitWidth + 56
        height: keyboard.implicitHeight + 56
        radius: 32
        color: Colours.palette.m3surfaceContainerHigh
        opacity: root.editing && Input.usingPad ? 1 : 0
        visible: opacity > 0
        z: 10

        transform: Translate {
            y: root.editing ? 0 : -16

            Behavior on y {
                Anim {
                    type: Anim.FastSpatial
                }
            }
        }

        Behavior on opacity {
            Anim {
                type: Anim.FastEffects
            }
        }

        MouseArea {
            anchors.fill: parent
        }

        Keyboard {
            id: keyboard

            anchors.centerIn: parent
            onEdited: t => root.query = t
            onDone: {
                root.editing = false;
                root.run();
            }
        }
    }
}
