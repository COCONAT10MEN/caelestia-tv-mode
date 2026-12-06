pragma Singleton

import QtQuick
import Quickshell

// Where things morph from: the focus ring that is showing right now (a tile, a button,
// an avatar). Pages and pop-ups that open from it grow out of that exact shape, and
// shrink back into it when they close.
Singleton {
    id: root

    property Item ring: null

    function track(r: Item): void {
        root.ring = r;
    }

    function release(r: Item): void {
        if (root.ring === r)
            root.ring = null;
    }

    // The focused thing's rect and corner radius in `target`'s coordinates, or null.
    function source(target: Item): var {
        const r = root.ring;
        if (!r || !target || !r.shown || !r.parent)
            return null;
        const inset = 4 + (r.gap ?? 0);
        const p = r.mapToItem(target, inset, inset, Math.max(1, r.width - inset * 2), Math.max(1, r.height - inset * 2));
        if (!(p.width > 0) || !(p.height > 0))
            return null;
        return {
            x: p.x,
            y: p.y,
            width: p.width,
            height: p.height,
            radius: Math.max(0, Math.min(r.radius - inset, p.height / 2))
        };
    }
}
