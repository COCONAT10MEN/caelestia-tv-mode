pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// One stream of navigation actions for the whole UI, from the controller (through
// helpers/gamepad.py, SDL3) and the keyboard alike:
//   up down left right accept back options details x view quick prevTab nextTab prevPage nextPage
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
    // What was used last: "pad", "keys" or "mouse". Button hints follow it: controller
    // buttons, or keyboard keys (the mouse also gets clickable hints).
    property string mode: "keys"
    readonly property bool usingPad: mode === "pad"
    property bool touched: false

    // When anything was last pressed or moved (the screensaver waits for this to age).
    property real lastActive: Date.now()

    // The action being handled comes from a button held down (TvRoot): a second press asked
    // for on purpose doesn't count then.
    property bool held: false

    function use(m: string): void {
        root.touched = true;
        root.lastActive = Date.now();
        if (root.mode !== m)
            root.mode = m;
    }

    // The keyboard key for an action (see TvRoot's key map).
    function key(button: string): string {
        switch (button) {
        case "accept": return "Enter";
        case "back": return "Esc";
        case "x": return "X";
        case "details": return "I";
        case "options": return "O";
        case "left": return "←";
        case "right": return "→";
        case "up": return "↑";
        case "down": return "↓";
        case "prevTab": return "⇧Tab";
        case "nextTab": return "Tab";
        case "prevPage": return "PgUp";
        case "nextPage": return "PgDn";
        case "view": return "S";
        case "quick": return "Q";
        case "homeTap": return "Home";
        default: return button;
        }
    }

    // Glyph for a button: the current controller's style, or the keyboard key.
    function glyph(button: string): string {
        if (!root.usingPad)
            return root.key(button);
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
        case "prevTab": return ps ? "L1" : "LB";
        case "nextTab": return ps ? "R1" : "RB";
        case "prevPage": return ps ? "L2" : "LT";
        case "nextPage": return ps ? "R2" : "RT";
        case "search": return ps ? "R3" : "RS";
        // View / Create / Minus.
        case "view":
        case "quick": return sw ? "−" : "⧉";
        default: return button;
        }
    }

    function send(name: string, repeat: bool): void {
        root.action(name, repeat ?? false);
    }

    readonly property string helper: (Quickshell.env("TV_PLUGIN_DIR") || "") + "/helpers/gamepad.py"

    // Vibrate the controller used last: motor strengths 0-65535, for `ms` (Sounds.qml).
    function rumble(low: int, high: int, ms: int): void {
        if (pad.running)
            pad.write(JSON.stringify({ rumble: [low, high, ms] }) + "\n");
    }

    Process {
        id: pad

        running: Quickshell.env("TV_PLUGIN_DIR") !== ""
        command: ["python3", "-I", root.helper]
        stdinEnabled: true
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
                    root.use("pad");
                    root.action(m.k, !!m.repeat);
                    break;
                case "btn":
                    root.use("pad");
                    root.action(m.k, false);
                    break;
                case "home":
                    root.use("pad");
                    if (m.k === "down")
                        root.homeDown = true;
                    else if (m.k === "up")
                        root.homeDown = false;
                    else
                        root.action(m.k === "hold" ? "homeHold" : "homeTap", false);
                    break;
                case "pads":
                    // A controller plugged in (or there at start, before anything
                    // was pressed): its buttons in the hints.
                    if (m.count > root.pads || (!root.touched && m.count > 0))
                        root.mode = "pad";
                    else if (m.count === 0 && root.mode === "pad")
                        root.mode = "keys";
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
