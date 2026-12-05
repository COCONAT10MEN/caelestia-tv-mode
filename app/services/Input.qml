pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// One stream of navigation actions for the whole UI, from the controller (through
// helpers/gamepad.py, SDL3) and the keyboard alike:
//   up down left right accept back options details x view prevTab nextTab prevPage nextPage
// plus homeTap / homeHold. The UI routes each action to whatever has focus.
Singleton {
    id: root

    signal action(string name, bool repeat)

    // Controller state, for the top bar and the button hints.
    property int pads: 0
    property string padName: ""
    property string padType: ""      // xbox, ps, switch, standard, or "" with none
    property int battery: -1
    property bool charging: false
    property bool homeDown: false
    // Last input came from the controller (button glyphs) or the keyboard / mouse.
    property bool usingPad: false

    // Glyph for a button in the current controller's style.
    function glyph(button: string): string {
        const ps = root.padType === "ps";
        const sw = root.padType === "switch";
        switch (button) {
        case "accept": return ps ? "✕" : sw ? "B" : "A";
        case "back": return ps ? "○" : sw ? "A" : "B";
        case "x": return ps ? "□" : sw ? "Y" : "X";
        case "details": return ps ? "△" : sw ? "X" : "Y";
        case "options": return "≡";
        case "left": return "◀";
        case "right": return "▶";
        default: return button;
        }
    }

    function send(name: string, repeat: bool): void {
        root.action(name, repeat ?? false);
    }

    readonly property string helper: (Quickshell.env("TV_PLUGIN_DIR") || "") + "/helpers/gamepad.py"

    Process {
        id: pad

        running: Quickshell.env("TV_PLUGIN_DIR") !== ""
        command: ["python3", "-I", root.helper]
        stdout: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                switch (m.e) {
                case "nav":
                    root.usingPad = true;
                    root.action(m.k, !!m.repeat);
                    break;
                case "btn":
                    root.usingPad = true;
                    root.action(m.k, false);
                    break;
                case "home":
                    root.usingPad = true;
                    if (m.k === "down")
                        root.homeDown = true;
                    else if (m.k === "up")
                        root.homeDown = false;
                    else
                        root.action(m.k === "hold" ? "homeHold" : "homeTap", false);
                    break;
                case "pads":
                    root.pads = m.count;
                    root.padName = m.name || "";
                    root.padType = m.count > 0 ? (m.type || "standard") : "";
                    root.battery = m.battery ?? -1;
                    root.charging = !!m.charging;
                    break;
                case "error":
                    console.warn("[tv] controller:", m.msg);
                    break;
                }
            }
        }
        // Restart the reader if it ever dies.
        onExited: restart.start()
    }

    Timer {
        id: restart

        interval: 3000
        onTriggered: pad.running = true
    }
}
