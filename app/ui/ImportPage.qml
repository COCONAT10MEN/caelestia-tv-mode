import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.services
import qs.components

// Adding movies and shows: pick a folder, it's read and matched with TMDB, and then
// everything found is shown here to check (artwork, title, seasons, how sure the match
// is and why) before anything goes into the library. Also used for what the default
// folders found ("New in your folders").
//   list: up/down · → the item's actions · X include/skip · ≡ add them all
TvPage {
    id: root

    // "show" | "movie", or "auto" for the folders' finds.
    property string kind: "show"
    property string mergeInto: ""
    property bool started: false
    property int index: 0
    // list | actions | add
    property string zone: "list"
    property int action: 0

    signal browse(string mode, string title, string folder, var done, var cancelled)
    signal changeMatch(var candidate, var done)
    signal editCandidate(var candidate, var done)

    readonly property var items: Importer.candidates
    readonly property var current: items[index] ?? null
    readonly property int chosenCount: items.filter(c => c.include).length
    readonly property string phase: Importer.state === "idle" && root.started ? "done" : Importer.state
    readonly property var actions: current ? [
        { id: "match", label: qsTr("Change match"), icon: "travel_explore" },
        { id: "edit", label: qsTr("Edit"), icon: "edit" },
        { id: "toggle", label: current.include ? qsTr("Skip this") : qsTr("Add this"), icon: current.include ? "remove_circle" : "add_circle" }
    ] : []

    backdrop: current ? (current.backdrop || current.frame || "") : ""
    backLabel: Importer.state === "scanning" ? qsTr("Cancel") : qsTr("Back to Watch")
    hints: root.phase === "review" && root.items.length ? [
        { button: "accept", label: root.zone === "list" ? qsTr("Actions") : qsTr("Select") },
        { button: "x", label: root.current?.include ? qsTr("Skip") : qsTr("Add") },
        { button: "options", label: qsTr("Add %1").arg(root.chosenCount) },
        { button: "back", label: qsTr("Cancel") }
    ] : [
        { button: "back", label: Importer.state === "scanning" ? qsTr("Cancel") : qsTr("Back") }
    ]

    function confidence(c: var): var {
        switch (c?.confidence) {
        case "sure":
            return { icon: "verified", label: qsTr("Sure"), long: qsTr("Sure about this one"), fg: Colours.palette.m3onPrimaryContainer, bg: Colours.palette.m3primaryContainer };
        case "likely":
            return { icon: "help", label: qsTr("Probably"), long: qsTr("Probably right: give it a look"), fg: Colours.palette.m3onTertiaryContainer, bg: Colours.palette.m3tertiaryContainer };
        default:
            return { icon: "warning", label: qsTr("Not sure"), long: qsTr("Not sure: please check this one"), fg: Colours.palette.m3onErrorContainer, bg: Colours.palette.m3errorContainer };
        }
    }

    function summary(c: var): string {
        if (!c)
            return "";
        if (c.kind === "movie")
            return [qsTr("Movie"), c.year ? String(c.year) : "", Media.len(c.runtime)].filter(x => x).join(" · ");
        const n = c.seasons?.length ?? 0;
        const eps = (c.seasons ?? []).reduce((a, s) => a + s.episodes.length, 0);
        return [qsTr("TV show"), c.year ? String(c.year) : "", n === 1 ? qsTr("1 season") : qsTr("%1 seasons").arg(n), eps === 1 ? qsTr("1 episode") : qsTr("%1 episodes").arg(eps)].filter(x => x).join(" · ");
    }

    function img(p: string): string {
        return p ? (p.startsWith("/") ? "file://" + p : p) : "";
    }

    function pickFolder(): void {
        const k = root.kind === "movie" ? "movie" : "show";
        const start = (k === "movie" ? TvConfig.data.moviesFolder : TvConfig.data.showsFolder) || TvConfig.data.lastImportFolder || "";
        root.browse("video", k === "movie" ? qsTr("Choose a movie, or a folder of movies") : root.mergeInto ? qsTr("Choose the folder with the new episodes") : qsTr("Choose the show's folder"), start, path => {
            const dir = path.replace(/\/[^/]*\.[A-Za-z0-9]{2,4}$/, "") || path;
            TvConfig.data.lastImportFolder = dir;
            TvConfig.save();
            root.index = 0;
            root.zone = "list";
            Importer.scan(k, [path], root.mergeInto);
            root.started = true;
        }, () => {
            // (The page may be gone by the time the picker closes.)
            if (root && !root.started)
                root.closed();
        });
    }

    function runAction(id: string): void {
        const i = root.index;
        const c = root.current;
        if (!c)
            return;
        if (id === "toggle") {
            Importer.toggle(i);
        } else if (id === "match") {
            root.changeMatch(c, picked => {
                if (picked)
                    Importer.setCandidate(i, picked);
            });
        } else if (id === "edit") {
            root.editCandidate(c, edited => {
                if (edited)
                    Importer.setCandidate(i, edited);
            });
        }
    }

    function nav(a: string): bool {
        if (Importer.state === "scanning") {
            if (a === "back") {
                Importer.cancel();
                root.closed();
            }
            return true;
        }
        if (root.phase !== "review")
            return a !== "back";
        if (!root.items.length) {
            if (a === "accept") {
                root.pickFolder();
                return true;
            }
            if (a === "back") {
                Importer.cancel();
                return false;
            }
            return true;
        }
        switch (a) {
        case "up":
            if (root.zone === "list")
                root.index = Math.max(0, root.index - 1);
            else if (root.zone === "add")
                root.zone = "actions";
            return true;
        case "down":
            if (root.zone === "list")
                root.index = Math.min(root.items.length - 1, root.index + 1);
            else if (root.zone === "actions")
                root.zone = "add";
            return true;
        case "left":
            if (root.zone === "actions" && root.action > 0)
                root.action--;
            else
                root.zone = "list";
            return true;
        case "right":
            if (root.zone === "list") {
                root.zone = "actions";
                root.action = 0;
            } else if (root.zone === "actions")
                root.action = Math.min(root.actions.length - 1, root.action + 1);
            return true;
        case "accept":
            if (root.zone === "list") {
                root.zone = "actions";
                root.action = 0;
            } else if (root.zone === "actions") {
                root.runAction(root.actions[root.action].id);
            } else {
                Importer.confirm();
            }
            return true;
        case "x":
            Importer.toggle(root.index);
            return true;
        case "options":
            Importer.confirm();
            return true;
        case "prevPage":
            root.index = Math.max(0, root.index - 6);
            return true;
        case "nextPage":
            root.index = Math.min(root.items.length - 1, root.index + 6);
            return true;
        case "back":
            Importer.cancel();
            return false;
        }
        return false;
    }

    Component.onCompleted: {
        if (root.kind === "auto") {
            Importer.openReview();
            root.started = true;
        } else {
            Importer.state = "idle";
            Importer.candidates = [];
            Qt.callLater(root.pickFolder);
        }
    }

    // When everything is added, back to Watch (which shows what's new).
    onPhaseChanged: if (phase === "done") closeTimer.start()

    Timer {
        id: closeTimer

        interval: 450
        onTriggered: if (root.phase === "done") root.closed()
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.55)
    }

    // ------------------------------------------------------------------ title
    Column {
        x: 96
        y: 128
        spacing: 8

        TText {
            text: root.kind === "auto" ? qsTr("New in your folders") : root.mergeInto ? qsTr("Add episodes") : root.kind === "movie" ? qsTr("Add movies") : qsTr("Add TV shows")
            font.pixelSize: 56
            font.weight: 700
            font.letterSpacing: -1.2
        }

        TText {
            width: 1500
            elide: Text.ElideRight
            text: root.phase === "review" && root.items.length ? qsTr("Check what was found. Nothing is added until you press %1.").arg(Input.glyph("options")) : ""
            font.pixelSize: 21
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }
    }

    // ------------------------------------------------------------------ working
    Column {
        anchors.centerIn: parent
        width: 900
        spacing: 26
        opacity: root.phase === "scanning" || root.phase === "adding" || root.phase === "done" ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        LoadingDots {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.phase !== "done"
        }

        Symbol {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.phase === "done"
            text: "check_circle"
            fill: 1
            size: 72
            color: Colours.palette.m3primary
        }

        TText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            animate: true
            text: root.phase === "done" ? qsTr("Added") : Importer.progressText
            font.pixelSize: 34
            font.weight: 600
            elide: Text.ElideRight
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 520
            height: 8
            radius: 4
            visible: Importer.total > 0 && root.phase !== "done"
            color: Qt.alpha(Colours.palette.m3onSurface, 0.15)

            Rectangle {
                width: parent.width * Math.min(1, Importer.done / Math.max(1, Importer.total))
                height: parent.height
                radius: 4
                color: Colours.palette.m3primary

                Behavior on width {
                    Anim {
                        type: Anim.DefaultSpatial
                    }
                }
            }
        }

        TText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            visible: root.phase === "scanning"
            text: (TvConfig.data.metadataKey ?? "") ? qsTr("Reading names and folders, then matching with TMDB") : qsTr("Reading names and folders. Add a TMDB key in Settings for covers and episode names.")
            font.pixelSize: 19
            color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
        }
    }

    // ------------------------------------------------------------------ nothing
    Column {
        x: 96
        y: 300
        spacing: 22
        opacity: root.phase === "review" && root.items.length === 0 ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        TText {
            text: Importer.error || (root.mergeInto ? qsTr("No new episodes there") : qsTr("No new videos there"))
            font.pixelSize: 44
            font.weight: 700
        }

        TText {
            width: 1000
            wrapMode: Text.Wrap
            text: qsTr("Everything in that folder is already in your library, or it has no videos.")
            font.pixelSize: 22
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }

        PillButton {
            text: qsTr("Choose another folder")
            primary: true
            focused: true
            onClicked: root.pickFolder()
        }
    }

    // ------------------------------------------------------------------ review
    Item {
        anchors.fill: parent
        opacity: root.phase === "review" && root.items.length > 0 ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        // What was found
        ListView {
            id: list

            x: 96 - 12
            y: 236
            width: 640 + 24
            height: 1080 - y - 110
            clip: true
            layer.enabled: true
            layer.textureSize: Qt.size(Math.ceil(width * TvState.pixelScale), Math.ceil(height * TvState.pixelScale))
            layer.effect: EdgeFade {
                view: list
            }
            interactive: false
            leftMargin: 12
            rightMargin: 12
            topMargin: 10
            bottomMargin: 10
            spacing: 10
            // A count, not the rows: a change updates them in place instead of rebuilding
            // the list, which jumped back to the top.
            model: root.items.length

            // Rows added or gone: stay where you were.
            Connections {
                target: root

                function onItemsChanged(): void {
                    const y = list.contentY;
                    Qt.callLater(() => list.contentY = Math.max(list.originY, Math.min(y, list.originY + list.contentHeight - list.height)));
                }
            }
            currentIndex: root.index
            highlight: Item {}
            highlightFollowsCurrentItem: true
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: 120
            preferredHighlightEnd: height - 140
            highlightMoveDuration: 280

            add: Transition {
                NumberAnimation {
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: 260
                }
            }

            delegate: Item {
                id: row

                readonly property var modelData: root.items[index] ?? ({})
                required property int index
                readonly property bool on: root.index === index
                readonly property var conf: root.confidence(modelData)

                width: 640
                height: 116

                Rectangle {
                    anchors.fill: parent
                    radius: 24
                    color: row.on ? Colours.palette.m3surfaceContainerHigh : Qt.alpha(Colours.palette.m3surfaceContainer, 0.75)
                    opacity: row.modelData.include ? 1 : 0.55

                    Behavior on color {
                        CAnim {}
                    }

                    Behavior on opacity {
                        Anim {
                            type: Anim.FastEffects
                        }
                    }
                }

                FocusRing {
                    anchors.fill: parent
                    radius: 28
                    shown: row.on && root.zone === "list"
                }

                ClippingRectangle {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 60
                    height: 90
                    radius: 10
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.1)
                    opacity: row.modelData.include ? 1 : 0.5

                    Image {
                        anchors.fill: parent
                        source: root.img(row.modelData.cover || row.modelData.frame || "")
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.height: Math.ceil(90 * root.pixelScale)
                        asynchronous: true
                    }

                    Symbol {
                        anchors.centerIn: parent
                        visible: !(row.modelData.cover || row.modelData.frame)
                        text: row.modelData.kind === "show" ? "live_tv" : "movie"
                        size: 28
                        opacity: 0.6
                    }
                }

                Column {
                    x: 90
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - badge.width - 30
                    spacing: 4

                    TText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: row.modelData.title
                        font.pixelSize: 22
                        font.weight: 600
                        font.strikeout: !row.modelData.include
                    }

                    TText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: row.modelData.include ? root.summary(row.modelData) : qsTr("Skipped: won't be added")
                        font.pixelSize: 16
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                    }
                }

                Rectangle {
                    id: badge

                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    width: badgeRow.implicitWidth + 22
                    height: 36
                    radius: 18
                    color: row.conf.bg
                    opacity: row.modelData.include ? 1 : 0.5

                    Row {
                        id: badgeRow

                        anchors.centerIn: parent
                        spacing: 6

                        Symbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.conf.icon
                            fill: 1
                            size: 20
                            color: row.conf.fg
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.conf.label + (row.modelData.accuracy ? " · " + row.modelData.accuracy + "%" : "")
                            font.pixelSize: 15
                            font.weight: 600
                            color: row.conf.fg
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: if (TvConfig.data.hoverFocus) root.index = row.index
                    onClicked: {
                        root.index = row.index;
                        root.zone = "list";
                    }
                }
            }
        }

        // The focused find, in full
        Item {
            id: detail

            x: 800
            y: 236
            width: 1024
            height: 1080 - y - 110

            readonly property var c: root.current
            readonly property var conf: root.confidence(c)

            ClippingRectangle {
                id: hero

                width: parent.width
                height: 330
                radius: 28
                color: Qt.alpha(Colours.palette.m3onSurface, 0.08)

                Image {
                    id: heroImg

                    anchors.fill: parent
                    source: root.img(detail.c?.backdrop || detail.c?.frame || "")
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: Math.ceil(1024 * root.pixelScale)
                    asynchronous: true
                    opacity: status === Image.Ready ? 1 : 0

                    Behavior on opacity {
                        Anim {
                            type: Anim.DefaultEffects
                        }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop {
                            position: 0.35
                            color: "transparent"
                        }
                        GradientStop {
                            position: 1
                            color: Qt.rgba(0, 0, 0, 0.82)
                        }
                    }
                }

                Column {
                    x: 210
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 24
                    width: parent.width - x - 30
                    spacing: 4

                    TText {
                        width: parent.width
                        animate: true
                        text: detail.c?.title ?? ""
                        font.pixelSize: 44
                        font.weight: 700
                        font.letterSpacing: -0.8
                        elide: Text.ElideRight
                        color: "white"
                    }

                    TText {
                        width: parent.width
                        animate: true
                        text: root.summary(detail.c)
                        font.pixelSize: 19
                        elide: Text.ElideRight
                        color: Qt.rgba(1, 1, 1, 0.82)
                    }
                }
            }

            // Poster, over the backdrop's corner
            Item {
                x: 24
                y: 330 - 225 + 60
                width: 150
                height: 225

                RectangularShadow {
                    anchors.fill: parent
                    radius: 16
                    blur: 30
                    offset.y: 10
                    color: Qt.rgba(0, 0, 0, 0.55)
                }

                ClippingRectangle {
                    anchors.fill: parent
                    radius: 16
                    color: Colours.palette.m3surfaceContainerHighest

                    Image {
                        anchors.fill: parent
                        source: root.img(detail.c?.cover || "")
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.height: Math.ceil(225 * root.pixelScale)
                        asynchronous: true
                    }

                    Column {
                        anchors.centerIn: parent
                        visible: !(detail.c?.cover)
                        spacing: 6

                        Symbol {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: detail.c?.kind === "show" ? "live_tv" : "movie"
                            size: 40
                            opacity: 0.6
                        }

                        TText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: qsTr("No cover")
                            font.pixelSize: 14
                            opacity: 0.6
                        }
                    }
                }
            }

            Column {
                x: 200
                y: 330 + 22
                width: parent.width - x
                spacing: 14

                // How sure, and why
                Rectangle {
                    width: parent.width
                    height: confCol.implicitHeight + 28
                    radius: 20
                    color: Qt.alpha(detail.conf.bg, 0.9)

                    Behavior on color {
                        CAnim {}
                    }

                    Column {
                        id: confCol

                        x: 20
                        y: 14
                        width: parent.width - 40
                        spacing: 6

                        Row {
                            spacing: 10

                            Symbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: detail.conf.icon
                                fill: 1
                                size: 24
                                color: detail.conf.fg
                            }

                            TText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: detail.conf.long + (detail.c?.accuracy ? "  ·  " + qsTr("%1% match").arg(detail.c.accuracy) : "")
                                font.pixelSize: 19
                                font.weight: 600
                                color: detail.conf.fg
                            }
                        }

                        Repeater {
                            model: (detail.c?.notes ?? []).slice(0, 3)

                            TText {
                                required property string modelData

                                width: confCol.width
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                text: "•  " + modelData
                                font.pixelSize: 16
                                color: Qt.alpha(detail.conf.fg, 0.88)
                            }
                        }

                        TText {
                            visible: (detail.c?.notes ?? []).length === 0
                            text: detail.c?.tmdb ? qsTr("The name, year and seasons all match TMDB.") : qsTr("The file names are clear.")
                            font.pixelSize: 16
                            color: Qt.alpha(detail.conf.fg, 0.88)
                        }
                    }
                }

                TText {
                    width: parent.width
                    visible: text !== ""
                    text: detail.c?.description ?? ""
                    font.pixelSize: 18
                    lineHeight: 1.35
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.82)
                }

                // Where everything came from.
                TText {
                    width: parent.width
                    visible: text !== ""
                    text: Sources.brief(detail.c)
                    font.pixelSize: 15
                    lineHeight: 1.3
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                }

                // Seasons as they'll be added
                Flow {
                    width: parent.width
                    spacing: 8
                    visible: detail.c?.kind === "show"

                    Repeater {
                        model: detail.c?.seasons ?? []

                        Rectangle {
                            required property var modelData

                            readonly property var nums: modelData.episodes.map(e => e.number)
                            readonly property int tmdbCount: detail.c?.tmdbSeasons?.[String(modelData.number)] ?? 0

                            width: seasonText.implicitWidth + 26
                            height: 36
                            radius: 18
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                            TText {
                                id: seasonText

                                anchors.centerIn: parent
                                text: (modelData.number === 0 ? qsTr("Specials") : qsTr("Season %1").arg(modelData.number)) + " · " + (parent.tmdbCount ? qsTr("%1 of %2").arg(modelData.episodes.length).arg(parent.tmdbCount) : qsTr("E%1–%2").arg(Math.min(...parent.nums)).arg(Math.max(...parent.nums)))
                                font.pixelSize: 15
                                font.weight: 500
                            }
                        }
                    }
                }

                TText {
                    width: parent.width
                    visible: detail.c?.kind === "movie"
                    elide: Text.ElideMiddle
                    text: detail.c?.path ?? ""
                    font.pixelSize: 15
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.5)
                }
            }

            // Actions for this one
            Row {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                spacing: 14

                Repeater {
                    model: root.actions

                    PillButton {
                        required property var modelData
                        required property int index

                        text: modelData.label
                        icon: modelData.icon
                        button: ""
                        fontSize: 19
                        focused: root.zone === "actions" && root.action === index
                        onClicked: {
                            root.zone = "actions";
                            root.action = index;
                            root.runAction(modelData.id);
                        }
                    }
                }
            }

            PillButton {
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                text: root.chosenCount === 0 ? qsTr("Nothing to add") : root.chosenCount === 1 ? qsTr("Add 1 to library") : qsTr("Add %1 to library").arg(root.chosenCount)
                primary: root.chosenCount > 0
                button: "options"
                fontSize: 20
                focused: root.zone === "add"
                onClicked: Importer.confirm()
            }
        }
    }
}
