import QtQuick
import qs.services

// Controllers, remotes and headphones: what's paired, what's near, and pairing it.
SysPage {
    id: root

    property bool on: true
    property bool available: true
    property bool scanning: false
    property var devices: []
    // The device being worked on.
    property string busyMac: ""
    readonly property var icons: ({ controller: "stadia_controller", remote: "settings_remote", audio: "headphones", keyboard: "keyboard", mouse: "mouse" })

    name: "bluetooth"
    title: qsTr("Bluetooth")

    Component.onCompleted: {
        Os.run(["bt", "state"], r => {
            if (!root) // The page has closed meanwhile.
                return;
            root.available = r.ok && (r.available ?? true);
            root.on = !!r.enabled;
            if (!root.available)
                root.status = qsTr("There's no Bluetooth on this device");
            else if (root.on)
                root.scan();
        });
    }

    property var job: null
    onDismissing: root.job?.cancel()

    function add(d: var): void {
        const i = root.devices.findIndex(x => x.mac === d.mac);
        root.devices = i >= 0 ? root.devices.map(x => x.mac === d.mac ? d : x) : root.devices.concat([d]);
    }

    function scan(): void {
        if (root.scanning)
            return;
        root.scanning = true;
        root.say(qsTr("Looking for devices. Put the controller or headphones in pairing mode"), false);
        root.job = Os.run(["bt", "scan", "20"], r => {
            if (!root) // The page has closed meanwhile.
                return;
            root.job = null;
            root.scanning = false;
            if (r.ok) {
                root.devices = r.devices ?? [];
                root.say(root.devices.length ? "" : qsTr("Nothing found. Is it in pairing mode?"), false);
            } else {
                root.say(r.error, true);
            }
        }, o => {
            if (o.device?.mac)
                root.add(o.device);
        });
    }

    rows: {
        const r = [];
        if (!root.available)
            return r;
        r.push({ id: "enable", kind: "toggle", lead: "bluetooth", label: qsTr("Bluetooth"), on: root.on });
        if (!root.on)
            return r;
        const order = d => d.connected ? 0 : d.paired ? 1 : d.kind === "other" ? 3 : 2;
        for (const d of root.devices.slice().sort((a, b) => order(a) - order(b) || (a.name ?? "").localeCompare(b.name ?? "")))
            r.push({ id: d.mac, device: d, lead: root.icons[d.kind] ?? "bluetooth", label: d.name || d.mac, sub: root.busyMac === d.mac ? qsTr("Connecting…") : d.connected ? qsTr("Connected") : d.paired ? qsTr("Paired") : qsTr("Press to pair"), icon: d.connected ? "check" : d.paired ? "" : "add" });
        r.push({ id: "scan", lead: "refresh", label: root.scanning ? qsTr("Looking for devices…") : qsTr("Look for devices"), off: root.scanning });
        return r;
    }

    // Pairing then connecting, or only connecting.
    function join(d: var): void {
        root.busyMac = d.mac;
        const fail = r => {
            root.busyMac = "";
            root.say(r.error || qsTr("Couldn't connect to %1").arg(d.name), true);
        };
        const connect = () => Os.run(["bt", "connect", d.mac], r => {
            if (!root) // The page has closed meanwhile.
                return;
            if (!r.ok) {
                fail(r);
                return;
            }
            root.busyMac = "";
            root.add(Object.assign({}, d, { paired: true, connected: true }));
            root.say(qsTr("%1 is connected").arg(d.name), false);
        });
        if (d.paired)
            connect();
        else
            Os.run(["bt", "pair", d.mac], r => {
                if (root)
                    r.ok ? connect() : fail(r);
            });
    }

    onPicked: r => {
        if (r.id === "enable") {
            const on = !root.on;
            root.on = on;
            if (!on) {
                root.job?.cancel();
                root.job = null;
                root.scanning = false;
                root.devices = [];
                root.say("", false);
            }
            Os.run(["bt", "enable", on ? "on" : "off"], x => {
                if (!root) // The page has closed meanwhile.
                    return;
                if (!x.ok) {
                    root.on = !on;
                    root.say(x.error, true);
                } else if (on) {
                    root.scan();
                }
            });
        } else if (r.id === "scan") {
            root.scan();
        } else if (r.device && root.busyMac === "") {
            const d = r.device;
            if (!d.paired) {
                root.join(d);
                return;
            }
            root.asked = d;
            root.sheet.ask({
                icon: r.lead,
                title: d.name || d.mac,
                text: d.connected ? qsTr("Connected.") : qsTr("Paired, not connected. Turn it on first."),
                buttons: (d.connected ? [] : [{ id: "join", label: qsTr("Connect") }]).concat([{ id: "close", label: qsTr("Close") }, { id: "remove", label: qsTr("Remove it") }])
            });
        }
    }

    property var asked: null

    Connections {
        target: root.sheet

        function onAnswered(id: string): void {
            const d = root.asked;
            if (id === "join")
                root.join(d);
            else if (id === "remove")
                root.call(["bt", "remove", d.mac], () => {
                    root.devices = root.devices.filter(x => x.mac !== d.mac);
                    root.say(qsTr("%1 was removed").arg(d.name), false);
                });
        }
    }
}
