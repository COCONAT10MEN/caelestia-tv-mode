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
            onExited: {
                if (!job.cancelled && job.onDone)
                    job.onDone(job.result ?? { done: true, ok: false, error: qsTr("That didn't work. Try again.") });
                job.destroy();
            }
        }
    }
}
