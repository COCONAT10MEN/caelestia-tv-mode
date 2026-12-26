pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Caelestia TV OS: TV mode as the whole system (TV_OS=1, set by the OS's session).
// Talks to `caelestia-tv-system`, which prints one JSON object per line and ends with
// { done: true, ok, error, ... }. On a normal desktop `enabled` is false and nothing here runs.
Singleton {
    id: root

    readonly property bool enabled: Quickshell.env("TV_OS") === "1"
    readonly property string helper: Quickshell.env("TV_SYSTEM_HELPER") || "caelestia-tv-system"

    // The last `info` answer: os, version, snapshot, live, installed, hostname, setupDone, cpu, gpu, ram.
    property var info: ({})
    property bool infoLoaded: false
    readonly property bool live: info.live ?? false
    readonly property bool needsSetup: enabled && infoLoaded && !(info.setupDone ?? true)
    // Installing the system or an update: nothing may turn the device off or leave.
    property int jobs: 0
    readonly property bool busy: jobs > 0

    /// Run a command. `done(result)` gets the final object (always, also on a crash);
    /// `progress(object)` every line before it. `input` goes to stdin (passwords).
    /// Returns the job; job.cancel() stops it without calling done.
    function run(args: var, done: var, progress: var, input: var): var {
        const job = jobComponent.createObject(root, {
            onDone: done ?? null,
            onProgress: progress ?? null,
            input: input ?? null,
            command: [root.helper].concat(args)
        });
        job.running = true;
        return job;
    }

    /// The same for something that mustn't be interrupted (install, update): `busy` meanwhile.
    function runBusy(args: var, done: var, progress: var): var {
        root.jobs++;
        return root.run(args, r => {
            root.jobs--;
            done?.(r);
        }, progress, null);
    }

    /// First-run setup is finished (or, with "reset", asked for again).
    function setSetup(what: string, done: var): void {
        root.run(["setup", what], r => {
            if (r.ok)
                root.info = Object.assign({}, root.info, { setupDone: what === "done" });
            done?.(r);
        });
    }

    readonly property string tvName: TvConfig.data.tvName || (info.hostname ?? "") || "Caelestia TV"

    /// Name this TV: shown as typed, "Living room" is living-room on the network.
    function nameTv(name: string, done: var): void {
        const host = name.normalize("NFD").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 40) || "caelestia-tv";
        root.run(["hostname", "set", host], r => {
            if (r.ok) {
                TvConfig.data.tvName = name;
                TvConfig.save();
                Link.set("name", name.slice(0, 40));
                root.info = Object.assign({}, root.info, { hostname: host });
            }
            done?.(r);
        });
    }

    readonly property var languages: [{ id: "en_US", label: "English" }, { id: "ar_EG", label: "العربية" }]
    readonly property string language: Qt.locale().name.startsWith("ar") ? "ar_EG" : "en_US"

    /// "500 GB", "1 TB".
    function gb(n: real): string {
        return n >= 1000 ? qsTr("%1 TB").arg(Math.round(n / 100) / 10) : qsTr("%1 GB").arg(Math.round(n));
    }

    function refresh(): void {
        root.run(["info"], r => {
            if (r.ok)
                root.info = r;
            root.infoLoaded = true;
        });
    }

    Component.onCompleted: if (root.enabled) root.refresh()

    Component {
        id: jobComponent

        Process {
            id: job

            property var onDone: null
            property var onProgress: null
            property var input: null
            property var result: null
            property bool cancelled: false
            property bool finished: false

            function finish(): void {
                if (job.finished)
                    return;
                job.finished = true;
                if (!job.cancelled && job.onDone)
                    job.onDone(job.result ?? { done: true, ok: false, error: qsTr("That didn't work. Try again.") });
                job.destroy();
            }

            function cancel(): void {
                job.cancelled = true;
                job.running = false;
            }

            stdinEnabled: input !== null
            onStarted: {
                if (job.input !== null) {
                    job.write(job.input + "\n");
                    job.stdinEnabled = false;
                }
            }
            stdout: SplitParser {
                onRead: line => {
                    let o = null;
                    try {
                        o = JSON.parse(line);
                    } catch (e) {
                        return;
                    }
                    if (o.done)
                        job.result = o;
                    else if (job.onProgress && !job.cancelled)
                        job.onProgress(o);
                }
            }
            onExited: job.finish()
            // (A helper that isn't there never starts, so it never exits either.)
            onRunningChanged: if (!job.running) Qt.callLater(job.finish)
        }
    }
}
