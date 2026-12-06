import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.components

// Home / Guide: a panel from the right over whatever is on screen (a video keeps
// playing behind it). Home, the volume of where TV mode's sound goes, that output,
// the desktop's notifications, and closing TV mode. Home again closes it.
TvPage {
    id: root

    readonly property bool overlay: true
    readonly property bool isQuickMenu: true
    property int index: 0
    property real shown: 0

    // Where TV mode's sound plays and how loud ({name, label, volume, muted}).
    property var vol: ({})
    property var sinks: []
    readonly property string audioMode: TvConfig.data.audioOutput ?? "display"
    readonly property var outputs: [
        { name: "display", label: qsTr("TV") },
        { name: "default", label: qsTr("System default") }
    ].concat(root.sinks)
    readonly property int outputIndex: Math.max(0, root.outputs.findIndex(o => o.name === root.audioMode))

    signal openNotifications
    signal goHome

    readonly property var rows: [
        { id: "home", icon: "home", label: qsTr("Home") },
        { id: "volume", icon: root.vol.muted || root.vol.volume === 0 ? "volume_off" : "volume_up", label: qsTr("Volume") },
        { id: "output", icon: "speaker", label: qsTr("Sound") },
        { id: "notifs", icon: "notifications", label: qsTr("Notifications") },
        { id: "exit", icon: "power_settings_new", label: qsTr("Close TV mode") }
    ]
    readonly property string current: root.rows[root.index]?.id ?? ""

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 260
    hints: root.current === "volume" ? [
        { button: "left", label: "−" },
        { button: "right", label: "+" },
        { button: "accept", label: root.vol.muted ? qsTr("Unmute") : qsTr("Mute") }
    ] : root.current === "output" ? [
        { button: "left", label: qsTr("Change") },
        { button: "back", label: qsTr("Close") }
    ] : [
        { button: "accept", label: qsTr("Select") },
        { button: "back", label: qsTr("Close") }
    ]

    readonly property string helper: (Quickshell.env("TV_PLUGIN_DIR") || "") + "/helpers/audio.py"

    // Presses that come in while the last one is still being applied add up.
    property int pendingDelta: 0
    property string pendingOther: ""

    function volume(arg: string): void {
        if (volProc.running) {
            if (arg === "+5" || arg === "-5")
                root.pendingDelta += arg === "+5" ? 5 : -5;
            else if (arg)
                root.pendingOther = arg;
            return;
        }
        volProc.command = ["python3", "-I", root.helper, "vol", root.audioMode, TvState.screenModel].concat(arg ? [arg] : []);
        volProc.running = true;
    }

    function cycleOutput(step: int): void {
        const n = root.outputs.length;
        TvConfig.data.audioOutput = root.outputs[(root.outputIndex + step + n) % n].name;
        TvConfig.save();
    }

    onAudioModeChanged: root.volume("")

    function activate(id: string): void {
        switch (id) {
        case "home":
            root.goHome();
            break;
        case "volume":
            root.volume("mute");
            break;
        case "output":
            root.cycleOutput(1);
            break;
        case "notifs":
            root.openNotifications();
            break;
        case "exit":
            TvState.exit();
            break;
        }
    }

    function nav(a: string): bool {
        switch (a) {
        case "up":
            root.index = Math.max(0, root.index - 1);
            return true;
        case "down":
            root.index = Math.min(root.rows.length - 1, root.index + 1);
            return true;
        case "left":
        case "right":
            if (root.current === "volume")
                root.volume(a === "right" ? "+5" : "-5");
            else if (root.current === "output")
                root.cycleOutput(a === "right" ? 1 : -1);
            return true;
        case "accept":
            root.activate(root.current);
            return true;
        }
        return false;
    }

    Component.onCompleted: {
        shown = 1;
        root.volume("");
        listProc.running = true;
    }
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 260 : 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    Process {
        id: volProc

        onExited: {
            if (root.pendingOther) {
                const a = root.pendingOther;
                root.pendingOther = "";
                Qt.callLater(() => root.volume(a));
            } else if (root.pendingDelta !== 0) {
                const d = root.pendingDelta;
                root.pendingDelta = 0;
                Qt.callLater(() => root.volume((d > 0 ? "+" : "") + d));
            }
        }

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.vol = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    Process {
        id: listProc

        command: ["python3", "-I", root.helper, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.sinks = JSON.parse(text);
                } catch (e) {}
            }
        }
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

        width: 520
        height: column.height + 56
        anchors.verticalCenter: parent.verticalCenter
        x: parent.width - (width + 24) * root.shown
        radius: 32
        color: Colours.palette.m3surfaceContainer

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: column

            x: 16
            y: 28
            width: parent.width - 32
            spacing: 6

            // Controller and clock, at a glance.
            Item {
                width: parent.width
                height: 64

                Row {
                    x: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    visible: Input.pads > 0

                    Symbol {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Input.charging ? "battery_charging_full" : "stadia_controller"
                        size: 28
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
                    }

                    TText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Input.battery >= 0
                        text: Input.battery + "%"
                        font.pixelSize: 20
                        color: Input.battery >= 0 && Input.battery <= 15 ? Colours.palette.m3error : Qt.alpha(Colours.palette.m3onSurface, 0.8)
                    }
                }

                SystemClock {
                    id: clock

                    precision: SystemClock.Minutes
                }

                TText {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: TvState.twelveHour ? ((clock.date.getHours() + 11) % 12 + 1) + Qt.formatTime(clock.date, ":mm") : Qt.formatTime(clock.date, "hh:mm")
                    font.pixelSize: 28
                    font.weight: 600
                }
            }

            Repeater {
                model: root.rows

                Rectangle {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool on: root.index === index

                    width: column.width
                    height: 76
                    radius: 22
                    color: on ? Qt.alpha(Colours.palette.m3onSurface, 0.1) : "transparent"

                    Behavior on color {
                        CAnim {}
                    }

                    FocusRing {
                        anchors.fill: parent
                        radius: 22
                        shown: row.on && Input.mode !== "mouse"
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.index = row.index
                        onClicked: {
                            root.index = row.index;
                            if (row.modelData.id !== "volume")
                                root.activate(row.modelData.id);
                        }
                    }

                    Symbol {
                        x: 22
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.icon
                        fill: row.on ? 1 : 0
                        size: 30
                        color: row.modelData.id === "exit" ? Colours.palette.m3error : Colours.palette.m3onSurface
                    }

                    TText {
                        x: 72
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.label
                        font.pixelSize: 22
                        font.weight: row.on ? 600 : 500
                        color: row.modelData.id === "exit" ? Colours.palette.m3error : Colours.palette.m3onSurface
                    }

                    // Volume: a bar you move with left / right (or click along).
                    Item {
                        visible: row.modelData.id === "volume"
                        anchors.right: parent.right
                        anchors.rightMargin: 22
                        anchors.verticalCenter: parent.verticalCenter
                        width: 230
                        height: 40

                        Rectangle {
                            id: track

                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 56
                            height: 12
                            radius: 6
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.15)

                            Rectangle {
                                width: Math.max(height, parent.width * Math.min(1, (root.vol.volume ?? 0) / 100))
                                height: parent.height
                                radius: 6
                                color: root.vol.muted ? Qt.alpha(Colours.palette.m3onSurface, 0.4) : Colours.palette.m3primary

                                Behavior on width {
                                    Anim {}
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -12
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => root.volume("=" + Math.round(Math.max(0, Math.min(1, (mouse.x - 12) / track.width)) * 20) * 5)
                            }
                        }

                        TText {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.vol.muted ? "—" : (root.vol.volume ?? 0)
                            font.pixelSize: 20
                            font.weight: 600
                        }
                    }

                    // Sound: which output.
                    Row {
                        visible: row.modelData.id === "output"
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Symbol {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: row.on
                            text: "chevron_left"
                            size: 26
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, 200)
                            elide: Text.ElideRight
                            text: root.outputs[root.outputIndex]?.label ?? ""
                            font.pixelSize: 19
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
                        }

                        Symbol {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: row.on
                            text: "chevron_right"
                            size: 26
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
                        }
                    }

                    // Notifications: how many.
                    Rectangle {
                        visible: row.modelData.id === "notifs" && DesktopNotifs.count > 0
                        anchors.right: parent.right
                        anchors.rightMargin: 22
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(32, n.implicitWidth + 16)
                        height: 32
                        radius: 16
                        color: Colours.palette.m3primaryContainer

                        TText {
                            id: n

                            anchors.centerIn: parent
                            text: DesktopNotifs.count
                            font.pixelSize: 16
                            font.weight: 600
                            color: Colours.palette.m3onPrimaryContainer
                        }
                    }
                }
            }
        }
    }
}
