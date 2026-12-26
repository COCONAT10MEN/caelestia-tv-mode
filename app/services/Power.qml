pragma Singleton

import QtQuick
import Quickshell

// Sleep, restart, shut down the PC (the menu's Power row, and sleep when idle), through
// systemd like the desktop's own buttons. With TV_DRY_RUN (the test copy) nothing
// happens but a line in the log. On Caelestia TV OS its own helper does it.
Singleton {
    id: root

    readonly property bool dry: (Quickshell.env("TV_DRY_RUN") || "") !== ""

    // Why it didn't happen, to show ("" when it did, or nothing was asked).
    signal failed(string message)

    function run(what: string): void {
        if (root.dry) {
            console.warn("[tv] power (dry run): " + what);
            return;
        }
        if (Os.enabled) {
            Stats.flush();
            const id = ({ poweroff: "off" })[what] ?? what;
            Os.run(["power", id], r => {
                if (!r.ok)
                    root.failed(r.error || qsTr("That didn't work. Try again."));
            });
            return;
        }
        Quickshell.execDetached(["systemctl", what]);
    }

    function sleep(): void {
        root.run("suspend");
    }

    function restart(): void {
        root.run("reboot");
    }

    function shutdown(): void {
        root.run("poweroff");
    }
}
