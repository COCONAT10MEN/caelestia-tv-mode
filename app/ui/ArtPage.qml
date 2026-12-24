import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.components

// Pick a show's or movie's cover (2:3) or backdrop (16:9): every one TMDB, AniList and
// TVmaze have for it, its online source's own, what it has now, or your own picture. Each
// says where it's from, its size and the language of the text on it, and LT / RT (or the
// chips) show one source or language at a time. A picks, B goes back.
TvPage {
    id: root

    readonly property bool overlay: true
    // A big panel: the screen under it (header, bar) fades rather than being cut by its edges.
    readonly property bool coversScreen: true
    property real shown: 0

    // "cover" | "backdrop", and the show or movie ({ kind, title, year, tmdb, cover, backdrop }).
    property string field: "cover"
    property var item: ({})
    // done(path, from): the picture picked (a local file) and where it's from ("tmdb" ...,
    // "you"); not called when nothing was.
    property var done: null

    signal browseOwn(var done)

    readonly property bool tall: root.field === "cover"
    readonly property int cols: root.tall ? 6 : 3
    readonly property real tileW: root.tall ? 190 : 440
    readonly property real tileH: root.tall ? 285 : 248
    // null while the sources are asked.
    property var found: null
    // The online source's own picture ("" until it answers, or it has none).
    property string theirs: ""
    property var failed: []
    property bool saving: false
    property int index: 0
    // The chips over the grid (up from its first row).
    property bool chipsFocused: false
    property string filter: "all"

    // [{ id, label }]: every source that has some, then by the text on them.
    readonly property var filters: {
        const list = root.pictures, out = [{ id: "all", label: qsTr("All") }];
        for (const src of [...new Set(list.map(p => p.src))])
            out.push({ id: src, label: Sources.name(src) });
        const add = (id, label, f) => {
            const n = list.filter(f).length;
            if (n && n < list.length)
                out.push({ id: id, label: label });
        };
        add("season", qsTr("This season"), p => p.season > 0);
        add("none", qsTr("No text"), p => p.src === "tmdb" && !p.lang);
        add("mine", root.langName(root.myLang), p => p.lang === root.myLang);
        return out.length > 2 ? out : [];
    }
    readonly property string myLang: Qt.locale().name.slice(0, 2) || "en"
    function langName(code: string): string {
        const n = Qt.locale(code).nativeLanguageName.replace("American ", "").replace(/ \(.*/, "");
        return n ? n.charAt(0).toUpperCase() + n.slice(1) : code.toUpperCase();
    }

    // [{ url, thumb, src, lang, w, h, season }]
    readonly property var pictures: (root.theirs ? [{ url: root.theirs, thumb: root.theirs, src: "plugin:" + root.item.plugin, lang: "", w: 0, h: 0, season: 0 }] : []).concat(root.found ?? [])
    // [{ kind: own|current|found, ... }]
    readonly property var tiles: {
        const t = [{ kind: "own" }];
        const cur = root.item?.[root.field] ?? "";
        if (cur)
            t.push({ kind: "current", url: cur, thumb: cur, src: Sources.of(root.item, root.field) });
        const f = root.filter;
        for (const p of root.pictures)
            if (f === "all" || p.src === f || (f === "season" && p.season > 0) || (f === "none" && p.src === "tmdb" && !p.lang) || (f === "mine" && p.lang === root.myLang))
                t.push(Object.assign({ kind: "found" }, p));
        return t;
    }
    function setFilter(i: int): void {
        const n = root.filters.length;
        if (!n)
            return;
        root.filter = root.filters[(i + n) % n].id;
        root.index = Math.min(root.index, root.tiles.length - 1);
    }
    readonly property int filterIndex: Math.max(0, filters.findIndex(x => x.id === filter))

    // "TMDB · 2000 × 3000 · English"
    function about(t: var): string {
        return [t.src ? Sources.name(t.src) : "", t.w ? t.w + "×" + t.h : "", t.src === "tmdb" && t.kind === "found" ? (t.lang ? t.lang.toUpperCase() : qsTr("no text")) : ""].filter(x => x).join(" · ").replace(/^./, c => c.toUpperCase());
    }

    readonly property var src: root.morphFrom ?? { x: 960 - 200, y: 540 - 40, width: 400, height: 80, radius: 40 }
    readonly property var dest: ({ x: (1920 - 1560) / 2, y: 70, width: 1560, height: 940 })

    function lerp(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }

    function img(p: string): string {
        return p ? (p.startsWith("/") ? "file://" + p : p) : "";
    }

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 320
    hints: [
        { button: "accept", label: root.tiles[root.index]?.kind === "own" ? qsTr("Choose a file") : qsTr("Use this") },
        { button: "back", label: qsTr("Back") }
    ]

    Component.onCompleted: {
        root.shown = 1;
        Importer.art(root.item ?? {}, j => {
            if (!root)
                return;
            root.found = j ? (root.tall ? j.posters : j.backdrops) ?? [] : [];
            root.failed = j?.failed ?? [];
        });
        if (root.item?.source === "plugin")
            SourcePlugins.fetchItem(root.item.plugin, root.item.kind, root.item.remote, full => {
                if (root)
                    root.theirs = full?.[root.field] ?? "";
            });
    }
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 320 : 560
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    function pick(i: int): void {
        const t = root.tiles[i];
        if (!t || root.saving)
            return;
        if (t.kind === "own") {
            root.browseOwn(p => {
                if (p) {
                    root.done?.(p, "you");
                    root.closed();
                }
            });
        } else if (t.kind === "current") {
            root.closed();
        } else if (t.url.startsWith("/")) {
            root.done?.(t.url, t.src);
            root.closed();
        } else {
            root.saving = true;
            Importer.savePicture(t.url, p => {
                if (!root)
                    return;
                root.saving = false;
                if (p) {
                    root.done?.(p, t.src);
                    root.closed();
                } else {
                    Sounds.play("error");
                }
            });
        }
    }

    function nav(a: string): bool {
        const n = root.tiles.length;
        if (a === "prevPage" || a === "nextPage") {
            root.setFilter(root.filterIndex + (a === "nextPage" ? 1 : -1));
            return true;
        }
        if (root.chipsFocused) {
            if (a === "left" || a === "right")
                root.setFilter(Math.max(0, Math.min(root.filters.length - 1, root.filterIndex + (a === "right" ? 1 : -1))));
            else if (a === "down" || a === "accept")
                root.chipsFocused = false;
            return a !== "back";
        }
        switch (a) {
        case "left":
            if (root.index % root.cols > 0)
                root.index--;
            return true;
        case "right":
            if (root.index % root.cols < root.cols - 1 && root.index + 1 < n)
                root.index++;
            return true;
        case "up":
            if (root.index >= root.cols)
                root.index -= root.cols;
            else if (root.filters.length)
                root.chipsFocused = true;
            return true;
        case "down":
            if (root.index + root.cols < n)
                root.index += root.cols;
            else if (Math.floor(root.index / root.cols) < Math.floor((n - 1) / root.cols))
                root.index = n - 1;
            return true;
        case "accept":
            root.pick(root.index);
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45 * root.shown)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    Rectangle {
        x: root.lerp(root.src.x, root.dest.x, root.shown)
        y: root.lerp(root.src.y, root.dest.y, root.shown)
        width: root.lerp(root.src.width, root.dest.width, root.shown)
        height: root.lerp(root.src.height, root.dest.height, root.shown)
        radius: root.lerp(root.src.radius ?? 36, 44, root.shown)
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1))
        clip: true

        MouseArea {
            anchors.fill: parent
        }

        Item {
            width: root.dest.width
            height: root.dest.height
            opacity: Math.max(0, root.shown * 1.8 - 0.8)

            TText {
                id: heading

                x: 68
                y: 40
                text: root.tall ? qsTr("Choose a cover") : qsTr("Choose a backdrop")
                font.pixelSize: 44
                font.weight: 700
            }

            TText {
                x: 68
                y: heading.y + heading.height + 2
                width: parent.width - 136 - hintsTop.width
                elide: Text.ElideRight
text: {
                    if (root.saving)
                        return qsTr("Saving the picture…");
                    const t = root.item?.title ?? "";
                    if (root.found === null)
                        return qsTr("Looking for pictures of %1…").arg(t);
                    const n = root.pictures.length;
                    return (n ? qsTr("%1 pictures of %2").arg(n).arg(t) : qsTr("Nobody has others for %1. You can use your own picture.").arg(t)) + (root.failed.length ? qsTr(" · %1 didn't answer").arg(root.failed.map(x => Sources.name(x)).join(", ")) : "") + (Importer.key ? "" : qsTr(" · add a TMDB key in Settings for many more"));
                }
                font.pixelSize: 19
                color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
            }

            Hints {
                id: hintsTop

                anchors.right: parent.right
                anchors.rightMargin: 52
                y: 56
                showHome: false
                hints: root.hints
            }

            Row {
                id: chips

                x: 68
                y: 142
                spacing: 12
                opacity: root.filters.length ? 1 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: 200
                    }
                }

                SubTabGlyph {
                    button: "prevPage"
                }

                Repeater {
                    model: root.filters

                    Chip {
                        required property var modelData
                        required property int index

                        text: modelData.label
                        accent: root.filterIndex === index
                        focused: root.chipsFocused && root.filterIndex === index

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.setFilter(index)
                        }
                    }
                }

                SubTabGlyph {
                    button: "nextPage"
                }
            }

            GridView {
                id: grid

                x: 56
                y: 196
                width: parent.width - 112
                // Whole rows only.
                height: 2 * cellHeight + 12
                clip: true
                interactive: false
                cellWidth: width / root.cols
                cellHeight: root.tileH + 62
                topMargin: 8
                bottomMargin: 4
                model: root.tiles.length
                currentIndex: root.index
                highlight: Item {}
                highlightFollowsCurrentItem: true
                highlightRangeMode: GridView.ApplyRange
                preferredHighlightBegin: 8
                preferredHighlightEnd: height - 4
                highlightMoveDuration: 260

                delegate: Item {
                    id: cell

                    required property int index
                    readonly property var t: root.tiles[index] ?? ({})
                    readonly property bool on: root.index === index && !root.chipsFocused

                    width: grid.cellWidth
                    height: grid.cellHeight

                    ClippingRectangle {
                        id: tile

                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 6
                        width: root.tileW
                        height: root.tileH
                        radius: 18
                        color: cell.t.kind === "own" ? Qt.alpha(Colours.palette.m3onSurface, 0.06) : "#1a1418"
                        scale: cell.on ? 1.04 : 1

                        Behavior on scale {
                            NumberAnimation {
                                duration: 200
                                easing.type: Easing.OutCubic
                            }
                        }

                        Image {
                            anchors.fill: parent
                            visible: cell.t.kind !== "own"
                            source: cell.t.kind !== "own" ? root.img(cell.t.thumb ?? "") : ""
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: Math.ceil(root.tileW * 1.2)
                            asynchronous: true
                            opacity: status === Image.Ready ? 1 : 0

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: 220
                                }
                            }
                        }

                        Column {
                            anchors.centerIn: parent
                            visible: cell.t.kind === "own"
                            spacing: 10

                            Symbol {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "add_photo_alternate"
                                size: 44
                                color: Colours.palette.m3primary
                            }

                            TText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: qsTr("Your own picture")
                                font.pixelSize: 18
                                font.weight: 600
                            }
                        }

                        // What it has now.
                        Rectangle {
                            visible: cell.t.kind === "current"
                            x: 10
                            y: 10
                            width: curText.implicitWidth + 18
                            height: curText.implicitHeight + 10
                            radius: height / 2
                            color: Qt.rgba(0, 0, 0, 0.6)

                            TText {
                                id: curText

                                anchors.centerIn: parent
                                text: qsTr("NOW")
                                font.pixelSize: 12
                                font.weight: 700
                                font.letterSpacing: 1.3
                            }
                        }
                    }

                    TText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: tile.y + tile.height + 14
                        width: root.tileW
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: root.about(cell.t)
                        font.pixelSize: 14
                        color: Qt.alpha(Colours.palette.m3onSurface, cell.on ? 0.95 : 0.6)
                    }

                    FocusRing {
                        anchors.fill: tile
                        radius: tile.radius
                        scale: tile.scale
                        shown: cell.on
                    }

                    MouseArea {
                        anchors.fill: tile
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: if (TvConfig.data.hoverFocus) {
                            root.chipsFocused = false;
                            root.index = cell.index;
                        }
                        onClicked: {
                            root.chipsFocused = false;
                            root.index = cell.index;
                            root.pick(cell.index);
                        }
                    }
                }
            }
        }
    }
}
