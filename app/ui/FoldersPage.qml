import QtQuick
import Quickshell
import qs.services
import qs.components

// Required once: the TV shows and Movies folders (Watch fills from them, downloads go
// there). Asked until both are set; there's no skipping it.
TvPage {
    id: root

    readonly property bool overlay: true
    readonly property bool isFolders: true
    property int index: 0
    property real shown: 0
    readonly property string shows: TvConfig.data.showsFolder ?? ""
    readonly property string movies: TvConfig.data.moviesFolder ?? ""
    readonly property bool ready: root.shows !== "" && root.movies !== ""

    readonly property var rows: [
        { id: "showsFolder", icon: "tv", label: qsTr("TV shows folder"), sub: root.shows ? root.shows.replace(Quickshell.env("HOME"), "~") : qsTr("Choose…") },
        { id: "moviesFolder", icon: "movie", label: qsTr("Movies folder"), sub: root.movies ? root.movies.replace(Quickshell.env("HOME"), "~") : qsTr("Choose…") },
        { id: "done", icon: "check", label: qsTr("Continue"), sub: root.ready ? "" : qsTr("Pick both first"), off: !root.ready }
    ]

    signal browseFolder(var done, string start)

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 240
    hints: []

    Component.onCompleted: root.shown = 1
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 240 : 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    function pick(id: string): void {
        if (id === "done") {
            if (!root.ready)
                return;
            root.closed();
            Importer.autoScan();
            return;
        }
        root.browseFolder(path => {
            if (!path)
                return;
            const dir = path.replace(/\/$/, "");
            TvConfig.data[id] = dir;
            TvConfig.save();
            // On to the next one still missing (the setting reads back a moment later).
            const shows = id === "showsFolder" ? dir : root.shows;
            const movies = id === "moviesFolder" ? dir : root.movies;
            root.index = !shows ? 0 : !movies ? 1 : 2;
        }, (TvConfig.data[id] ?? "") || Quickshell.env("HOME"));
    }

    function nav(a: string): bool {
        switch (a) {
        case "up":
            root.index = Math.max(0, root.index - 1);
            return true;
        case "down":
            root.index = Math.min(root.rows.length - 1, root.index + 1);
            return true;
        case "accept":
            root.pick(root.rows[root.index].id);
            return true;
        }
        // Nothing else (Back included) gets past it.
        return true;
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 0.55 * root.shown

        MouseArea {
            anchors.fill: parent
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: 900
        height: body.implicitHeight + 80
        radius: 36
        scale: 0.92 + 0.08 * root.shown
        opacity: root.shown
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1))

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: body

            x: 40
            y: 40
            width: parent.width - 80
            spacing: 18

            TText {
                text: qsTr("Where are your shows and movies?")
                font.pixelSize: 30
                font.weight: 700
            }

            TText {
                width: parent.width
                wrapMode: Text.WordWrap
                text: qsTr("Pick a folder for each (an empty one is fine). Anything in them shows up in Watch by itself, and downloads are saved there too. You can change them later in Settings → Watch.")
                font.pixelSize: 20
                color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
            }

            Column {
                width: parent.width
                spacing: 8

                Repeater {
                    model: root.rows

                    Rectangle {
                        id: row

                        required property var modelData
                        required property int index
                        readonly property bool on: root.index === index

                        width: parent.width
                        height: 76
                        radius: 22
                        color: on ? Qt.alpha(Colours.palette.m3primary, 0.16) : "transparent"
                        opacity: row.modelData.off ? 0.45 : 1

                        FocusRing {
                            anchors.fill: parent
                            anchors.margins: 3
                            radius: parent.radius - 3
                            shown: row.on
                        }

                        Symbol {
                            x: 24
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.icon
                            size: 30
                            color: Colours.palette.m3primary
                        }

                        TText {
                            x: 76
                            width: parent.width - x - Math.min(sub.implicitWidth, 420) - 48
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: row.modelData.label
                            font.pixelSize: 23
                            font.weight: row.on ? 700 : 500
                        }

                        TText {
                            id: sub

                            width: Math.min(implicitWidth, 420)
                            elide: Text.ElideMiddle
                            anchors.right: parent.right
                            anchors.rightMargin: 24
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.sub
                            font.pixelSize: 18
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: if (TvConfig.data.hoverFocus) root.index = row.index
                            onClicked: root.pick(row.modelData.id)
                        }
                    }
                }
            }

            Hints {
                anchors.right: parent.right
                showHome: false
                hints: [{ button: "accept", label: qsTr("Choose") }]
            }
        }
    }
}
