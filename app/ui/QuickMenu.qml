import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.components

// Your picture's menu: the circle round your picture on the bar grows into it (your
// picture stays where it is). Opened from the picture or with Home / Guide over
// whatever is on screen (a video keeps playing behind it); Home again closes it.
// Volume of where TV mode's sound goes, that output, the desktop's notifications,
// switching profile, Settings, and back to the desktop. On Caelestia TV OS there is no
// desktop: Power opens the Power menu (LeavePage) instead of picking on its row.
TvPage {
    id: root

    readonly property bool overlay: true
    readonly property bool isQuickMenu: true
    property int index: 0
    property real shown: 0

    // Where TV mode's sound plays and how loud ({name, label, volume, muted}).
    readonly property var vol: Volume.vol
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
    signal openStats
    signal openDownloads
    signal openPhones

    // Power: what A does (left / right picks), and the one waiting for a second press.
    property int powerIndex: 0
    property string powerConfirm: ""
    readonly property var powerActions: [
        { id: "sleep", label: qsTr("Sleep") },
        { id: "restart", label: qsTr("Restart") },
        { id: "shutdown", label: qsTr("Shut down") }
    ]
    readonly property string powerText: root.powerConfirm === "restart" ? qsTr("Press again to restart") : root.powerConfirm === "shutdown" ? qsTr("Press again to shut down") : root.powerActions[root.powerIndex].label

    onIndexChanged: root.powerConfirm = ""
    onPowerConfirmChanged: if (root.powerConfirm !== "") Sounds.play("warn")

    function power(): void {
        const id = root.powerActions[root.powerIndex].id;
        // Restart and shut down ask twice (anything open is lost); sleep doesn't.
        if (id !== "sleep" && root.powerConfirm !== id) {
            root.powerConfirm = id;
            return;
        }
        root.powerConfirm = "";
        if (id === "sleep")
            Power.sleep();
        else if (id === "restart")
            Power.restart();
        else
            Power.shutdown();
    }

    readonly property var rows: [
        { id: "volume", icon: root.vol.muted || root.vol.volume === 0 ? "volume_off" : "volume_up", label: qsTr("Volume") },
        { id: "output", icon: "speaker", label: qsTr("Sound") },
        ...(Os.enabled ? [] : [{ id: "notifs", icon: "notifications", label: qsTr("Notifications"), count: DesktopNotifs.count }]),
        { id: "downloads", icon: "download", label: qsTr("Downloads"), count: Downloads.count },
        ...(Link.on ? [{ id: "phones", icon: "devices", label: Link.devices.length ? qsTr("Phones and sharing") : qsTr("Connect a phone") }] : []),
        { id: "user", icon: "switch_account", label: qsTr("Switch user") },
        { id: "stats", icon: "insights", label: Stats.recapSeason && Stats.recapReady() ? qsTr("Stats · your %1 recap").arg(Stats.thisYear) : qsTr("Stats") },
        { id: "settings", icon: "settings", label: qsTr("Settings") },
        { id: "power", icon: "power_settings_new", label: qsTr("Power") },
        ...(Os.enabled ? [] : [{ id: "exit", icon: "desktop_windows", label: qsTr("Switch to desktop") }])
    ]
    readonly property string current: root.rows[root.index]?.id ?? ""

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 300
    hints: []

    function volume(arg: string): void {
        Volume.set(arg);
    }

    function cycleOutput(step: int): void {
        const n = root.outputs.length;
        TvConfig.data.audioOutput = root.outputs[(root.outputIndex + step + n) % n].name;
        TvConfig.save();
    }

    function activate(id: string): void {
        switch (id) {
        case "user":
            root.switchUser();
            break;
        case "settings":
            root.openSettings();
            break;
        case "stats":
            root.openStats();
            break;
        case "volume":
            Volume.toggleMute();
            break;
        case "output":
            root.cycleOutput(1);
            break;
        case "notifs":
            root.openNotifications();
            break;
        case "downloads":
            root.openDownloads();
            break;
        case "phones":
            root.openPhones();
            break;
        case "power":
            if (Os.enabled)
                TvState.exit(false);
            else
                root.power();
            break;
        case "exit":
            TvState.exit(false);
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
                Volume.step(a === "right" ? 1 : -1);
            else if (root.current === "output")
                root.cycleOutput(a === "right" ? 1 : -1);
            else if (root.current === "power" && !Os.enabled) {
                root.powerConfirm = "";
                root.powerIndex = (root.powerIndex + (a === "right" ? 1 : root.powerActions.length - 1)) % root.powerActions.length;
            }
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
        id: listProc

        command: ["python3", "-I", Volume.helper, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.sinks = JSON.parse(text);
                } catch (e) {}
            }
        }
    }

    // ------------------------------------------------------------------ the panel

    // The bar's pill grows away from the screen's edge to hold the menu; the bar itself
    // stays as it is, under your thumb. Over a full page (where the bar is hidden) the
    // menu draws its own pill, from the same edge, with no room left for a bar.
    property bool barHidden: false
    readonly property string side: ["top", "bottom", "left", "right"].indexOf(TvConfig.data.navPosition) >= 0 ? TvConfig.data.navPosition : "bottom"
    readonly property bool growUp: side === "bottom"
    readonly property bool besideBar: side === "left" || side === "right"
    readonly property var barRect: root.morphFrom ?? { x: 960 - 280, y: 1080 - 102, width: 560, height: 88 }
    readonly property var bar: {
        const b = root.barRect;
        if (!root.barHidden)
            return b;
        if (root.besideBar)
            return { x: root.side === "left" ? b.x : b.x + b.width, y: b.y, width: 0, height: b.height };
        return { x: b.x, y: root.growUp ? b.y + b.height : b.y, width: b.width, height: 0 };
    }
    // Exactly the bar's width when it grows up or down out of it.
    readonly property real panelW: root.besideBar ? 560 : root.bar.width
    readonly property real listH: column.implicitHeight + header.height + 28
    // How far the pill reaches out for the menu, and how long it gets along the bar.
    readonly property real reach: (root.besideBar ? root.panelW : root.listH) * root.shown
    readonly property real length: root.besideBar ? root.lerp(root.bar.height, Math.max(root.bar.height, root.listH), root.shown) : root.panelW
    // The menu's own part of the pill (beside the bar, not over it).
    readonly property var area: {
        const b = root.bar;
        if (root.besideBar) {
            const y = b.y + b.height / 2 - root.length / 2;
            return { x: root.side === "left" ? b.x + b.width : b.x - root.reach, y: y, width: root.reach, height: root.length };
        }
        const x = b.x + b.width / 2 - root.panelW / 2;
        return { x: x, y: root.growUp ? b.y - root.reach : b.y + b.height, width: root.panelW, height: root.reach };
    }

    function lerp(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }

    // (Again when it's back on top: another menu, opened over Settings, may have had the bar.)
    Binding {
        target: Morph
        property: "menuExtent"
        value: root.reach
        when: !root.barHidden && !root.under
        restoreMode: Binding.RestoreNone
    }

    Binding {
        target: Morph
        property: "menuLength"
        value: root.length
        when: !root.barHidden && !root.under
        restoreMode: Binding.RestoreNone
    }

    // The bar goes back to its own size when the menu goes (restoring "what was there
    // before" could bring back a stretch left by the menu before this one).
    Component.onDestruction: {
        Morph.menuExtent = 0;
        Morph.menuLength = 0;
    }

    readonly property color surface: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1))

    // Over a page there's no bar for it to belong to: it steps out of the way of what it
    // opened (Stats, Settings), so its end doesn't stick out from under the card.
    readonly property bool under: {
        const c = root.parent?.children ?? [];
        const top = c[c.length - 1];
        return !!top && top !== root && !(top.leaving ?? false);
    }

    Binding {
        target: root
        property: "opacity"
        value: 0
        when: root.barHidden && root.under
    }

    // A click anywhere else closes it.
    MouseArea {
        anchors.fill: parent
        onClicked: root.closed()
    }

    // Its own pill when the bar is hidden under a page.
    Rectangle {
        visible: root.barHidden && root.shown > 0
        x: root.besideBar ? Math.min(root.area.x, root.bar.x) : root.area.x
        y: root.besideBar ? root.area.y : Math.min(root.area.y, root.bar.y)
        width: root.besideBar ? root.area.width + root.bar.width : root.area.width
        height: root.besideBar ? root.area.height : root.area.height + root.bar.height
        radius: Math.min(root.barRect.height, root.barRect.width) / 2
        color: root.surface
        opacity: Math.min(1, root.shown * 3)
    }

    Item {
        id: panel

        x: root.area.x
        y: root.area.y
        width: root.area.width
        height: root.area.height
        clip: true

        MouseArea {
            anchors.fill: parent
        }

        // Laid out where the menu ends up; the growing pill reveals it.
        Item {
            id: content

            x: root.side === "right" ? panel.width - root.panelW : 0
            y: root.growUp ? panel.height - root.listH : root.besideBar ? panel.height / 2 - root.listH / 2 : 0
            width: root.panelW
            height: root.listH
            opacity: Math.max(0, root.shown * 1.8 - 0.8)
            transform: Translate {
                y: root.besideBar ? 0 : (1 - root.shown) * (root.growUp ? 30 : -30)
                x: root.besideBar ? (1 - root.shown) * (root.side === "left" ? -30 : 30) : 0
            }

            // Whose menu it is.
            Item {
                id: header

                width: parent.width
                height: 64

                TText {
                    x: 30
                    y: 22
                    width: parent.width - 60
                    elide: Text.ElideRight
                    text: Profiles.active.name
                    font.pixelSize: 22
                    font.weight: 600
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.9)
                }
            }

            Column {
                id: column

                x: 16
                y: header.height
                width: root.panelW - 32
                spacing: 4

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

                        Component.onCompleted: {
                            if (modelData.id === "settings")
                                Morph.mark("menuSettings", row);
                            else if (modelData.id === "stats")
                                Morph.mark("menuStats", row);
                        }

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
                            onEntered: if (TvConfig.data.hoverFocus) root.index = row.index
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

                        // (Not on Volume: its icon says it, and the bar needs the room.)
                        TText {
                            x: 68
                            visible: row.modelData.id !== "volume"
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.label
                            font.pixelSize: 21
                            font.weight: row.on ? 600 : 500
                        }

                        // The button for the focused row, on the row itself.
                        ButtonGlyph {
                            visible: row.on && Input.mode !== "mouse" && ["user", "settings", "exit", "notifs", "downloads"].concat(Os.enabled ? ["power"] : []).indexOf(row.modelData.id) >= 0
                            anchors.right: parent.right
                            anchors.rightMargin: (row.modelData.count ?? 0) > 0 ? 64 : 22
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
                            width: parent.width - 62 - anchors.rightMargin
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
                                    width: Math.max(height, parent.width * Math.min(1, (root.vol.volume ?? 0) / Volume.max))
                                    height: parent.height
                                    radius: 6
                                    color: root.vol.muted ? Qt.alpha(Colours.palette.m3onSurface, 0.4) : Volume.level > Volume.warnAt ? Colours.palette.m3error : Colours.palette.m3primary

                                    Behavior on width {
                                        Anim {}
                                    }
                                }

                                // 100 %: past it is boost.
                                Rectangle {
                                    x: parent.width * 100 / Volume.max - 1
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 2
                                    height: parent.height + 10
                                    radius: 1
                                    color: Qt.alpha(Colours.palette.m3onSurface, 0.4)
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -12
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => Volume.setTo(Math.round(Math.max(0, Math.min(1, (mouse.x - 12) / track.width)) * Volume.max / 5) * 5)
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

                        // Power: which one (left / right), or "Press again ...".
                        Row {
                            visible: row.modelData.id === "power" && !Os.enabled
                            anchors.right: parent.right
                            anchors.rightMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            ButtonGlyph {
                                anchors.verticalCenter: parent.verticalCenter
                                opacity: row.on && Input.mode !== "mouse" && root.powerConfirm === "" ? 1 : 0
                                button: "left"
                                filled: false
                                size: 26
                            }

                            TText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, 200)
                                elide: Text.ElideRight
                                text: root.powerText
                                font.pixelSize: 19
                                color: root.powerConfirm !== "" ? Colours.palette.m3error : Qt.alpha(Colours.palette.m3onSurface, 0.8)
                            }

                            ButtonGlyph {
                                anchors.verticalCenter: parent.verticalCenter
                                opacity: row.on && Input.mode !== "mouse" && root.powerConfirm === "" ? 1 : 0
                                button: "right"
                                filled: false
                                size: 26
                            }
                        }

                        // Notifications: how many.
                        Rectangle {
                            visible: (row.modelData.count ?? 0) > 0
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
                                text: row.modelData.count ?? 0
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
}
