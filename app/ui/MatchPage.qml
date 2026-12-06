import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components

// "Change match": search TMDB for the right movie or show and pick it from its poster,
// or keep the entry as the file names say. Opens with what was found already listed.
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

    signal picked(int tmdbId)

    readonly property bool hasKey: (TvConfig.data.metadataKey ?? "") !== ""
    readonly property bool typing: editing
    readonly property int cols: 7
    readonly property var tiles: [{ keep: true }].concat(results)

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
        if (!root.hasKey || !root.query.trim())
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
        if (!t)
            return;
        root.picked(t.keep ? 0 : t.id);
        root.closed();
    }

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
        switch (a) {
        case "up":
            if (root.index >= root.cols)
                root.index -= root.cols;
            else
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

    Component.onCompleted: {
        if (root.hasKey)
            root.run();
        else
            root.index = 0;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.6)
    }

    TText {
        x: 96
        y: 128
        text: root.kind === "show" ? qsTr("Which show is it?") : qsTr("Which movie is it?")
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
            text: (root.editing ? keyboard.text : root.query) || qsTr("Search TMDB")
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

    Row {
        x: field.x + field.width + 24
        anchors.verticalCenter: field.verticalCenter
        spacing: 12
        visible: root.searching

        LoadingDots {
            anchors.verticalCenter: parent.verticalCenter
            scale: 0.5
        }

        TText {
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Searching…")
            font.pixelSize: 19
        }
    }

    TText {
        x: field.x + field.width + 24
        anchors.verticalCenter: field.verticalCenter
        visible: !root.hasKey
        width: 800
        wrapMode: Text.Wrap
        text: qsTr("Add a TMDB key in Settings → Watch to search TMDB.")
        font.pixelSize: 19
        color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
    }

    GridView {
        id: grid

        x: 96 - 14
        y: 292
        width: 1728 + 28
        height: 1080 - y - 100
        clip: true
        interactive: false
        topMargin: 36
        leftMargin: 14
        cellWidth: (1728 + 28) / root.cols
        cellHeight: Math.round((cellWidth - 28) * 1.5) + 86
        model: root.tiles.length
        currentIndex: Math.max(0, root.index)
        highlight: Item {}
        highlightFollowsCurrentItem: true
        highlightRangeMode: GridView.ApplyRange
        preferredHighlightBegin: 0
        preferredHighlightEnd: height - 40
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
                        source: cell.t.poster ? "file://" + cell.t.poster : ""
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
                            text: cell.t.keep ? qsTr("Keep the file names") : qsTr("No poster")
                            font.pixelSize: 17
                            font.weight: 600
                        }

                        TText {
                            width: parent.width
                            visible: cell.t.keep === true
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: qsTr("No TMDB details; frames from the video")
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

                Rectangle {
                    visible: !cell.t.keep && cell.t.id === root.currentId && root.currentId > 0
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
                    text: cell.t.keep ? qsTr("As the files say") : (cell.t.year ? String(cell.t.year) : qsTr("Year unknown"))
                    font.pixelSize: 15
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: if (!root.editing) root.index = cell.index
                onClicked: root.choose(cell.index)
            }
        }
    }

    TText {
        x: 96
        y: 330 + 380
        visible: root.hasKey && root.searched && !root.searching && root.results.length === 0
        text: qsTr("Nothing on TMDB for “%1”. Try another name.").arg(root.query)
        font.pixelSize: 22
        color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
    }

    // Overview of the focused result
    TText {
        x: 96
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 100
        width: 1100
        visible: root.index > 0 && !root.editing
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
