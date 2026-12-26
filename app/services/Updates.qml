pragma Singleton

import QtQuick
import Quickshell
import qs.services

// Caelestia TV OS updates (TV mode and the system together). Looks for one a while after
// start and every 6 hours, only while nothing is being used, and never installs anything by
// itself: `asking` makes TvRoot ask, and only "Update now" calls apply().
Singleton {
    id: root

    readonly property bool enabled: Os.enabled && Os.infoLoaded && !Os.needsSetup && !Os.live

    // The last `update check` answer: available, current, latest, notes, downloadMB, system.
    property var found: null
    readonly property bool available: (found?.available ?? false) && !root.needsRestart
    property bool checking: false
    property string error: ""
    property real checkedAt: 0

    // Installing: how far, what it's doing, and how it ended.
    property bool applying: false
    property real progress: 0
    property string stage: ""
    property string applyError: ""
    // Installed: it takes a restart.
    property bool needsRestart: false

    // The last update didn't start, and the previous version was put back.
    property bool rolledBack: false
    property string failedVersion: ""

    // Ask now ("There's a new update"): not after "Later" for this version until the next
    // day, nor by itself for one that already failed to start here.
    readonly property bool asking: root.enabled && root.available && !root.applying && !root.snoozed && root.found.latest !== root.failedVersion
    property bool snoozed: false

    readonly property string size: {
        const mb = root.found?.downloadMB ?? 0;
        return mb >= 1000 ? qsTr("%1 GB").arg((mb / 1000).toFixed(1)) : mb > 0 ? qsTr("%1 MB").arg(Math.max(1, Math.round(mb))) : "";
    }

    function checkSnooze(): void {
        const at = TvConfig.data.updateLaterAt;
        root.snoozed = !!root.found?.latest && TvConfig.data.updateLater === root.found.latest && (Date.now() - at < 8 * 3600000 || new Date(at).toDateString() === new Date().toDateString());
    }

    function later(): void {
        TvConfig.data.updateLater = root.found?.latest ?? "";
        TvConfig.data.updateLaterAt = Date.now();
        TvConfig.save();
        root.snoozed = true;
    }

    function check(): void {
        if (root.checking || root.applying || root.needsRestart)
            return;
        root.checking = true;
        root.error = "";
        Os.run(["update", "check"], r => {
            root.checking = false;
            root.checkedAt = Date.now();
            if (r.ok) {
                root.found = r;
                root.checkSnooze();
            } else {
                root.error = r.error || qsTr("Couldn't look for updates");
            }
        });
    }

    function apply(): void {
        if (root.applying || root.needsRestart || !root.available)
            return;
        root.applying = true;
        root.applyError = "";
        root.progress = 0;
        root.stage = qsTr("Getting ready");
        Os.runBusy(["update", "apply"], r => {
            root.applying = false;
            if (r.ok) {
                root.progress = 1;
                root.needsRestart = r.needsRestart ?? true;
                if (!root.needsRestart)
                    root.found = null;
            } else {
                root.applyError = r.error || qsTr("Something went wrong.");
            }
        }, o => {
            root.progress = Math.max(root.progress, o.progress ?? 0);
            root.stage = o.stage || root.stage;
        });
    }

    function acknowledge(): void {
        root.rolledBack = false;
        Os.run(["update", "ack"], null);
    }

    onEnabledChanged: root.start()
    Component.onCompleted: root.start()

    property bool started: false

    function start(): void {
        if (!root.enabled || root.started)
            return;
        root.started = true;
        Os.run(["update", "status"], r => {
            root.failedVersion = r.rolledBack ? (r.from !== r.to ? r.to ?? "" : "") : "";
            root.rolledBack = !!r.rolledBack;
        });
    }

    // Due, and nothing going on: nothing playing, no game, no button pressed just now.
    // (With no network it tries again a little later.)
    Timer {
        property int waited: 0

        running: root.enabled
        repeat: true
        interval: 30000
        onTriggered: {
            waited++;
            root.checkSnooze();
            const every = (root.error ? 0.5 : 6) * 3600000;
            const due = root.checkedAt === 0 ? waited >= 3 : Date.now() - root.checkedAt > every;
            if (due && !Player.running && !Launcher.covering && !TvState.steppedAside && Date.now() - Input.lastActive > 15000)
                root.check();
        }
    }
}
