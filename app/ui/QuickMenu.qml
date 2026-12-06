import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.components

// Your picture's menu: the circle round your picture on the bar grows into it (your
// picture stays where it is). Opened from the picture or with Home / Guide over
// whatever is on screen (a video keeps playing behind it); Home again closes it.
// Volume of where TV mode's sound goes, that output, the desktop's notifications,
// switching profile, Settings, and back to the desktop.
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
    signal switchUser
    signal openSettings

    readonly property var rows: [
        { id: "volume", icon: root.vol.muted || root.vol.volume === 0 ? "volume_off" : "volume_up", label: qsTr("Volume") },
        { id: "output", icon: "speaker", label: qsTr("Sound") },
        { id: "notifs", icon: "notifications", label: qsTr("Notifications") },
        { id: "user", icon: "switch_account", label: qsTr("Switch user") },
        { id: "settings", icon: "settings", label: qsTr("Settings") },
        { id: "exit", icon: "desktop_windows", label: qsTr("Switch to desktop") }
    ]
    readonly property string current: root.rows[root.index]?.id ?? ""

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 300
    hints: []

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
        case "user":
            root.switchUser();
            break;
        case "settings":
            root.openSettings();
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
            // Past the last row: back down to your picture, i.e. closed.
            if (root.index === root.rows.length - 1 && root.growUp)
                return false;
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
            duration: root.shown > 0.5 ? 300 : 520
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

    // ------------------------------------------------------------------ the panel

    readonly property string side: ["top", "bottom", "left", "right"].indexOf(TvConfig.data.navPosition) >= 0 ? TvConfig.data.navPosition : "bottom"
    readonly property bool growUp: side === "bottom"
    readonly property bool besideBar: side === "left" || side === "right"
    // The ring round your picture on the bar (where the panel grows from).
    readonly property var src: {
        const r = root.morphFrom ?? { x: 960 - 48, y: 1080 - 110, width: 96, height: 96 };
        return { x: r.x - 6, y: r.y - 6, width: r.width + 12, height: r.height + 12 };
    }
    readonly property real ringSize: src.height
    readonly property real panelW: 560
    readonly property real listH: column.implicitHeight + 32
    // Bar at the top or bottom: the panel holds your picture at its end; at a side it
    // opens next to it.
    readonly property var dest: {
        const w = root.panelW;
        if (root.besideBar) {
            const h = root.listH;
            const y = Math.max(24, Math.min(1080 - h - 24, root.src.y + root.src.height / 2 - h / 2));
            return { x: root.side === "left" ? root.src.x + root.src.width + 16 : root.src.x - w - 16, y: y, width: w, height: h };
        }
        const h = root.listH + root.ringSize;
        const x = root.src.x + root.src.width / 2 - w / 2;
        return { x: x, y: root.growUp ? root.src.y + root.src.height - h : root.src.y, width: w, height: h };
    }

    function lerp(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }

    readonly property color surface: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1))

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.35 * root.shown)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    Rectangle {
        id: panel

        // The ring itself, stretched: same colour all the way, the corners stay round.
        x: root.lerp(root.src.x, root.dest.x, root.shown)
        y: root.lerp(root.src.y, root.dest.y, root.shown)
        width: root.lerp(root.src.width, root.dest.width, root.shown)
        height: root.lerp(root.src.height, root.dest.height, root.shown)
        radius: Math.min(root.ringSize / 2, width / 2, height / 2)
        color: root.surface
        clip: true

        MouseArea {
            anchors.fill: parent
        }

        // Your picture, exactly where it is on the bar.
        Rectangle {
            visible: !root.besideBar
            x: root.src.x + 6 - panel.x
            y: root.src.y + 6 - panel.y
            width: root.ringSize - 12
            height: width
            radius: width / 2
            color: Colours.palette.m3primary

            ProfileAvatar {
                anchors.centerIn: parent
                width: parent.width - 12
                height: width
                size: width
                profile: Profiles.active
            }
        }

        // Controller battery, beside your picture.
        Row {
            visible: Input.pads > 0 && !root.besideBar
            opacity: Math.max(0, root.shown * 2 - 1)
            x: 28
            y: root.growUp ? panel.height - root.ringSize / 2 - height / 2 : root.ringSize / 2 - height / 2
            spacing: 8

            Symbol {
                anchors.verticalCenter: parent.verticalCenter
                text: Input.charging ? "battery_charging_full" : "stadia_controller"
                size: 26
                color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
            }

            TText {
                anchors.verticalCenter: parent.verticalCenter
                visible: Input.battery >= 0
                text: Input.battery + "%"
                font.pixelSize: 19
                color: Input.battery >= 0 && Input.battery <= 15 ? Colours.palette.m3error : Qt.alpha(Colours.palette.m3onSurface, 0.75)
            }
        }

        TText {
            visible: !root.besideBar
            opacity: Math.max(0, root.shown * 2 - 1)
            anchors.right: parent.right
            anchors.rightMargin: 28
            y: root.growUp ? panel.height - root.ringSize / 2 - height / 2 : root.ringSize / 2 - height / 2
            width: Math.min(implicitWidth, root.panelW / 2 - root.ringSize / 2 - 40)
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            text: Profiles.active.name
            font.pixelSize: 20
            font.weight: 600
            color: Qt.alpha(Colours.palette.m3onSurface, 0.85)
        }

        Column {
            id: column

            x: 16
            y: root.growUp || root.besideBar ? 16 : root.ringSize + 16
            width: root.panelW - 32
            spacing: 4
            // The rows come in once the panel has mostly grown, and go first.
            opacity: Math.max(0, root.shown * 1.8 - 0.8)
            transform: Translate {
                y: (1 - root.shown) * (root.growUp ? 30 : -30)
            }

            Repeater {
                model: root.rows

                Rectangle {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool on: root.index === index

                    width: column.width
                    height: 72
                    radius: 36
                    color: on ? Qt.alpha(Colours.palette.m3primary, 0.16) : "transparent"

                    Component.onCompleted: if (modelData.id === "settings")
                        Morph.mark("menuSettings", row)

                    Behavior on color {
                        CAnim {}
                    }

                    FocusRing {
                        anchors.fill: parent
                        radius: 36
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
                        size: 28
                        color: row.on ? Colours.palette.m3primary : Colours.palette.m3onSurface
                    }

                    TText {
                        x: 68
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.label
                        font.pixelSize: 21
                        font.weight: row.on ? 600 : 500
                    }

                    // The button for the focused row, on the row itself.
                    ButtonGlyph {
                        visible: row.on && Input.mode !== "mouse" && ["user", "settings", "exit", "notifs"].indexOf(row.modelData.id) >= 0
                        anchors.right: parent.right
                        anchors.rightMargin: row.modelData.id === "notifs" && DesktopNotifs.count > 0 ? 64 : 22
                        anchors.verticalCenter: parent.verticalCenter
                        button: "accept"
                        size: 28
                    }

                    // Volume: a bar you move with left / right (or click along).
                    Item {
                        visible: row.modelData.id === "volume"
                        anchors.right: parent.right
                        anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        width: 290
                        height: 40

                        ButtonGlyph {
                            id: volLeft

                            anchors.verticalCenter: parent.verticalCenter
                            opacity: row.on && Input.mode !== "mouse" ? 1 : 0
                            button: "left"
                            filled: false
                            size: 26
                        }

                        Rectangle {
                            id: track

                            anchors.verticalCenter: parent.verticalCenter
                            x: 38
                            width: parent.width - 38 - 82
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

                        ButtonGlyph {
                            x: track.x + track.width + 12
                            anchors.verticalCenter: parent.verticalCenter
                            opacity: row.on && Input.mode !== "mouse" ? 1 : 0
                            button: "right"
                            filled: false
                            size: 26
                        }

                        TText {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.vol.muted ? "—" : (root.vol.volume ?? 0)
                            font.pixelSize: 19
                            font.weight: 600
                        }
                    }

                    // Sound: which output.
                    Row {
                        visible: row.modelData.id === "output"
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        ButtonGlyph {
                            anchors.verticalCenter: parent.verticalCenter
                            opacity: row.on && Input.mode !== "mouse" ? 1 : 0
                            button: "left"
                            filled: false
                            size: 26
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, 220)
                            elide: Text.ElideRight
                            text: root.outputs[root.outputIndex]?.label ?? ""
                            font.pixelSize: 19
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
                        }

                        ButtonGlyph {
                            anchors.verticalCenter: parent.verticalCenter
                            opacity: row.on && Input.mode !== "mouse" ? 1 : 0
                            button: "right"
                            filled: false
                            size: 26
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
                        color: Colours.palette.m3primary

                        TText {
                            id: n

                            anchors.centerIn: parent
                            text: DesktopNotifs.count
                            font.pixelSize: 16
                            font.weight: 600
                            color: Colours.palette.m3onPrimary
                        }
                    }
                }
            }
        }
    }
}
