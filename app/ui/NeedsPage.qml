import QtQuick
import qs.services

// Something TV mode needs isn't installed: what for, and one press to get it.
AskPage {
    id: root

    readonly property bool done: Needs.missing.length === 0
    readonly property string list: Needs.lost.length < 2 ? Needs.lost.join("") : qsTr("%1 and %2").arg(Needs.lost.slice(0, -1).join(", ")).arg(Needs.lost[Needs.lost.length - 1])

    busy: Needs.installing
    title: root.done ? qsTr("All set") : Needs.installing ? qsTr("Installing…") : qsTr("A few things are missing")
    text: root.done ? qsTr("Everything TV mode needs is installed. New video parts work the next time TV mode opens.")
        : !Needs.can ? qsTr("Without them some things don't work: %1. Install these with your system's package manager: %2").arg(root.list).arg(Needs.missing.join(", "))
        : Needs.installing ? qsTr("This takes a minute or so.")
        : Needs.error === "busy" ? qsTr("Something else is being installed right now. Try again when it's done.")
        : Needs.error === "failed" ? qsTr("That didn't work. Update your system first, then try again. Still missing: %1").arg(Needs.missing.join(", "))
        : qsTr("Without them some things don't work: %1. It takes a minute to install, and your system asks for your password, so have a keyboard at hand.").arg(root.list)
    rows: root.done || !Needs.can ? [{ id: "close", icon: "check", label: qsTr("OK"), sub: "" }] : [
        { id: "install", icon: "download", label: Needs.error ? qsTr("Try again") : qsTr("Install now"), sub: Needs.missing.length === 1 ? qsTr("1 program") : qsTr("%1 programs").arg(Needs.missing.length) },
        { id: "close", icon: "schedule", label: qsTr("Not now"), sub: "" }
    ]
    onRowsChanged: root.index = 0
    backHint: root.done ? qsTr("Close") : qsTr("Not now")
    // (Settings, About has it for later.)
    onLeave: if (!root.done) Needs.skip()

    onPicked: id => id === "install" ? Needs.install() : root.closed()
}
