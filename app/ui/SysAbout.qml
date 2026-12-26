import QtQuick
import qs.services

SysPage {
    id: root

    readonly property var i: Os.info

    // Who draws what's on screen: the graphics chip's driver by its own name, or the
    // processor ("software"), which is slow and choppy. Asked of this very window.
    readonly property string drawnBy: {
        const d = drawn.item;
        if (drawn.status === Loader.Error)
            return qsTr("Unknown");
        if (!d || d.api === "")
            return "";
        const soft = d.api === "Software" || /llvmpipe|softpipe|swrast|software/i.test(d.renderer);
        if (soft)
            return i.safeGraphics ? qsTr("Software: safe graphics mode is on") : qsTr("Software, not the graphics chip");
        const name = d.renderer.replace(/^Mesa\s+/, "").replace(/\((R|TM)\)/g, "").replace(/\s+/g, " ").trim();
        return name === "" ? d.api : `${name}, ${d.api}`;
    }

    name: "about"
    title: qsTr("About")
    status: qsTr("Built on Arch Linux, KWin, Quickshell and Caelestia KDE")

    rows: [
        { id: "name", lead: "edit", label: qsTr("This TV's name"), value: Os.tvName },
        { id: "version", kind: "info", lead: "tv", label: i.os || "Caelestia TV", value: i.version ?? "" },
        { id: "snapshot", kind: "info", lead: "event", label: qsTr("System packages from"), value: i.snapshot ? Qt.formatDate(new Date(i.snapshot + "T12:00:00"), "d MMMM yyyy") : "" },
        { id: "where", kind: "info", lead: Os.live ? "usb" : "hard_drive", label: qsTr("Running from"), value: Os.live ? qsTr("The USB stick") : qsTr("This device's disk") },
        { id: "cpu", kind: "info", lead: "memory", label: qsTr("Processor"), value: String(i.cpu ?? "") },
        { id: "gpu", kind: "info", lead: "display_settings", label: qsTr("Graphics"), value: String(i.gpu ?? "") },
        { id: "drawn", kind: "info", lead: "speed", label: qsTr("Drawn by"), value: root.drawnBy },
        { id: "ram", kind: "info", lead: "memory_alt", label: qsTr("Memory"), value: typeof i.ram === "number" ? qsTr("%1 GB").arg(Math.round(i.ram * 10) / 10) : String(i.ram ?? "") }
    ]

    onPicked: root.entry.start(qsTr("This TV's name"), Os.tvName)

    Loader {
        id: drawn

        source: "SysDrawnBy.qml"
    }

    Connections {
        target: root.entry

        function onSaved(name: string): void {
            Os.nameTv(name.slice(0, 40), r => {
                if (!r.ok)
                    root.say(r.error, true);
            });
        }
    }
}
