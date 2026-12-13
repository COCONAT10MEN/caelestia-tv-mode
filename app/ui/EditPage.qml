import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components

// Edit anything in TV mode: the title, year, description, cover and backdrop of a movie
// or show (plus a new TMDB match and its episodes), and the title, description, cover
// and backdrop of a Steam / ATLauncher game or an app. Edits to games and apps only
// change TV mode: Steam, ATLauncher and the app itself are never touched.
// Also edits a find in the import review before it's added ("candidate").
TvPage {
    id: root

    // "media" | "game" | "app" | "candidate"
    property string mode: "media"
    // The library id (media / game / app), or the candidate itself.
    property string itemId: ""
    property var candidate: null
    property var done: null
    property int index: 0
    property string editing: ""
    property string draft: ""
    property string confirm: ""
    property bool rebuilding: false

    signal browseImage(var done)
    // A show's or movie's cover / backdrop: TMDB's, the current one, or your own (ArtPage).
    signal pickArt(string field, var item, var done)
    signal changeMatch(string kind, string query, int year, int currentId, var done)
    signal openEpisodes(string showId)
    // The item was removed from the library: everything about it closes.
    signal removed

    readonly property bool typing: editing !== ""
    readonly property var media: mode === "media" ? Media.find(itemId) : null
    readonly property var game: mode === "game" ? Library.find(itemId) : null
    readonly property var app: null
    property var cand: candidate ? JSON.parse(JSON.stringify(candidate)) : null

    // What's shown now (edits included).
    readonly property var shown: {
        if (mode === "media")
            return media ? Object.assign({}, media, { title: media.title, year: media.year, description: media.description, cover: media.cover, backdrop: media.backdrop }) : {};
        if (mode === "candidate")
            return cand ? Object.assign({}, cand, { title: cand.title, year: cand.year, description: cand.description, cover: cand.coverFile || cand.cover, backdrop: cand.backdropFile || cand.backdrop || cand.frame, src: Object.assign({}, cand.src ?? {}, cand.coverFile ? { cover: "you" } : {}, cand.backdropFile ? { backdrop: "you" } : {}) }) : {};
        const x = mode === "game" ? game : app;
        return x ? { title: x.title, description: x.description, cover: x.cover, backdrop: x.hero || x.header || "" } : {};
    }
    readonly property bool external: mode === "game" || mode === "app"
    readonly property string sourceName: mode === "app" ? qsTr("the app") : (game?.source === "steam" ? "Steam" : game?.source === "atlauncher" ? "ATLauncher" : qsTr("its launcher"))

    readonly property var rows: {
        const r = [];
        // Where each thing came from, beside its name (only for shows and movies).
        const from = f => root.mode === "media" || root.mode === "candidate" ? [Sources.from(root.shown, f)].filter(x => x).map(x => " · " + x).join("") : "";
        r.push({ id: "title", kind: "text", label: qsTr("Title") + from("details"), value: root.shown.title ?? "" });
        if (root.mode === "media" || root.mode === "candidate")
            r.push({ id: "year", kind: "text", label: qsTr("Year"), value: root.shown.year ? String(root.shown.year) : "" });
        r.push({ id: "description", kind: "text", label: qsTr("Description") + (root.shown.description ? from("details") : ""), value: root.shown.description ?? "" });
        r.push({ id: "cover", kind: "image", label: qsTr("Cover") + from("cover"), sub: qsTr("A 2:3 picture (a poster)"), value: root.shown.cover ?? "" });
        r.push({ id: "backdrop", kind: "image", label: qsTr("Backdrop") + from("backdrop"), sub: qsTr("A 16:9 picture; it also sets the accent colour"), value: root.shown.backdrop ?? "" });
        // From an online source: its own details, or matched like a folder you add.
        if (root.mode === "media" && root.media?.source === "plugin") {
            const src = SourcePlugins.name(root.media.plugin);
            const busy = SourcePlugins.looking.includes(root.itemId);
            r.push({ id: "info", kind: "action", icon: "travel_explore", label: busy ? qsTr("Looking it up…") : root.media.info === "lookup" ? qsTr("Details: online (TMDB, AniList, TVmaze)") : qsTr("Details: from %1").arg(src), sub: SourcePlugins.lastError || (root.media.info === "lookup" ? qsTr("Press to go back to %1's own").arg(src) : qsTr("Press to look it up online instead, like the shows and movies you add from folders")) });
        }
        if (root.mode === "media" && root.media?.source !== "link" && root.media?.source !== "plugin") {
            const ids = root.media?.ids ?? {};
            const on = root.media?.tmdb ? "TMDB" : ids.anilist ? "AniList" : ids.tvmaze ? "TVmaze" : "";
            r.push({ id: "match", kind: "action", icon: "travel_explore", label: root.rebuilding ? qsTr("Matching…") : qsTr("Change match"), sub: on ? qsTr("Matched on %1. Search TMDB, AniList and TVmaze for another.").arg(on) : qsTr("Not matched: from the file names") });
        }
        if ((root.mode === "media" || root.mode === "candidate") && root.shown.kind === "show") {
            const lines = Sources.showLines(root.shown);
            if (lines.length)
                r.push({ id: "sources", kind: "info", label: qsTr("Where the rest came from"), value: lines.map(l => l.label + ": " + l.value).join("\n") });
        }
        // (A source's own seasons come back as it lists them, so they aren't edited here.)
        if (root.mode === "media" && root.media?.kind === "show" && root.media?.source !== "plugin")
            r.push({ id: "episodes", kind: "action", icon: "format_list_numbered", label: qsTr("Episodes and seasons"), sub: qsTr("Move, renumber, rename or remove episodes") });
        if (root.external)
            r.push({ id: "reset", kind: "action", icon: "restart_alt", label: qsTr("Reset to %1's").arg(root.sourceName), sub: Overrides.has(root.itemId) ? qsTr("Undo every edit made here") : qsTr("Nothing edited yet") });
        if (root.mode === "media")
            r.push({ id: "remove", kind: "action", icon: "delete", danger: true, label: root.confirm === "remove" ? qsTr("Press again to remove") : (root.media?.kind === "show" ? qsTr("Remove show from library") : qsTr("Remove movie from library")), sub: root.media?.source === "plugin" ? qsTr("Still on %1; downloaded files stay where they are").arg(SourcePlugins.name(root.media.plugin)) : qsTr("The files stay where they are") });
        return r;
    }
    readonly property var current: rows[index] ?? null

    backdrop: root.shown.backdrop ?? ""
    backLabel: qsTr("Done")
    hints: root.editing ? [
        { button: "accept", label: qsTr("Type") },
        { button: "x", label: qsTr("Delete") },
        { button: "options", label: qsTr("Save") },
        { button: "back", label: qsTr("Cancel") }
    ] : [
        { button: "accept", label: root.current?.kind === "image" ? qsTr("Choose picture") : qsTr("Select") },
        { button: "x", label: root.current?.kind === "image" ? qsTr("Reset picture") : "" },
        { button: "back", label: qsTr("Done") }
    ].filter(h => h.label)

    function img(p: string): string {
        return p ? (p.startsWith("/") ? "file://" + p : p) : "";
    }

    function set(fields: var): void {
        if (root.mode === "media") {
            // Picked by you: kept when an online source brings its details up to date.
            const art = {};
            for (const k of ["cover", "backdrop"])
                if (k in fields)
                    art[k] = !!fields[k];
            Media.update(root.itemId, Object.keys(art).length ? Object.assign({}, fields, { artSet: Object.assign({}, root.media?.artSet ?? {}, art) }) : fields);
        } else if (root.mode === "candidate") {
            const c = Object.assign({}, root.cand);
            if ("title" in fields)
                c.title = fields.title;
            if ("year" in fields)
                c.year = fields.year;
            if ("description" in fields)
                c.description = fields.description;
            if ("cover" in fields) {
                c.coverFile = fields.cover;
                if (!fields.cover)
                    delete c.coverFile;
            }
            if ("backdrop" in fields) {
                c.backdropFile = fields.backdrop;
                if (!fields.backdrop)
                    delete c.backdropFile;
            }
            c.edited = true;
            root.cand = c;
        } else {
            const o = {};
            for (const k in fields)
                o[k === "backdrop" ? "hero" : k] = fields[k];
            Overrides.set(root.itemId, o);
        }
    }

    function startEdit(id: string): void {
        root.draft = id === "year" ? (root.shown.year ? String(root.shown.year) : "") : (root.shown[id] ?? "");
        keyboard.text = root.draft;
        keyboard.row = id === "year" ? 0 : 1;
        keyboard.col = 0;
        root.editing = id;
    }

    function finishEdit(save: bool): void {
        if (save) {
            const v = root.draft.trim();
            if (root.editing === "year")
                root.set({ year: parseInt(v) || 0 });
            else if (root.editing === "title" && v === "")
                ;
            else
                root.set({ [root.editing]: v });
        }
        root.editing = "";
    }

    function typeText(t: string): void {
        keyboard.type(t);
    }

    function run(r: var): void {
        if (!r)
            return;
        const was = root.confirm;
        root.confirm = "";
        if (r.kind === "text") {
            root.startEdit(r.id);
        } else if (r.kind === "image" && (root.mode === "media" || root.mode === "candidate")) {
            root.pickArt(r.id, root.shown, p => {
                if (p)
                    root.set({ [r.id]: p });
            });
        } else if (r.kind === "image") {
            root.browseImage(p => {
                if (p)
                    root.set({ [r.id]: p });
            });
        } else if (r.id === "match" && !root.rebuilding) {
            const m = root.media;
            root.changeMatch(m.kind, m.title, m.year ?? 0, m.tmdb ?? 0, pick => {
                root.rebuilding = true;
                Importer.rebuild(m, pick, () => root.rebuilding = false);
            });
        } else if (r.id === "info") {
            SourcePlugins.setInfo(root.itemId, root.media.info === "lookup" ? "source" : "lookup", false);
        } else if (r.id === "episodes") {
            root.openEpisodes(root.itemId);
        } else if (r.id === "reset") {
            Overrides.reset(root.itemId);
        } else if (r.id === "remove") {
            if (was === "remove") {
                Media.remove(root.itemId);
                root.removed();
            } else {
                root.confirm = "remove";
            }
        }
    }

    function nav(a: string): bool {
        if (root.editing) {
            if (a === "back") {
                root.finishEdit(false);
                return true;
            }
            if (a === "options") {
                root.finishEdit(true);
                return true;
            }
            keyboard.nav(a);
            return true;
        }
        switch (a) {
        case "up":
            root.index = Math.max(0, root.index - 1);
            root.confirm = "";
            return true;
        case "down":
            root.index = Math.min(root.rows.length - 1, root.index + 1);
            root.confirm = "";
            return true;
        case "accept":
            root.run(root.current);
            return true;
        case "x":
            if (root.current?.kind === "image")
                root.set({ [root.current.id]: "" });
            return true;
        case "left":
        case "right":
            return true;
        }
        return false;
    }

    // A find being checked before import: hand the edits back when leaving.
    Component.onDestruction: if (root.mode === "candidate" && root.done) root.done(root.cand?.edited ? root.cand : null)

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.6)
    }

    // Live preview
    Column {
        x: 96
        y: 150
        width: 560
        spacing: 22

        TText {
            width: parent.width
            text: qsTr("Edit")
            font.pixelSize: 56
            font.weight: 700
            font.letterSpacing: -1.2
        }

        Row {
            spacing: 18

            ClippingRectangle {
                width: 200
                height: 300
                radius: 20
                color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                Image {
                    anchors.fill: parent
                    source: root.img(root.shown.cover ?? "")
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.height: Math.ceil(300 * root.pixelScale)
                    asynchronous: true
                }

                Image {
                    anchors.centerIn: parent
                    width: 96
                    height: 96
                    visible: !root.shown.cover && root.mode === "app"
                    source: root.app?.icon ?? ""
                    sourceSize: Qt.size(192, 192)
                }

                TText {
                    anchors.centerIn: parent
                    visible: !root.shown.cover && root.mode !== "app"
                    text: qsTr("No cover")
                    font.pixelSize: 16
                    opacity: 0.6
                }
            }

            Column {
                width: 342
                spacing: 10

                ClippingRectangle {
                    width: 342
                    height: 192
                    radius: 16
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                    Image {
                        anchors.fill: parent
                        source: root.img(root.shown.backdrop ?? "")
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: Math.ceil(342 * root.pixelScale)
                        asynchronous: true
                    }

                    TText {
                        anchors.centerIn: parent
                        visible: !root.shown.backdrop
                        text: qsTr("No backdrop")
                        font.pixelSize: 16
                        opacity: 0.6
                    }
                }

                TText {
                    width: parent.width
                    text: root.shown.title ?? ""
                    font.pixelSize: 26
                    font.weight: 700
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }
        }

        // Only TV mode changes
        Rectangle {
            visible: root.external
            width: parent.width
            height: noteRow.implicitHeight + 32
            radius: 20
            color: Colours.palette.m3secondaryContainer

            Row {
                id: noteRow

                x: 18
                y: 16
                width: parent.width - 36
                spacing: 14

                Symbol {
                    text: "info"
                    fill: 1
                    size: 28
                    color: Colours.palette.m3onSecondaryContainer
                }

                TText {
                    width: parent.width - 42
                    wrapMode: Text.Wrap
                    text: qsTr("These edits only change how TV mode shows it. %1 isn't changed: its name and pictures there stay as they are.").arg(root.sourceName.charAt(0).toUpperCase() + root.sourceName.slice(1))
                    font.pixelSize: 18
                    lineHeight: 1.3
                    color: Colours.palette.m3onSecondaryContainer
                }
            }
        }
    }

    ListView {
        id: list

        x: 760 - 12
        y: 160
        width: 1064 + 24
        height: 1080 - y - 100
        clip: true
        interactive: false
        leftMargin: 12
        topMargin: 8
        bottomMargin: 8
        spacing: 8
        // A count, not the rows: a change updates them in place instead of rebuilding
        // the list, which jumped back to the top.
        model: root.rows.length

        // Rows added or gone: stay where you were.
        Connections {
            target: root

            function onRowsChanged(): void {
                const y = list.contentY;
                Qt.callLater(() => list.contentY = Math.max(list.originY, Math.min(y, list.originY + list.contentHeight - list.height)));
            }
        }
        currentIndex: root.index
        highlight: Item {}
        highlightFollowsCurrentItem: true
        highlightRangeMode: ListView.ApplyRange
        // While typing, the row being edited moves to the top, above the entry.
        preferredHighlightBegin: root.editing ? 0 : 100
        preferredHighlightEnd: root.editing ? 110 : height - 140
        highlightMoveDuration: 260

        delegate: Item {
            id: row

            readonly property var modelData: root.rows[index] ?? ({})
            required property int index
            readonly property bool on: root.index === index && !root.editing
            readonly property bool tall: modelData.id === "description" || modelData.kind === "image"

            width: 1064
            height: modelData.kind === "info" ? 58 + 27 * modelData.value.split("\n").length : tall ? 116 : 86

            Rectangle {
                anchors.fill: parent
                radius: 24
                color: row.on ? Colours.palette.m3surfaceContainerHigh : Qt.alpha(Colours.palette.m3surfaceContainer, 0.75)

                Behavior on color {
                    CAnim {}
                }
            }

            FocusRing {
                anchors.fill: parent
                radius: 28
                shown: row.on
            }

            Column {
                x: 26
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - (row.modelData.kind === "image" ? 200 : 80)
                spacing: 4

                TText {
                    text: row.modelData.label
                    font.pixelSize: 16
                    font.weight: 600
                    color: row.modelData.danger ? Colours.palette.m3error : Qt.alpha(Colours.palette.m3onSurface, row.modelData.kind === "action" ? 1 : 0.6)
                    font.letterSpacing: row.modelData.kind === "action" ? 0 : 0.6
                    font.capitalization: row.modelData.kind === "action" ? Font.MixedCase : Font.AllUppercase
                }

                TText {
                    width: parent.width
                    visible: row.modelData.kind !== "image" || !row.modelData.value
                    text: row.modelData.kind === "action" ? (row.modelData.sub ?? "") : row.modelData.kind === "image" ? qsTr("Not set: press %1 to choose").arg(Input.glyph("accept")) : (row.modelData.value || qsTr("Not set"))
                    font.pixelSize: row.modelData.kind === "action" ? 16 : row.modelData.kind === "info" ? 18 : 21
                    lineHeight: row.modelData.kind === "info" ? 1.15 : 1
                    wrapMode: row.modelData.id === "description" ? Text.Wrap : Text.NoWrap
                    maximumLineCount: row.modelData.kind === "info" ? 8 : 2
                    elide: Text.ElideRight
                    color: row.modelData.kind === "action" || !row.modelData.value ? Qt.alpha(Colours.palette.m3onSurface, 0.6) : Colours.palette.m3onSurface
                }

                TText {
                    width: parent.width
                    visible: row.modelData.kind === "image" && row.modelData.value !== ""
                    text: row.modelData.sub ?? ""
                    font.pixelSize: 16
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                }
            }

            ClippingRectangle {
                visible: row.modelData.kind === "image" && row.modelData.value !== ""
                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                width: row.modelData.id === "cover" ? 60 : 160
                height: 90
                radius: 10
                color: "transparent"

                Image {
                    anchors.fill: parent
                    source: row.modelData.kind === "image" ? root.img(row.modelData.value) : ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.height: Math.ceil(90 * root.pixelScale)
                    asynchronous: true
                }
            }

            Symbol {
                visible: row.modelData.kind !== "image" && row.modelData.kind !== "info"
                anchors.right: parent.right
                anchors.rightMargin: 26
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.kind === "text" ? "edit" : (row.modelData.icon ?? "chevron_right")
                size: 28
                color: row.modelData.danger ? Colours.palette.m3error : Colours.palette.m3onSurface
                opacity: row.on ? 1 : 0.5
            }

            MouseArea {
                anchors.fill: parent
                enabled: !root.editing
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: if (TvConfig.data.hoverFocus) root.index = row.index
                onClicked: root.run(row.modelData)
            }
        }
    }

    // While typing: the page dims a little, the entry sits bottom centre.
    Rectangle {
        anchors.fill: parent
        z: 9
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.55)
        opacity: root.editing ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }
    }

    // Typing a value: under the row being edited (the list scrolls it to the top).
    Rectangle {
        anchors.horizontalCenter: list.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 96
        z: 10
        width: 1064
        height: editCol.implicitHeight + 64
        radius: 32
        color: Colours.palette.m3surfaceContainerHigh
        opacity: root.editing ? 1 : 0
        visible: opacity > 0

        transform: Translate {
            y: root.editing ? 0 : 20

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

        Column {
            id: editCol

            x: 32
            y: 32
            width: parent.width - 64
            spacing: 22

            TText {
                text: root.rows.find(r => r.id === root.editing)?.label ?? ""
                font.pixelSize: 24
                font.weight: 600
            }

            Rectangle {
                width: parent.width
                height: root.editing === "description" ? 150 : 64
                radius: 24
                color: Colours.palette.m3surfaceContainer
                border.width: 3
                border.color: Colours.palette.m3primary

                TText {
                    x: 24
                    y: root.editing === "description" ? 16 : (parent.height - height) / 2
                    width: parent.width - 48
                    wrapMode: root.editing === "description" ? Text.Wrap : Text.NoWrap
                    maximumLineCount: 4
                    elide: root.editing === "description" ? Text.ElideLeft : Text.ElideLeft
                    text: root.draft || qsTr("Type, or paste with Ctrl+V")
                    font.pixelSize: 21
                    color: root.draft ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.5)
                }
            }

            Keyboard {
                id: keyboard

                anchors.horizontalCenter: parent.horizontalCenter
                onEdited: t => root.draft = t
                onDone: root.finishEdit(true)
            }
        }
    }
}
