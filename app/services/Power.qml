pragma Singleton

import QtQuick
import Quickshell

// Sleep, restart, shut down the PC (the menu's Power row, and sleep when idle), through
// systemd like the desktop's own buttons. With TV_DRY_RUN (the test copy) nothing
// happens but a line in the log.
Singleton {
    id: root

    readonly property bool dry: (Quickshell.env("TV_DRY_RUN") || "") !== ""

    function run(what: string): void {
        if (root.dry) {
            console.warn("[tv] power (dry run): " + what);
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
