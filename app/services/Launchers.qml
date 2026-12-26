pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Whether this device has a game launcher at all (Steam or ATLauncher). On a desktop
// that's taken as given, as always; on Caelestia TV OS it's looked up once at start, and
// until one is found nothing of Steam's is asked for or shown.
Singleton {
    id: root

    property bool present: !Os.enabled
    // Nothing to play: the Games tab says so, and nothing else mentions games.
    readonly property bool none: Os.enabled && !root.present && (TvConfig.data.shortcuts ?? []).length === 0

    Process {
        running: Os.enabled
        command: ["python3", "-I", (Quickshell.env("TV_PLUGIN_DIR") || "") + "/helpers/library.py", "present"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.present = JSON.parse(text).present === true;
                } catch (e) {}
            }
        }
    }
}
