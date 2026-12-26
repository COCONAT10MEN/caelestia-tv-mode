import QtQuick
import qs.services

// Linux itself, for when it's needed.
SysPage {
    id: root

    signal open(string id)

    name: "advanced"
    title: qsTr("Advanced")
    status: qsTr("The Linux under Caelestia TV. Ctrl+Alt+F2 gives a text login too")

    rows: [
        { id: "terminal", lead: "terminal", label: qsTr("Open a terminal"), sub: qsTr("Type exit to come back"), icon: "open_in_new" },
        { id: "password", lead: "key", label: qsTr("Set the admin password"), sub: qsTr("Turns on sudo in the terminal"), icon: "chevron_right" },
        { id: "clear", lead: "key_off", label: root.confirm === "clear" ? qsTr("Press again to take it away") : qsTr("Take the admin password away"), sub: qsTr("Turns sudo off again") },
        { id: "logs", lead: "description", label: qsTr("System log"), sub: qsTr("The last 200 lines, for when you ask for help"), icon: "chevron_right" },
        { id: "setup", lead: "restart_alt", label: root.confirm === "setup" ? qsTr("Press again to start the setup") : qsTr("Set up again"), sub: qsTr("The questions from the first start. Your profiles stay") }
    ]

    onPicked: r => {
        switch (r.id) {
        case "terminal":
            Launcher.openTerminal();
            break;
        case "password":
            root.entry.start(qsTr("New admin password"), "");
            break;
        case "clear":
            if (root.sure("clear"))
                root.call(["admin-password", "clear"], () => root.say(qsTr("sudo is off"), false));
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
            root.call(["admin-password", "set"], () => root.say(qsTr("sudo works in the terminal now"), false), password);
        }
    }
}
