pragma Singleton

import QtQuick
import Quickshell

// The app's one rule for things that don't fit: everything has its usual place, and only
// when it doesn't fit there does it fall back. A menu out of a button opens below it, and
// above it only when below can't take all of it and above can (or has over twice the room).
// (A row with too much in it goes on to a second line: see WatchScreen's top row and the
// action buttons on the show and movie pages.) Everything stays clear of the screen's edges.
Singleton {
    id: root

    readonly property real screenW: 1920
    readonly property real screenH: 1080
    // Kept clear at the screen's top and bottom, and at its sides.
    readonly property real margin: 40
    readonly property real marginX: 48

    // The room below (or above) the button (a rect), past `gap`.
    function room(up: bool, btn: var, gap: real): real {
        return up ? btn.y - gap - root.margin : root.screenH - root.margin - (btn.y + btn.height + gap);
    }

    // Whether an h-tall panel falls back to opening above the button.
    function up(btn: var, h: real, gap: real): bool {
        const below = root.room(false, btn, gap), above = root.room(true, btn, gap);
        return below < h && (above >= h || above > 2 * below);
    }

    // Where its w × h panel's top left goes: centred on the button, kept on screen.
    function at(up: bool, btn: var, w: real, h: real, gap: real): point {
        const x = Math.max(root.marginX, Math.min(root.screenW - root.marginX - w, btn.x + btn.width / 2 - w / 2));
        return Qt.point(x, up ? btn.y - gap - h : btn.y + btn.height + gap);
    }
}
