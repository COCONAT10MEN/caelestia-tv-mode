import QtQuick
import qs.services
import qs.components

// Leaving TV mode while something of its own is downloading (Steam's games carry on by
// themselves): keep downloading in the background (TV mode hides, the desktop works as
// usual, and it closes itself when they're done), stay, or stop them and leave.
// On Caelestia TV OS (nothing to leave to) it's the Power menu: sleep, restart or power
// off, asking again when that would stop a download.
TvPage {
    id: root

    readonly property bool overlay: true
    readonly property bool isLeave: true
    property int index: 0
    property real shown: 0
    readonly property int count: Downloads.own.filter(o => o.state !== "failed").length

    readonly property bool power: Os.enabled
    // Restart or power off, waiting for a second press.
    property string armed: ""
    readonly property string countText: root.count === 1 ? qsTr("1 download") : qsTr("%1 downloads").arg(root.count)
    onIndexChanged: root.armed = ""
    onArmedChanged: if (root.armed !== "") Sounds.play("warn")

    readonly property var rows: root.power ? [
        { id: "sleep", icon: "bedtime", label: qsTr("Sleep"), sub: root.count ? qsTr("Downloads wait until it wakes up") : "" },
        { id: "restart", icon: "restart_alt", label: root.armed === "restart" ? qsTr("Press again to restart") : qsTr("Restart"), sub: root.count ? qsTr("Stops %1").arg(root.countText) : "" },
        { id: "shutdown", icon: "power_settings_new", label: root.armed === "shutdown" ? qsTr("Press again to power off") : qsTr("Power off"), sub: root.count ? qsTr("Stops %1").arg(root.countText) : "" }
    ] : [
        { id: "background", icon: "download", label: qsTr("Keep downloading in the background"), sub: "" },
        { id: "stay", icon: "tv", label: qsTr("Stay in TV mode"), sub: "" },
        { id: "stop", icon: "stop_circle", label: qsTr("Stop downloads and leave"), sub: root.countText }
    ]

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 240
    hints: []

    Component.onCompleted: root.shown = 1
    onLeave: shown = 0
    // They finished while it asked: nothing left to ask about.
    onCountChanged: if (root.count === 0 && !root.power) root.pick("stop")

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 240 : 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    function pick(id: string): void {
        if ((id === "restart" || id === "shutdown") && root.count > 0 && root.armed !== id) {
            root.armed = id;
            return;
        }
        root.closed();
        if (id === "background")
            TvState.toBackground();
        else if (id === "stop")
            TvState.exit(true);
        else if (id === "sleep")
            Power.sleep();
        else if (id === "restart")
            Power.restart();
        else if (id === "shutdown")
            Power.shutdown();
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
        case "back":
            root.closed();
            return true;
        case "left":
        case "right":
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 0.55 * root.shown

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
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
                text: root.power ? qsTr("Power") : qsTr("Downloads are still going")
                font.pixelSize: 30
                font.weight: 700
            }

            TText {
                width: parent.width
                visible: !root.power || root.count > 0
                wrapMode: Text.WordWrap
                text: root.power ? qsTr("Downloads are still going. Restarting or powering off stops them.") : qsTr("Leaving stops them. Or keep them going: TV mode hides, the desktop works as usual, and it closes by itself when they're done. Steam's downloads carry on either way.")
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
                            width: parent.width - x - sub.implicitWidth - 48
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: row.modelData.label
                            font.pixelSize: 23
                            font.weight: row.on ? 700 : 500
                        }

                        TText {
                            id: sub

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
                            onClicked: {
                                root.index = row.index;
                                root.pick(row.modelData.id);
                            }
                        }
                    }
                }
            }

            Hints {
                anchors.right: parent.right
                showHome: false
                hints: [{ button: "accept", label: qsTr("Choose") }, { button: "back", label: root.power ? qsTr("Close") : qsTr("Stay") }]
            }
        }
    }
}
