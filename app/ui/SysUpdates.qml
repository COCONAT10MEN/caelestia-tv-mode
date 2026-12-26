import QtQuick
import qs.services
import qs.components

// Is there an update, what's in it, and installing it. Never by itself.
SysPage {
    id: root

    signal update

    name: "updates"
    title: qsTr("Updates")
    status: Os.live ? qsTr("Updates come once Caelestia TV is installed on a disk") : Updates.needsRestart ? qsTr("The update is in. Restart to start using it") : Updates.checking ? qsTr("Looking for updates…") : Updates.error !== "" ? Updates.error : Updates.available ? qsTr("There's a new update") : Updates.checkedAt > 0 ? qsTr("You have the newest version") : ""
    wrong: Updates.error !== "" && !Updates.checking
    below: card.visible ? card.height + 24 : 0

    Component.onCompleted: if (Updates.enabled && !Updates.available) Updates.check()

    rows: {
        const r = [];
        if (Updates.needsRestart)
            r.push({ id: "restart", lead: "restart_alt", label: qsTr("Restart now") });
        else if (Updates.available)
            r.push({ id: "now", lead: "system_update_alt", label: qsTr("Update now"), sub: Updates.found.latest === Updates.failedVersion ? qsTr("This version didn't start here last time") : qsTr("It asks you to restart when it's done"), value: [qsTr("Version %1").arg(Updates.found.latest), Updates.size].filter(t => t).join(" · "), icon: "download" });
        r.push({ id: "version", kind: "info", lead: "tv", leadFill: false, label: qsTr("This version"), value: Os.info.version ?? "" });
        if (!Os.live && !Updates.needsRestart)
            r.push({ id: "check", lead: "refresh", label: qsTr("Look for updates"), sub: Updates.checkedAt > 0 ? qsTr("Last looked at %1").arg(Qt.formatTime(new Date(Updates.checkedAt), TvState.twelveHour ? "h:mm AP" : "HH:mm")) : qsTr("It also looks by itself, and always asks before installing"), off: Updates.checking });
        return r;
    }

    onPicked: r => {
        if (r.id === "now")
            root.update();
        else if (r.id === "check")
            Updates.check();
        else if (r.id === "restart")
            Power.restart();
    }

    Rectangle {
        id: card

        visible: notes.text !== ""
        x: 68
        y: root.panelHeight - height - 40
        width: root.panelWidth - 136
        height: 400
        radius: 28
        color: Qt.alpha(Colours.palette.m3surfaceContainerHighest, 0.45)

        TText {
            x: 32
            y: 26
            text: qsTr("What's new")
            font.pixelSize: 24
            font.weight: 700
            color: Colours.palette.m3primary
        }

        TText {
            id: notes

            x: 32
            y: 74
            width: parent.width - 64
            height: parent.height - y - 24
            text: Updates.available ? (Updates.found.notes ?? "") : ""
            font.pixelSize: 21
            lineHeight: 1.35
            wrapMode: Text.WordWrap
            color: Qt.alpha(Colours.palette.m3onSurface, 0.85)
        }
    }
}
