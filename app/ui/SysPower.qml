import QtQuick
import qs.services

SysPage {
    id: root

    name: "power"
    title: qsTr("Power and sleep")

    readonly property var steps: ({ screensaver: [0, 2, 5, 10, 15, 30, 60], idleSleep: [0, 15, 30, 60, 120] })

    function mins(n: int): string {
        return n === 0 ? qsTr("Never") : n >= 60 ? qsTr("%1 h").arg(n / 60) : qsTr("%1 min").arg(n);
    }

    rows: [
        { id: "sleep", lead: "bedtime", label: qsTr("Sleep") },
        { id: "restart", lead: "restart_alt", label: root.confirm === "restart" ? qsTr("Press again to restart") : qsTr("Restart") },
        { id: "off", lead: "power_settings_new", label: root.confirm === "off" ? qsTr("Press again to power off") : qsTr("Power off") },
        { id: "screensaver", kind: "choice", lead: "wallpaper", label: qsTr("Screensaver"), sub: qsTr("After this long with nothing pressed. Never over a video"), value: root.mins(TvConfig.data.screensaver) },
        { id: "idleSleep", kind: "choice", lead: "mode_night", label: qsTr("Sleep when idle"), sub: TvConfig.data.screensaver === 0 ? qsTr("Needs the screensaver on") : qsTr("Once the screensaver has run this long, unless music plays or something downloads"), value: root.mins(TvConfig.data.idleSleep) }
    ]

    function cycle(id: string, step: int): void {
        const v = root.steps[id];
        TvConfig.data[id] = v[(Math.max(0, v.indexOf(TvConfig.data[id])) + step + v.length) % v.length];
        TvConfig.save();
    }

    onStepped: (r, step) => root.cycle(r.id, step)
    onPicked: r => {
        if (r.kind === "choice")
            root.cycle(r.id, 1);
        else if (r.id === "sleep")
            Power.sleep();
        else if (root.sure(r.id))
            r.id === "off" ? Power.shutdown() : Power.restart();
    }
}
