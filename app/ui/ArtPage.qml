import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.components

// Pick a show's or movie's cover (2:3) or backdrop (16:9): every one TMDB has for it,
// what it has now, or your own picture. A pop-up like Settings; the d-pad moves around
// the grid, A picks, B goes back.
TvPage {
    id: root

    readonly property bool overlay: true
    // A big panel: the screen under it (header, bar) fades rather than being cut by its edges.
    readonly property bool coversScreen: true
    property real shown: 0

    // "cover" | "backdrop", and the show or movie ({ kind, title, year, tmdb, cover, backdrop }).
    property string field: "cover"
    property var item: ({})
    // done(path): the picture picked (a local file); not called when nothing was.
    property var done: null

    signal browseOwn(var done)

    readonly property bool tall: root.field === "cover"
    readonly property int cols: root.tall ? 6 : 3
    readonly property real tileW: root.tall ? 210 : 440
    readonly property real tileH: root.tall ? 315 : 248
    // null while TMDB is asked.
    property var found: null
    property bool saving: false
    property int index: 0

    // [{ kind: own|current|tmdb, url, thumb }]
    readonly property var tiles: {
        const t = [{ kind: "own" }];
        const cur = root.item?.[root.field] ?? "";
        if (cur)
            t.push({ kind: "current", url: cur, thumb: cur });
        for (const p of root.found ?? [])
            t.push({ kind: "tmdb", url: p.url, thumb: p.thumb });
        return t;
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
        Importer.art(root.item?.kind ?? "movie", root.item?.tmdb ?? 0, root.item?.title ?? "", root.item?.year ?? 0, j => {
            root.found = j ? (root.tall ? j.posters : j.backdrops) ?? [] : [];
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
                    root.done?.(p);
                    root.closed();
                }
            });
        } else if (t.kind === "current") {
            root.closed();
        } else {
            root.saving = true;
            Importer.savePicture(t.url, p => {
                root.saving = false;
                if (p) {
                    root.done?.(p);
                    root.closed();
                } else {
                    Sounds.play("error");
                }
            });
        }
    }

    function nav(a: string): bool {
        const n = root.tiles.length;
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
                text: root.saving ? qsTr("Saving the picture…") : root.found === null ? qsTr("Looking for pictures of %1…").arg(root.item?.title ?? "") : !Importer.key ? qsTr("Add a TMDB key in Settings → Watch to see more pictures. You can always use your own.") : root.found.length ? qsTr("%1 from TMDB, or use your own picture").arg(root.found.length) : qsTr("TMDB has no others for %1. You can use your own picture.").arg(root.item?.title ?? "")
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

            GridView {
                id: grid

                x: 56
                y: 150
                width: parent.width - 112
                height: parent.height - y - 24
                clip: true
                interactive: false
                cellWidth: width / root.cols
                cellHeight: root.tileH + 28
                topMargin: 8
                bottomMargin: 40
                model: root.tiles.length
                currentIndex: root.index
                highlight: Item {}
                highlightFollowsCurrentItem: true
                highlightRangeMode: GridView.ApplyRange
                preferredHighlightBegin: 40
                preferredHighlightEnd: height - 60
                highlightMoveDuration: 260

                delegate: Item {
                    id: cell

                    required property int index
                    readonly property var t: root.tiles[index] ?? ({})
                    readonly property bool on: root.index === index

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
                        onEntered: if (TvConfig.data.hoverFocus) root.index = cell.index
                        onClicked: {
                            root.index = cell.index;
                            root.pick(cell.index);
                        }
                    }
                }
            }
        }
    }
}
