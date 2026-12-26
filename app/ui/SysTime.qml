import QtQuick
import qs.services

SysPage {
    id: root

    property var zones: []
    property string zone: ""
    property bool ntp: true
    property string language: Os.language
    property bool picking: false
    property date now: new Date()
    readonly property var layouts: [["us", "English (US)"], ["gb", "English (UK)"], ["ara", "العربية"], ["de", "Deutsch"], ["es", "Español"], ["fr", "Français"], ["it", "Italiano"], ["tr", "Türkçe"]]

    name: "time"
    title: root.picking ? zoneList.title : qsTr("Time and language")
    status: root.picking ? zoneList.region === "" ? "" : qsTr("Left and right jump to the next letter") : Qt.formatDateTime(root.now, TvState.twelveHour ? "dddd d MMMM, h:mm AP" : "dddd d MMMM, HH:mm")
    instead: root.picking ? zoneList : null

    Component.onCompleted: root.call(["time", "zones"], r => {
        root.zones = r.zones ?? [];
        root.zone = r.current ?? "";
        root.ntp = !!r.ntp;
    })

    Timer {
        running: true
        repeat: true
        interval: 10000
        onTriggered: root.now = new Date()
    }

    rows: [
        { id: "zone", lead: "public", label: qsTr("Time zone"), value: root.zone ? TimeZones.city(root.zone) : "", icon: "chevron_right" },
        { id: "ntp", kind: "toggle", lead: "schedule", label: qsTr("Set the time by itself"), sub: qsTr("From the internet"), on: root.ntp },
        { id: "language", kind: "choice", lead: "translate", label: qsTr("Language"), sub: root.language !== Os.language ? qsTr("From the next restart") : qsTr("For dates and times. The menus are in English"), value: Os.languages.find(l => l.id === root.language)?.label ?? "" },
        { id: "keyboard", kind: "choice", lead: "keyboard", label: qsTr("Keyboard"), sub: qsTr("For one that's plugged in"), value: (root.layouts.find(l => l[0] === TvConfig.data.keyboardLayout) ?? root.layouts[0])[1] }
    ]

    function cycle(id: string, step: int): void {
        if (id === "language") {
            const n = Os.languages.length;
            const to = Os.languages[(Os.languages.findIndex(l => l.id === root.language) + step + n) % n].id;
            root.call(["locale", "set", to], () => root.language = to);
        } else {
            const n = root.layouts.length;
            const to = root.layouts[(Math.max(0, root.layouts.findIndex(l => l[0] === TvConfig.data.keyboardLayout)) + step + n) % n][0];
            root.call(["keyboard", "set", to], () => {
                TvConfig.data.keyboardLayout = to;
                TvConfig.save();
            });
        }
    }

    onStepped: (r, step) => root.cycle(r.id, step)
    onPicked: r => {
        if (r.id === "zone" && root.zones.length) {
            zoneList.start();
            root.picking = true;
        } else if (r.id === "ntp") {
            const on = !root.ntp;
            root.call(["time", "ntp", on ? "on" : "off"], () => root.ntp = on);
        } else if (r.kind === "choice") {
            root.cycle(r.id, 1);
        }
    }

    ZonePicker {
        id: zoneList

        x: 60
        y: 144
        width: root.panelWidth - 120
        height: root.panelHeight - y - 24
        visible: root.picking
        active: visible
        zones: root.zones
        current: root.zone
        base: root.base
        onGone: root.picking = false
        onPicked: z => root.call(["time", "set-zone", z], () => {
            root.zone = z;
            root.picking = false;
            Date.timeZoneUpdated();
            root.now = new Date();
        })
    }
}
