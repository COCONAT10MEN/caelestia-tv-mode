import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components

// "Add to Watch" (Movies.dc.html): a sheet over the Watch grid. Movie or show, a title,
// a local file/folder or a stream link, optional cover and backdrop, and whether to
// fetch artwork and details. Text fields open the on-screen keyboard.
TvPage {
    id: root

    // Set to a show's id: adds episodes to it instead of a new entry.
    property string mergeInto: ""
    property string kind: mergeInto ? "show" : "movie"
    property string title
    property string source: "file"
    property string path
    property string link
    property string cover
    property string backdropImage
    property bool fetch: hasKey
    readonly property bool hasKey: (TvConfig.data.metadataKey ?? "") !== ""

    // 0 type, 1 title, 2 source, 3 path/link, 4 artwork, 5 fetch, 6 add
    property int row: mergeInto ? 3 : 1
    property int sub: 0
    // "" | "title" | "path" | "link"
    property string editing: ""
    property string error: ""

    signal browse(string mode, var done)

    readonly property bool typing: editing !== ""
    readonly property bool overlay: true
    readonly property bool canAdd: (source === "file" ? path : link).trim() !== ""

    scrim: "none"
    backLabel: ""
    hints: editing ? [
        { button: "accept", label: qsTr("Type") },
        { button: "x", label: qsTr("Delete") },
        { button: "details", label: qsTr("Space") },
        { button: "options", label: qsTr("Done") }
    ] : [
        { button: "accept", label: qsTr("Select") },
        { button: "back", label: qsTr("Close") }
    ]

    function fieldText(f: string): string {
        return f === "title" ? root.title : f === "path" ? root.path : root.link;
    }

    function setField(f: string, v: string): void {
        if (f === "title")
            root.title = v;
        else if (f === "path")
            root.path = v;
        else
            root.link = v;
    }

    function edit(f: string): void {
        keyboard.text = root.fieldText(f);
        keyboard.row = 1;
        keyboard.col = 0;
        root.editing = f;
    }

    // Physical keyboard while a field is open.
    function typeText(t: string): void {
        if (root.editing)
            keyboard.type(t);
    }

    function submit(): void {
        if (!root.canAdd) {
            root.error = root.source === "file" ? qsTr("Choose a file or folder first.") : qsTr("Paste a link first.");
            root.row = 3;
            return;
        }
        Media.add({
            kind: root.kind,
            title: root.title.trim(),
            source: root.source,
            value: root.source === "file" ? root.path.trim() : root.link.trim(),
            fetch: root.fetch && root.hasKey,
            key: TvConfig.data.metadataKey ?? "",
            cover: root.cover,
            backdrop: root.backdropImage,
            mergeInto: root.mergeInto
        });
        root.dismiss();
    }

    function activate(): void {
        root.error = "";
        switch (root.row) {
        case 0:
            root.kind = root.sub === 0 ? "movie" : "show";
            break;
        case 1:
            root.edit("title");
            break;
        case 2:
            root.source = root.sub === 0 ? "file" : "link";
            break;
        case 3:
            if (root.source === "link")
                root.edit("link");
            else if (root.sub === 1)
                root.browse("video", p => root.path = p);
            else
                root.edit("path");
            break;
        case 4:
            if (root.sub === 0)
                root.browse("image", p => root.cover = p);
            else
                root.browse("image", p => root.backdropImage = p);
            break;
        case 5:
            if (root.hasKey)
                root.fetch = !root.fetch;
            break;
        case 6:
            root.submit();
            break;
        }
    }

    function subCount(r: int): int {
        return r === 0 || r === 2 || r === 4 || (r === 3 && root.source === "file") ? 2 : 1;
    }

    function nav(a: string): bool {
        if (root.editing) {
            if (a === "back") {
                root.editing = "";
                return true;
            }
            keyboard.nav(a);
            return true;
        }
        switch (a) {
        case "up":
            if (root.row > 0)
                root.row--;
            root.sub = root.row === 0 ? (root.kind === "show" ? 1 : 0) : root.row === 2 ? (root.source === "link" ? 1 : 0) : 0;
            return true;
        case "down":
            if (root.row < 6)
                root.row++;
            root.sub = root.row === 2 ? (root.source === "link" ? 1 : 0) : 0;
            return true;
        case "left":
            root.sub = Math.max(0, root.sub - 1);
            if (root.row === 0 || root.row === 2)
                root.activate();
            return true;
        case "right":
            root.sub = Math.min(root.subCount(root.row) - 1, root.sub + 1);
            if (root.row === 0 || root.row === 2)
                root.activate();
            return true;
        case "accept":
            root.activate();
            return true;
        case "options":
            root.submit();
            return true;
        }
        return false;
    }

    Component.onCompleted: root.sub = 0

    // Dim the grid behind.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    component Seg: Rectangle {
        id: seg

        property string label
        property bool chosen
        property bool on

        signal hit

        height: 52
        radius: 26
        color: chosen ? Colours.palette.m3secondaryContainer : "transparent"

        Behavior on color {
            CAnim {}
        }

        FocusRing {
            anchors.fill: parent
            radius: height / 2
            shown: seg.on
        }

        TText {
            anchors.centerIn: parent
            text: seg.label
            font.pixelSize: 18
            font.weight: seg.chosen ? 600 : 400
            color: seg.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: seg.hit()
        }
    }

    component Field: Rectangle {
        id: field

        property string value
        property string placeholder
        property bool on
        property bool active

        signal hit

        height: 60
        radius: 16
        color: Qt.rgba(0, 0, 0, 0.3)
        border.width: active ? 2 : 1
        border.color: active ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.25)

        FocusRing {
            anchors.fill: parent
            radius: 16
            shown: field.on && !field.active
        }

        TText {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 36
            elide: Text.ElideLeft
            text: field.value || field.placeholder
            font.pixelSize: 19
            color: field.value ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.45)
        }

        Rectangle {
            visible: field.active
            x: Math.min(field.width - 20, 18 + caretMetrics.advanceWidth + 2)
            anchors.verticalCenter: parent.verticalCenter
            width: 2
            height: 28
            color: Colours.palette.m3primary

            SequentialAnimation on opacity {
                running: field.active && field.visible && TvState.onScreen
                loops: Animation.Infinite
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

        TextMetrics {
            id: caretMetrics

            font.family: "Rubik"
            font.pixelSize: 19
            text: field.value
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.IBeamCursor
            onClicked: field.hit()
        }
    }

    component ArtPick: Item {
        id: art

        property string label
        property string image
        property bool on

        signal hit

        Column {
            anchors.fill: parent
            spacing: 8

            TText {
                width: parent.width
                elide: Text.ElideRight
                text: art.label
                font.pixelSize: 16
                color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
            }

            ClippingRectangle {
                width: parent.width
                height: 225
                radius: 16
                color: Qt.alpha(Colours.palette.m3onSurface, 0.08)

                Image {
                    anchors.fill: parent
                    visible: art.image !== ""
                    source: art.image ? "file://" + art.image : ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 600
                    asynchronous: true
                }

                Column {
                    anchors.centerIn: parent
                    visible: art.image === ""
                    spacing: 6

                    Symbol {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "add_photo_alternate"
                        size: 34
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                    }

                    TText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.fetch && root.hasKey ? qsTr("Automatic") : qsTr("From the video")
                        font.pixelSize: 15
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.55)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: art.hit()
                }
            }
        }

        FocusRing {
            y: 30
            width: parent.width
            height: 225
            radius: 16
            shown: art.on
        }
    }

    Rectangle {
        id: panel

        x: 1920 - 32 - width
        y: 32
        width: 640
        // Leaves room for the button hints underneath.
        height: 1080 - 32 - 92
        radius: 36
        color: Colours.palette.m3surfaceContainer

        // Swallow clicks so they do not close the sheet.
        MouseArea {
            anchors.fill: parent
        }

        Column {
            x: 44
            y: 40
            width: parent.width - 88
            spacing: 22

            Item {
                width: parent.width
                height: 48

                TText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.mergeInto ? qsTr("Add episodes") : qsTr("Add to Watch")
                    font.pixelSize: 34
                    font.weight: 700
                }

                Rectangle {
                    anchors.right: parent.right
                    width: 48
                    height: 48
                    radius: 24
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                    Symbol {
                        anchors.centerIn: parent
                        text: "close"
                        size: 26
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closed()
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 64
                radius: 32
                color: Qt.rgba(0, 0, 0, 0.3)

                Row {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 8

                    Seg {
                        width: (parent.width - 8) / 2
                        label: qsTr("Movie")
                        chosen: root.kind === "movie"
                        on: root.row === 0 && root.sub === 0 && !root.editing
                        onHit: root.kind = "movie"
                    }

                    Seg {
                        width: (parent.width - 8) / 2
                        label: qsTr("Show")
                        chosen: root.kind === "show"
                        on: root.row === 0 && root.sub === 1 && !root.editing
                        onHit: root.kind = "show"
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 8

                TText {
                    text: qsTr("Title")
                    font.pixelSize: 16
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
                }

                Field {
                    width: parent.width
                    value: root.editing === "title" ? keyboard.text : root.title
                    placeholder: root.kind === "movie" ? qsTr("From the file name") : qsTr("From the folder name")
                    on: root.row === 1
                    active: root.editing === "title"
                    onHit: {
                        root.row = 1;
                        root.edit("title");
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 8

                TText {
                    text: qsTr("Source")
                    font.pixelSize: 16
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
                }

                Row {
                    width: parent.width
                    spacing: 8

                    Repeater {
                        model: [["file", qsTr("Local file or folder")], ["link", qsTr("Stream link")]]

                        Rectangle {
                            id: srcBtn

                            required property var modelData
                            required property int index
                            readonly property bool chosen: root.source === modelData[0]

                            width: (parent.width - 8) / 2
                            height: 54
                            radius: 16
                            color: chosen ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, 0.08)

                            FocusRing {
                                anchors.fill: parent
                                radius: 16
                                shown: root.row === 2 && root.sub === srcBtn.index && !root.editing
                            }

                            TText {
                                anchors.centerIn: parent
                                text: srcBtn.modelData[1]
                                font.pixelSize: 18
                                font.weight: 500
                                color: srcBtn.chosen ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.source = srcBtn.modelData[0]
                            }
                        }
                    }
                }

                Row {
                    width: parent.width
                    spacing: 8

                    Field {
                        width: parent.width - (root.source === "file" ? browseBtn.width + 8 : 0)
                        value: root.editing === "path" || root.editing === "link" ? keyboard.text : (root.source === "file" ? root.path : root.link)
                        placeholder: root.source === "file" ? qsTr("~/Videos/Movies/The Movie (2024).mkv") : qsTr("Paste a video link (https://…)")
                        on: root.row === 3 && root.sub === 0
                        active: root.editing === "path" || root.editing === "link"
                        onHit: {
                            root.row = 3;
                            root.sub = 0;
                            root.edit(root.source === "file" ? "path" : "link");
                        }
                    }

                    Rectangle {
                        id: browseBtn

                        visible: root.source === "file"
                        width: browseText.implicitWidth + 40
                        height: 60
                        radius: 16
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.12)

                        FocusRing {
                            anchors.fill: parent
                            radius: 16
                            shown: root.row === 3 && root.sub === 1 && !root.editing
                        }

                        TText {
                            id: browseText

                            anchors.centerIn: parent
                            text: qsTr("Browse")
                            font.pixelSize: 17
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.browse("video", p => root.path = p)
                        }
                    }
                }

                TText {
                    visible: root.error !== ""
                    text: root.error
                    font.pixelSize: 16
                    color: Colours.palette.m3error
                }
            }

            Row {
                width: parent.width
                spacing: 16

                ArtPick {
                    width: 150
                    height: 255
                    label: qsTr("Cover (2:3)")
                    image: root.cover
                    on: root.row === 4 && root.sub === 0
                    onHit: root.browse("image", p => root.cover = p)
                }

                ArtPick {
                    width: parent.width - 166
                    height: 255
                    label: qsTr("Backdrop (16:9), also sets the accent colour")
                    image: root.backdropImage
                    on: root.row === 4 && root.sub === 1
                    onHit: root.browse("image", p => root.backdropImage = p)
                }
            }

            Item {
                width: parent.width
                height: 44

                FocusRing {
                    x: -10
                    y: -4
                    width: parent.width + 20
                    height: parent.height + 8
                    radius: 16
                    shown: root.row === 5
                }

                Rectangle {
                    id: box

                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    height: 28
                    radius: 8
                    color: root.fetch && root.hasKey ? Colours.palette.m3primary : "transparent"
                    border.width: root.fetch && root.hasKey ? 0 : 2
                    border.color: Qt.alpha(Colours.palette.m3onSurface, 0.5)

                    Symbol {
                        anchors.centerIn: parent
                        visible: root.fetch && root.hasKey
                        text: "check"
                        size: 22
                        color: Colours.palette.m3onPrimary
                    }
                }

                TText {
                    x: 44
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 44
                    wrapMode: Text.Wrap
                    text: root.hasKey ? qsTr("Fetch cover, backdrop and details automatically") : qsTr("To fetch covers and details, add a TMDB key in Settings → TV Mode")
                    font.pixelSize: root.hasKey ? 18 : 16
                    color: root.hasKey ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.6)
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.hasKey) root.fetch = !root.fetch
                }
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 44
            anchors.bottomMargin: 40
            height: 68
            radius: 34
            color: root.canAdd ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.12)

            Behavior on color {
                CAnim {}
            }

            FocusRing {
                anchors.fill: parent
                radius: height / 2
                shown: root.row === 6 && !root.editing
            }

            TText {
                anchors.centerIn: parent
                text: root.kind === "movie" ? qsTr("Add movie") : qsTr("Add show")
                font.pixelSize: 21
                font.weight: 600
                color: root.canAdd ? Colours.palette.m3onPrimary : Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.submit()
            }
        }

        // The keyboard slides up over the lower half while a field is open.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: keyboard.implicitHeight + 80
            radius: 36
            color: Colours.palette.m3surfaceContainerHigh
            // Controller only: a real keyboard types straight into the field.
            opacity: root.editing && Input.usingPad ? 1 : 0
            visible: opacity > 0

            transform: Translate {
                y: root.editing ? 0 : 60

                Behavior on y {
                    Anim {
                        type: Anim.DefaultSpatial
                    }
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: 200
                }
            }

            MouseArea {
                anchors.fill: parent
            }

            Keyboard {
                id: keyboard

                anchors.centerIn: parent
                onEdited: t => root.setField(root.editing, t)
                onDone: root.editing = ""
            }
        }
    }
}
