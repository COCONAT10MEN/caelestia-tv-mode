import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import qs.services
import qs.components

// Browse the disk with the controller: folders and videos (or images). A opens a
// folder or picks a file; X picks the folder you are in (a show's folder); B goes up.
TvPage {
    id: root

    // "video" or "image"
    property string mode: "video"
    property string folder: Quickshell.env("HOME") + "/Videos"
    property int index: 0
    // -1 while on the quick places row
    property int place: -1

    // Shown as the page title instead of the default.
    property string title: ""
    property bool didPick: false

    signal picked(string path)
    // Closed without choosing anything.
    signal cancelled

    Component.onDestruction: if (!root.didPick) root.cancelled()

    function pick(path: string): void {
        root.didPick = true;
        root.picked(path);
        root.dismiss();
    }

    readonly property var videoExt: ["*.mkv", "*.mp4", "*.m4v", "*.avi", "*.mov", "*.webm", "*.wmv", "*.flv", "*.ts", "*.m2ts", "*.mpg", "*.mpeg", "*.ogv"]
    readonly property var imageExt: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.avif"]
    readonly property var subExt: ["aqt", "ass", "ass2", "dfxp", "gz", "idx", "js", "json", "json3", "jss", "lrc", "mks", "mpl", "mpl2", "pjs", "rt", "sami", "sbv", "scc", "smi", "smil", "srt", "srv1", "srv2", "srv3", "ssa", "stl", "sub", "sup", "ttml", "ttxt", "txt", "usf", "vtt", "webvtt", "xml", "ytt", "zip"].map(e => "*." + e)
    readonly property bool filesOnly: root.mode === "image" || root.mode === "subtitle"
    readonly property string home: Quickshell.env("HOME")

    backLabel: qsTr("Back")
    scrim: "none"
    hints: !root.filesOnly ? [
        { button: "accept", label: qsTr("Open") },
        { button: "x", label: qsTr("Use this folder") },
        { button: "back", label: qsTr("Up") }
    ] : [
        { button: "accept", label: qsTr("Open") },
        { button: "back", label: qsTr("Up") }
    ]

    // A start folder that does not exist (no ~/Videos): fall back to home.
    Timer {
        running: true
        interval: 400
        onTriggered: if (model.status !== FolderListModel.Ready && root.folder !== root.home) root.folder = root.home
    }

    function shortPath(p: string): string {
        return p.startsWith(root.home) ? "~" + p.slice(root.home.length) : p;
    }

    function open(i: int): void {
        if (i < 0 || i >= list.count)
            return;
        const path = String(model.get(i, "filePath"));
        if (model.get(i, "fileIsDir")) {
            root.folder = path;
            root.index = 0;
        } else {
            root.pick(path);
        }
    }

    function up(): bool {
        if (root.folder === "/" || root.folder === "")
            return false;
        const parent = root.folder.replace(/\/[^/]+\/?$/, "") || "/";
        const was = root.folder;
        root.folder = parent;
        // Land on the folder we came from.
        restore.name = was.slice(was.lastIndexOf("/") + 1);
        restore.restart();
        return true;
    }

    Timer {
        id: restore

        property string name

        interval: 60
        onTriggered: {
            for (let i = 0; i < model.count; i++)
                if (model.get(i, "fileName") === name) {
                    root.index = i;
                    return;
                }
            root.index = 0;
        }
    }

    function nav(a: string): bool {
        if (root.place >= 0) {
            switch (a) {
            case "left":
                root.place = Math.max(0, root.place - 1);
                return true;
            case "right":
                root.place = Math.min(places.count - 1, root.place + 1);
                return true;
            case "down":
                root.place = -1;
                return true;
            case "accept":
                root.folder = places.model[root.place].path;
                root.place = -1;
                return true;
            case "up":
                return true;
            }
        }
        switch (a) {
        case "up":
            if (root.index === 0)
                root.place = 0;
            root.index = Math.max(0, root.index - 1);
            return true;
        case "down":
            root.index = Math.min(list.count - 1, root.index + 1);
            return true;
        case "prevPage":
            root.index = Math.max(0, root.index - 8);
            return true;
        case "nextPage":
            root.index = Math.min(list.count - 1, root.index + 8);
            return true;
        case "accept":
            root.open(root.index);
            return true;
        case "x":
            if (!root.filesOnly)
                root.pick(root.folder);
            return true;
        case "back":
            return root.up();
        case "left":
        case "right":
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: Colours.palette.m3surfaceContainerLowest
    }

    FolderListModel {
        id: model

        folder: "file://" + root.folder
        showDirsFirst: true
        showFiles: root.mode !== "folder"
        showHidden: false
        showDotAndDotDot: false
        sortCaseSensitive: false
        caseSensitive: false
        nameFilters: root.mode === "video" ? root.videoExt : root.mode === "subtitle" ? root.subExt : root.imageExt
        onFolderChanged: root.index = 0
    }

    Column {
        x: 96
        y: 120
        spacing: 10

        TText {
            text: root.title || (root.mode === "folder" ? qsTr("Choose a folder") : root.mode === "video" ? qsTr("Choose a video or a folder") : root.mode === "subtitle" ? qsTr("Choose a subtitle file") : qsTr("Choose an image"))
            font.pixelSize: 56
            font.weight: 700
            font.letterSpacing: -1.1
        }

        TText {
            width: 1500
            elide: Text.ElideMiddle
            text: root.shortPath(root.folder)
            font.pixelSize: 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }
    }

    // "Use this folder", for the mouse (X on the controller).
    PillButton {
        x: 1920 - 96 - width
        y: 132
        visible: !root.filesOnly
        text: qsTr("Use this folder")
        icon: ""
        button: "x"
        primary: true
        fontSize: 20
        onClicked: root.pick(root.folder)
    }

    // Quick places
    Row {
        x: 96
        y: 252
        spacing: 12

        Repeater {
            id: places

            model: (TvConfig.data.showsFolder ? [{ label: qsTr("TV shows"), path: TvConfig.data.showsFolder, icon: "live_tv" }] : []).concat(TvConfig.data.moviesFolder ? [{ label: qsTr("Movies"), path: TvConfig.data.moviesFolder, icon: "movie" }] : []).concat([
                { label: qsTr("Home"), path: root.home, icon: "home" },
                { label: qsTr("Videos"), path: root.home + "/Videos", icon: "movie" },
                { label: qsTr("Downloads"), path: root.home + "/Downloads", icon: "download" },
                { label: qsTr("Drives"), path: "/mnt", icon: "hard_drive" },
                { label: qsTr("Media"), path: "/run/media/" + (Quickshell.env("USER") || ""), icon: "usb" }
            ])

            Chip {
                required property var modelData
                required property int index

                text: modelData.label
                selected: root.folder === modelData.path
                focused: root.place === index
                fontSize: 17

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.folder = parent.modelData.path
                }
            }
        }
    }

    ListView {
        id: list

        x: 96
        y: 320
        width: 1728
        height: 1080 - y - 120
        clip: true
        model: model
        currentIndex: root.index
        highlightMoveDuration: 180
        preferredHighlightBegin: height * 0.3
        preferredHighlightEnd: height * 0.7
        highlightRangeMode: ListView.ApplyRange
        spacing: 6

        delegate: Item {
            id: row

            required property int index
            required property string fileName
            required property bool fileIsDir
            required property string filePath
            readonly property bool on: root.index === index && root.place < 0

            width: list.width
            height: 64

            Rectangle {
                anchors.fill: parent
                radius: 18
                color: row.on ? Colours.palette.m3secondaryContainer : (hover.containsMouse ? Qt.alpha(Colours.palette.m3onSurface, 0.08) : "transparent")

                Behavior on color {
                    CAnim {}
                }
            }

            FocusRing {
                anchors.fill: parent
                radius: 18
                shown: row.on
            }

            Symbol {
                x: 22
                anchors.verticalCenter: parent.verticalCenter
                text: row.fileIsDir ? "folder" : (root.mode === "video" ? "movie" : root.mode === "subtitle" ? "subtitles" : "image")
                size: 30
                color: row.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3primary
            }

            TText {
                x: 72
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 100
                elide: Text.ElideMiddle
                text: row.fileName
                font.pixelSize: 23
                color: row.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
            }

            MouseArea {
                id: hover

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.index === row.index)
                        root.open(row.index);
                    root.index = row.index;
                }
            }
        }
    }

    TText {
        x: 96
        y: 340
        visible: list.count === 0 && model.status === FolderListModel.Ready
        text: root.mode === "folder" ? qsTr("No folders here. Press %1 to use this one.").arg(Input.glyph("x")) : root.mode === "video" ? qsTr("No folders or videos here.") : root.mode === "subtitle" ? qsTr("No folders or subtitle files here.") : qsTr("No folders or images here.")
        font.pixelSize: 24
        color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
    }
}
