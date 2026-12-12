import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.components

// Everything downloading, in a panel from the right (like Notifications): TV mode's own
// downloads from source plugins, and Steam installing or updating games. A on a plugin's
// download stops it (press twice); A on a Steam one opens Steam's Downloads. Under them,
// what finished before ("Done"): A removes one, X clears them.
TvPage {
    id: root

    readonly property bool overlay: true
    readonly property bool isDownloads: true
    property int index: 0
    // The show whose downloads A stops on the next press.
    property string confirm: ""
    readonly property var items: Downloads.own.map(o => Object.assign({ type: "own", key: "own:" + o.show }, o)).concat(Downloads.steam.map(s => Object.assign({ type: "steam", key: "steam:" + s.appid }, s))).concat(Downloads.history.map((h, i) => Object.assign({}, h, { type: "done", from: h.type, at: i })))
    readonly property int activeCount: root.items.filter(i => i.type !== "done").length
    readonly property var current: root.items[root.index] ?? null

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 260
    hints: (!root.current ? [] : [{ button: "accept", label: root.current.type === "done" ? qsTr("Remove") : root.current.type === "steam" ? qsTr("Open in Steam") : root.confirm === root.current.show ? qsTr("Press again to stop") : qsTr("Stop") }]).concat(Downloads.history.length > 0 ? [{ button: "x", label: qsTr("Clear done") }] : []).concat([{ button: "back", label: qsTr("Close") }])

    property real shown: 0

    Component.onCompleted: {
        shown = 1;
        Downloads.watching = true;
        Downloads.refresh();
    }
    Component.onDestruction: Downloads.watching = false
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 260 : 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    onItemsChanged: root.index = Math.max(0, Math.min(root.index, root.items.length - 1))
    onIndexChanged: root.confirm = ""
    onConfirmChanged: if (root.confirm !== "") Sounds.play("warn")

    function activate(it: var): void {
        if (!it)
            return;
        if (it.type === "done") {
            Downloads.forget(it.at);
            return;
        }
        if (it.type === "steam") {
            Launcher.openSteam({ id: "steam:" + it.appid, appid: it.appid }, "downloads");
            return;
        }
        if (root.confirm === it.show) {
            root.confirm = "";
            SourcePlugins.cancel(it.show);
        } else {
            root.confirm = it.show;
        }
    }

    // The line under a download's name.
    function ago(t: real): string {
        const s = Math.max(0, (Date.now() - t) / 1000);
        if (s < 3600)
            return qsTr("%1 min ago").arg(Math.max(1, Math.floor(s / 60)));
        if (s < 86400)
            return qsTr("%1 h ago").arg(Math.floor(s / 3600));
        if (s < 86400 * 7)
            return qsTr("%1 d ago").arg(Math.floor(s / 86400));
        return Qt.formatDate(new Date(t), "d MMM yyyy");
    }

    function detail(it: var): string {
        if (it.type === "done") {
            const what = it.from === "steam" ? (it.kind === "install" ? qsTr("Steam · Installed") : qsTr("Steam · Updated")) : (it.source || qsTr("TV mode")) + " · " + qsTr("Downloaded");
            return what + " · " + root.ago(it.time);
        }
        if (it.type === "steam") {
            const what = it.kind === "install" ? qsTr("Installing") : qsTr("Updating");
            if (it.state === "paused")
                return qsTr("Steam · %1 · paused at %2 of %3").arg(what).arg(Downloads.size(it.done)).arg(Downloads.size(it.total));
            if (it.state === "queued" || it.total <= 0)
                return qsTr("Steam · %1 · waiting").arg(what);
            return qsTr("Steam · %1 · %2 of %3").arg(what).arg(Downloads.size(it.done)).arg(Downloads.size(it.total)) + (it.speed > 0 ? " · " + qsTr("%1/s").arg(Downloads.size(it.speed)) : "");
        }
        const from = it.source || qsTr("TV mode");
        if (it.error)
            return from + " · " + (it.error.title ?? qsTr("Couldn't download"));
        if (!it.current)
            return from + " · " + (it.count === 1 ? qsTr("waiting") : qsTr("%1 waiting").arg(it.count));
        const pct = it.current.progress >= 0 ? Math.round(it.current.progress * 100) + "%" : qsTr("starting");
        return [from, it.current.label, pct, it.count > 1 ? qsTr("%1 left").arg(it.count) : ""].filter(x => x).join(" · ");
    }

    function progress(it: var): real {
        if (it.type === "steam")
            return it.total > 0 ? it.done / it.total : 0;
        return Math.max(0, it.current?.progress ?? 0);
    }

    function nav(a: string): bool {
        switch (a) {
        case "up":
            root.index = Math.max(0, root.index - 1);
            return true;
        case "down":
            root.index = Math.min(root.items.length - 1, root.index + 1);
            return true;
        case "accept":
            root.activate(root.current);
            return true;
        case "x":
            Downloads.clearHistory();
            return true;
        case "left":
        case "right":
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.4 * root.shown)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    Rectangle {
        id: panel

        width: 640
        height: parent.height - 48
        y: 24
        x: parent.width - (width + 24) * root.shown
        radius: 32
        color: Colours.palette.m3surfaceContainer

        MouseArea {
            anchors.fill: parent
        }

        Row {
            x: 32
            y: 30
            spacing: 14

            TText {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Downloads")
                font.pixelSize: 30
                font.weight: 600
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.activeCount > 0
                width: Math.max(34, countText.implicitWidth + 18)
                height: 34
                radius: 17
                color: Colours.palette.m3primaryContainer

                TText {
                    id: countText

                    anchors.centerIn: parent
                    text: root.activeCount
                    font.pixelSize: 17
                    font.weight: 600
                    color: Colours.palette.m3onPrimaryContainer
                }
            }
        }

        Column {
            anchors.centerIn: parent
            visible: root.items.length === 0
            spacing: 14

            Symbol {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "download_done"
                size: 56
                color: Qt.alpha(Colours.palette.m3onSurface, 0.4)
            }

            TText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Nothing downloading")
                font.pixelSize: 22
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }

            TText {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 460
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("Episodes and movies you download, and games Steam installs or updates, show up here.")
                font.pixelSize: 17
                color: Qt.alpha(Colours.palette.m3onSurface, 0.45)
            }
        }

        ListView {
            id: list

            // 6 px around the cards inside the clip, for the focus ring.
            x: 10
            y: 94
            width: parent.width - 20
            height: parent.height - y - 10
            leftMargin: 6
            rightMargin: 6
            topMargin: 6
            bottomMargin: 6
            clip: true
            spacing: 10
            model: root.items
            currentIndex: root.index
            highlightFollowsCurrentItem: false
            boundsBehavior: Flickable.StopAtBounds
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

            delegate: Rectangle {
                id: card

                required property var modelData
                required property int index
                readonly property bool on: root.index === index

                // The first finished one has "Done" above it.
                readonly property bool firstDone: modelData.type === "done" && (index === 0 || root.items[index - 1].type !== "done")
                readonly property real headroom: firstDone ? 46 : 0

                width: list.width - 12
                height: 116 + headroom
                radius: 22
                color: "transparent"

                TText {
                    visible: card.firstDone
                    x: 10
                    y: 8
                    text: qsTr("Done")
                    font.pixelSize: 20
                    font.weight: 600
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
                }

                Rectangle {
                    id: face

                    y: card.headroom
                    width: parent.width
                    height: 116
                    radius: 22
                    color: card.on ? Qt.alpha(Colours.palette.m3onSurface, 0.1) : Qt.alpha(Colours.palette.m3onSurface, 0.04)
                }

                Item {
                    y: card.headroom
                    width: parent.width
                    height: 116

                    FocusRing {
                        anchors.fill: parent
                        radius: 22
                        shown: card.on && Input.mode !== "mouse"
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: if (TvConfig.data.hoverFocus) root.index = card.index
                        onClicked: {
                            root.index = card.index;
                            root.activate(card.modelData);
                        }
                    }

                    // The cover (a poster), or what it is.
                    ClippingRectangle {
                        id: art

                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: 62
                        height: 86
                        radius: 10
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.08)

                        Image {
                            id: cover

                            anchors.fill: parent
                            source: card.modelData.cover ?? ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 124
                        }

                        Symbol {
                            anchors.centerIn: parent
                            visible: cover.status !== Image.Ready
                            text: (card.modelData.from ?? card.modelData.type) === "steam" ? "sports_esports" : "movie"
                            size: 30
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                        }
                    }

                    TText {
                        id: name

                        x: art.x + art.width + 18
                        // (Finished ones have no bar: their two lines sit in the middle.)
                        y: card.modelData.type === "done" ? 32 : 20
                        width: parent.width - x - 24
                        elide: Text.ElideRight
                        text: card.modelData.title
                        font.pixelSize: 21
                        font.weight: 600
                    }

                    TText {
                        id: sub

                        x: name.x
                        y: name.y + name.height + 4
                        width: name.width
                        elide: Text.ElideRight
                        text: card.on && card.modelData.type === "own" && root.confirm === card.modelData.show ? qsTr("Press A again to stop these downloads") : root.detail(card.modelData)
                        font.pixelSize: 16
                        color: card.modelData.error || (card.on && root.confirm === card.modelData.show) ? Colours.palette.m3error : Qt.alpha(Colours.palette.m3onSurface, 0.65)
                    }

                    // Progress (dimmed while paused or waiting).
                    Rectangle {
                        visible: card.modelData.type !== "done"
                        x: name.x
                        y: sub.y + sub.height + 14
                        width: name.width
                        height: 6
                        radius: 3
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.12)

                        Rectangle {
                            width: parent.width * Math.min(1, root.progress(card.modelData))
                            height: parent.height
                            radius: 3
                            color: card.modelData.state === "paused" || card.modelData.state === "queued" || (card.modelData.type === "own" && !card.modelData.current) ? Qt.alpha(Colours.palette.m3onSurface, 0.35) : Colours.palette.m3primary

                            Behavior on width {
                                Anim {}
                            }
                        }
                    }
                }
            }
        }
    }
}
