import QtQuick
import qs.services

// Linux itself, for when it's needed.
SysPage {
    id: root

    signal open(string id)

    // There's an admin password already: changing it or taking it away takes that one.
    readonly property bool hasPassword: Os.info.adminPassword ?? false
    // What's being typed: "new", or the current one to "change" it or "clear" it.
    property string asking: "new"
    property string current: ""

    function ask(what: string): void {
        root.asking = what;
        if (what !== "new")
            root.current = "";
        root.entry.start(what === "new" ? qsTr("New admin password") : qsTr("Current admin password"), "");
    }

    function changed(has: bool, text: string): void {
        Os.info = Object.assign({}, Os.info, { adminPassword: has });
        root.list.focusRow("password");
        root.say(text, false);
    }

    name: "advanced"
    title: qsTr("Advanced")
    status: qsTr("The Linux under Caelestia TV. Ctrl+Alt+F2 gives a text login too")

    rows: [
        { id: "terminal", lead: "terminal", label: qsTr("Open a terminal"), sub: qsTr("Type exit to come back"), icon: "open_in_new" },
        { id: "password", lead: "key", label: root.hasPassword ? qsTr("Change the admin password") : qsTr("Set the admin password"), sub: root.hasPassword ? qsTr("For sudo in the terminal") : qsTr("Turns on sudo in the terminal"), icon: "chevron_right" },
        { id: "clear", lead: "key_off", label: qsTr("Take the admin password away"), sub: root.hasPassword ? qsTr("Turns sudo off again") : qsTr("None is set"), icon: root.hasPassword ? "chevron_right" : "", off: !root.hasPassword },
        { id: "logs", lead: "description", label: qsTr("System log"), sub: qsTr("The last 200 lines, for when you ask for help"), icon: "chevron_right" },
        { id: "setup", lead: "restart_alt", label: root.confirm === "setup" ? qsTr("Press again to start the setup") : qsTr("Set up again"), sub: qsTr("The questions from the first start. Your profiles stay") }
    ]

    onPicked: r => {
        switch (r.id) {
        case "terminal":
            Launcher.openTerminal();
            break;
        case "password":
            root.current = "";
            root.ask(root.hasPassword ? "change" : "new");
            break;
        case "clear":
            root.ask("clear");
            break;
        case "logs":
            root.open("logs");
            break;
        case "setup":
            if (root.sure("setup"))
                Os.setSetup("reset", x => {
                    if (!x.ok)
                        root.say(x.error, true);
                });
            break;
        }
    }

    Component.onCompleted: root.entry.secret = true

    Connections {
        target: root.entry

        function onSaved(password: string): void {
            if (root.asking === "change") {
                root.current = password;
                root.ask("new");
            } else if (root.asking === "clear") {
                root.call(["admin-password", "clear"], () => root.changed(false, qsTr("sudo is off")), password);
            } else {
                root.call(["admin-password", "set"], () => root.changed(true, qsTr("sudo works in the terminal now")), root.current !== "" ? root.current + "\n" + password : password);
                root.current = "";
            }
        }
    }
}
