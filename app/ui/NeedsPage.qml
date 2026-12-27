import QtQuick
import qs.services

// Something TV mode needs isn't installed: what for, and one press to get it. Not optional
// (only the media server is): the page goes once all is there. Only where installing can't
// work now (no internet, another system) it lets you through, and asks again next time.
AskPage {
    id: root

    readonly property bool done: Needs.missing.length === 0
    readonly property bool stuck: !Needs.can || Needs.error === "failed"
    forced: !root.done && !root.stuck
    readonly property string list: Needs.lost.length < 2 ? Needs.lost.join("") : qsTr("%1 and %2").arg(Needs.lost.slice(0, -1).join(", ")).arg(Needs.lost[Needs.lost.length - 1])

    busy: Needs.installing
    title: root.done ? qsTr("All set") : Needs.installing ? qsTr("Installing…") : qsTr("One more thing to install")
    text: root.done ? qsTr("Everything TV mode needs is installed. New video parts work the next time TV mode opens.")
        : !Needs.can ? qsTr("TV mode needs these for %1. Install them with your system's package manager: %2").arg(root.list).arg(Needs.missing.join(", "))
        : Needs.installing ? qsTr("This takes a minute or so.")
        : Needs.error === "busy" ? qsTr("Something else is being installed right now. Try again when it's done.")
        : Needs.error === "failed" ? qsTr("That didn't work. Check the internet and update your system, then try again. Still missing: %1").arg(Needs.missing.join(", "))
        : qsTr("TV mode needs it for %1. It takes a minute, and your system asks for your password, so have a keyboard at hand.").arg(root.list)
    rows: root.done ? [{ id: "close", icon: "check", label: qsTr("OK"), sub: "" }] : [
        { id: "install", icon: "download", label: Needs.error ? qsTr("Try again") : qsTr("Install now"), sub: Needs.missing.length === 1 ? qsTr("1 program") : qsTr("%1 programs").arg(Needs.missing.length) },
        { id: "close", icon: "schedule", label: qsTr("Go on for now"), sub: qsTr("Asks again next time") }
    ].filter(r => r.id === "install" ? Needs.can : root.stuck)
    onRowsChanged: root.index = 0
    backHint: root.forced ? "" : root.done ? qsTr("Close") : qsTr("Go on for now")
    onLeave: if (!root.done) Needs.passed = true

    onPicked: id => id === "install" ? Needs.install() : root.closed()
}
