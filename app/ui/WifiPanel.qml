import QtQuick
import qs.services

// Wi-Fi networks to pick from, with the password typed on the same on-screen keyboard as
// everything else. Used by the first setup and by Settings → System.
Item {
    id: root

    // The page the password and the questions cover.
    property Item page: null
    property bool active: true
    property color base: Colours.palette.m3surfaceContainerLowest
    // Settings: with the switch and "Forget". The setup only picks a network.
    property bool manage: false
    // The setup's own rows after the networks (skip).
    property var extraRows: []

    property bool enabled_: true
    property bool scanning: false
    property bool scanned: false
    property var networks: []
    property string connecting: ""
    property string error: ""
    readonly property string connected: networks.find(n => n.connected)?.ssid ?? ""
    readonly property bool typing: password.open
    readonly property bool asking: password.open || sheet.open
    readonly property var hints: password.open ? password.hints : [{ button: "accept", label: qsTr("Select") }].concat(root.manage ? [{ button: "back", label: qsTr("Close") }] : [])
    readonly property string status: root.error !== "" ? root.error : root.connecting !== "" ? qsTr("Connecting to %1…").arg(root.connecting) : root.connected !== "" ? qsTr("Connected to %1").arg(root.connected) : root.scanning ? qsTr("Looking for networks…") : !root.enabled_ ? qsTr("Wi-Fi is off") : root.scanned && root.networks.length === 0 ? qsTr("No networks found") : ""

    signal joined(string ssid)
    signal extra(string id)

    function bars(signal: int): string {
        return signal >= 75 ? "signal_wifi_4_bar" : signal >= 50 ? "network_wifi_3_bar" : signal >= 25 ? "network_wifi_2_bar" : "network_wifi_1_bar";
    }

    readonly property var rows: {
        const r = [];
        if (root.manage)
            r.push({ id: "enable", kind: "toggle", lead: "wifi", label: qsTr("Wi-Fi"), on: root.enabled_ });
        if (root.enabled_) {
            for (const n of root.networks)
                r.push({
                    id: "net:" + n.ssid,
                    net: n,
                    lead: root.bars(n.signal),
                    label: n.ssid,
                    sub: root.connecting === n.ssid ? qsTr("Connecting…") : n.connected ? qsTr("Connected") : n.saved ? qsTr("Saved") : "",
                    icon: n.connected ? "check" : n.secure ? "lock" : ""
                });
            r.push({ id: "again", lead: "refresh", label: root.scanning ? qsTr("Looking for networks…") : qsTr("Look again"), off: root.scanning });
        }
        return r.concat(root.extraRows);
    }

    Component.onCompleted: root.scan()

    function scan(): void {
        if (root.scanning)
            return;
        root.scanning = true;
        Os.run(["wifi", "state"], s => {
            if (!root) // The page has closed meanwhile.
                return;
            root.enabled_ = s.ok ? (s.enabled ?? true) : true;
            if (!root.enabled_) {
                root.scanning = false;
                return;
            }
            Os.run(["wifi", "list"], r => {
                if (!root) // The page has closed meanwhile.
                    return;
                root.scanning = false;
                root.scanned = true;
                if (!r.ok) {
                    root.error = r.error || qsTr("Couldn't look for networks");
                    return;
                }
                // One row per name (the same network from several boxes), strongest first,
                // the one in use on top.
                const best = {};
                for (const n of r.networks ?? [])
                    if (n.ssid && (!best[n.ssid] || n.connected || !best[n.ssid].connected && n.signal > best[n.ssid].signal))
                        best[n.ssid] = n;
                root.networks = Object.values(best).sort((a, b) => (b.connected ? 1 : 0) - (a.connected ? 1 : 0) || b.signal - a.signal);
                if (!root.focused && root.networks.length) {
                    root.focused = true;
                    list.focusRow("net:" + root.networks[0].ssid);
                }
            });
        });
    }

    // The first list in puts the focus on its first network, once.
    property bool focused: false

    function join(ssid: string, pass: string): void {
        root.error = "";
        root.connecting = ssid;
        Os.run(["wifi", "connect", ssid], r => {
            if (!root) // The page has closed meanwhile.
                return;
            root.connecting = "";
            if (r.ok) {
                root.networks = root.networks.map(n => Object.assign({}, n, { connected: n.ssid === ssid, saved: n.saved || n.ssid === ssid }));
                root.joined(ssid);
            } else {
                Sounds.play("error");
                root.error = r.error || qsTr("Couldn't connect to %1").arg(ssid);
                // Wrong password most likely: straight back to typing it.
                if (root.networks.find(n => n.ssid === ssid)?.secure && root.active)
                    root.askPassword(ssid, qsTr("Couldn't connect. Check the password for %1").arg(ssid));
            }
        }, null, pass);
    }

    function askPassword(ssid: string, title: string): void {
        password.ssid = ssid;
        password.start(title || qsTr("Password for %1").arg(ssid), "");
    }

    function run(r: var): void {
        root.focused = true;
        if (r.id === "enable") {
            const on = !root.enabled_;
            root.enabled_ = on;
            root.error = "";
            Os.run(["wifi", "enable", on ? "on" : "off"], x => {
                if (!root) // The page has closed meanwhile.
                    return;
                if (!x.ok) {
                    root.enabled_ = !on;
                    root.error = x.error ?? "";
                } else if (on) {
                    again.restart();
                } else {
                    root.networks = [];
                }
            });
        } else if (r.id === "again") {
            root.scan();
        } else if (r.net) {
            if (root.connecting !== "")
                return;
            const n = r.net;
            if (n.connected && !root.manage) {
                root.joined(n.ssid);
            } else if (root.manage && (n.connected || n.saved)) {
                sheet.ssid = n.ssid;
                sheet.ask({
                    icon: root.bars(n.signal),
                    title: n.ssid,
                    text: n.connected ? qsTr("You're connected to this network.") : qsTr("This TV knows its password."),
                    buttons: (n.connected ? [] : [{ id: "join", label: qsTr("Connect") }]).concat([{ id: "close", label: qsTr("Close") }, { id: "forget", label: qsTr("Forget it") }])
                });
            } else if (n.secure && !n.saved) {
                root.askPassword(n.ssid, "");
            } else {
                root.join(n.ssid, "");
            }
        } else {
            root.extra(r.id);
        }
    }

    function typeText(t: string): void {
        password.type(t);
    }

    function nav(a: string): bool {
        if (sheet.open)
            return sheet.nav(a);
        if (password.open) {
            password.nav(a);
            return true;
        }
        return list.nav(a);
    }

    Timer {
        id: again

        interval: 1500
        onTriggered: root.scan()
    }

    OsList {
        id: list

        anchors.fill: parent
        rows: root.rows
        active: root.active && !root.asking
        base: root.base
        onPicked: r => root.run(r)
    }

    NameSheet {
        id: password

        property string ssid: ""

        parent: root.page ?? root
        secret: true
        onSaved: t => root.join(password.ssid, t)
    }

    AskSheet {
        id: sheet

        property string ssid: ""

        parent: root.page ?? root
        onAnswered: id => {
            if (id === "join")
                root.join(sheet.ssid, "");
            else if (id === "forget")
                Os.run(["wifi", "forget", sheet.ssid], () => root?.scan());
        }
    }
}
