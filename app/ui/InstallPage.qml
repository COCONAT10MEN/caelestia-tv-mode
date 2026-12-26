import QtQuick
import qs.services
import qs.components

// Installs Caelestia TV on this device's disk, from the live USB: which disk, a plain warning
// that takes two separate presses, how far it is, then a restart. Opened from the first setup
// and from Settings → System; until the second press it can be left at any point.
TvPage {
    id: root

    readonly property bool forced: true
    readonly property string where: "install:" + (root.looking && root.step === "disk" ? "looking" : root.step)
    // disk, confirm, progress, done or failed
    property string step: "disk"
    property bool looking: false
    property var disks: []
    property var disk: null
    property string error: ""
    property real progress: 0
    property string stage: ""

    morphs: false
    enterSlide: false
    exitSlide: false
    backLabel: root.step === "disk" || root.step === "confirm" || root.step === "failed" ? qsTr("Back") : ""
    hints: root.step === "progress" ? [] : [{ button: "accept", label: qsTr("Select") }]

    readonly property string diskName: root.disk ? qsTr("%1 (%2)").arg(root.disk.model || root.disk.path).arg(Os.gb(root.disk.sizeGB)) : ""

    Component.onCompleted: root.look()

    function look(): void {
        root.looking = true;
        root.error = "";
        Os.run(["install", "disks"], r => {
            if (!root) // The page has closed meanwhile.
                return;
            root.looking = false;
            root.error = r.ok ? "" : r.error || qsTr("Couldn't look for disks.");
            // (A USB drive last: the device's own disk is the likely one.)
            root.disks = (r.disks ?? []).filter(d => !d.isBootMedium).sort((a, b) => (a.removable ? 1 : 0) - (b.removable ? 1 : 0) || b.sizeGB - a.sizeGB);
            list.index = 0;
        });
    }

    function go(to: string, dir: int): void {
        frame.swap(dir, () => {
            root.step = to;
            // On the warning, the answer picked first is the safe one.
            list.index = 0;
            root.armed = false;
        });
    }

    // The first press on "Erase and install". The second has to be a press of its own: not
    // the button held down, and not in the same moment.
    property bool armed: false
    property real armedAt: 0

    function erase(): void {
        if (root.step !== "confirm" || !root.disk || Input.held)
            return;
        if (!root.armed) {
            root.armed = true;
            root.armedAt = Date.now();
            Sounds.play("warn");
        } else if (Date.now() - root.armedAt > 700) {
            root.install();
        }
    }

    function install(): void {
        root.armed = false;
        root.progress = 0;
        root.stage = qsTr("Getting ready");
        root.error = "";
        const path = root.disk.path;
        root.step = "progress";
        Os.runBusy(["install", "run", path, "--confirm", path], r => {
            root.error = r.ok ? "" : r.error || qsTr("Something went wrong.");
            root.go(r.ok ? "done" : "failed", 1);
            Sounds.play(r.ok ? "open" : "error");
        }, o => {
            root.progress = Math.max(root.progress, o.progress ?? 0);
            root.stage = o.stage || root.stage;
        });
    }

    readonly property var rows: {
        switch (root.step) {
        case "disk":
            if (root.looking)
                return [];
            return root.disks.map(d => ({
                id: d.path,
                disk: d,
                lead: d.removable ? "usb" : "hard_drive",
                label: d.model || d.path,
                sub: [Os.gb(d.sizeGB), d.removable ? qsTr("USB drive") : "", d.path].filter(t => t).join(" · "),
                icon: "chevron_right"
            })).concat(root.disks.length ? [] : [{ id: "again", lead: "refresh", label: qsTr("Look again") }, { id: "back", lead: "arrow_back", label: qsTr("Go back") }]);
        case "confirm":
            return [
                { id: "back", lead: "arrow_back", label: qsTr("No, go back") },
                { id: "erase", lead: "delete_forever", label: root.armed ? qsTr("Press again to erase everything") : qsTr("Erase and install"), danger: true }
            ];
        case "done":
            return [{ id: "restart", lead: "restart_alt", label: qsTr("Restart now") }];
        case "failed":
            return [{ id: "disks", lead: "refresh", label: qsTr("Try again") }, { id: "close", lead: "close", label: qsTr("Stop installing") }];
        }
        return [];
    }

    readonly property var words: ({
            disk: root.looking ? { icon: "hard_drive", title: qsTr("Looking for disks…"), text: "" } : root.disks.length ? {
                icon: "hard_drive",
                title: qsTr("Where should it go?"),
                text: qsTr("Pick the disk to install on. It will be erased.")
            } : {
                icon: "hard_drive",
                title: qsTr("No disk found"),
                text: root.error || qsTr("There's no disk to install on besides the USB stick. Check that it's connected and turned on in the BIOS, then look again.")
            },
            confirm: {
                icon: "warning",
                title: qsTr("Erase this disk?"),
                text: qsTr("Everything on %1 will be erased: files, photos, and any other system on it. This can't be undone.").arg(root.diskName)
            },
            progress: { icon: "download", title: qsTr("Installing"), text: qsTr("This takes a few minutes. Keep it plugged in and leave the USB stick where it is.") },
            done: { icon: "check_circle", title: qsTr("It's installed"), text: qsTr("Restart now, and take the USB stick out when the screen goes dark.") },
            failed: { icon: "error", title: qsTr("It didn't install"), text: root.error + "\n\n" + qsTr("%1 may already be erased, so it might not start until the install works.").arg(root.diskName) }
        })
    readonly property var word: words[step]

    function run(r: var): void {
        if (r.disk) {
            root.disk = r.disk;
            root.go("confirm", 1);
        } else if (r.id === "again") {
            root.look();
        } else if (r.id === "erase") {
            root.erase();
        } else if (r.id === "back") {
            root.goBack();
        } else if (r.id === "restart") {
            Power.restart();
        } else if (r.id === "disks") {
            root.look();
            root.go("disk", -1);
        } else if (r.id === "close") {
            root.closed();
        }
    }

    function goBack(): void {
        if (root.step === "confirm" || root.step === "failed")
            root.go("disk", -1);
        else if (root.step === "disk")
            root.closed();
    }

    function nav(a: string): bool {
        if (frame.swapping || root.step === "progress")
            return true;
        if (a === "back")
            root.goBack();
        else
            list.nav(a);
        return true;
    }

    SetupFrame {
        id: frame

        icon: root.word.icon
        title: root.word.title
        text: root.word.text
        wrong: root.step === "confirm" || root.step === "failed" || root.step === "disk" && !root.looking && root.disks.length === 0

        OsList {
            id: list

            y: (parent.height - height) / 2
            width: parent.width
            height: Math.min(implicitHeight, parent.height)
            visible: root.step !== "progress"
            rowHeight: 96
            base: frame.base
            rows: root.rows
            // Moving off "Erase and install" takes the first press back.
            onIndexChanged: root.armed = false
            onPicked: r => root.run(r)
        }

        ProgressLine {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            visible: root.step === "progress"
            value: root.progress
            label: root.stage
        }
    }
}
