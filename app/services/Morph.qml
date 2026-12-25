pragma Singleton

import QtQuick
import Quickshell

// Where things morph from: the focus ring that is showing right now (a tile, a button,
// an avatar). Pages and pop-ups that open from it grow out of that exact shape, and
// shrink back into it when they close.
Singleton {
    id: root

    property Item ring: null

    // A profile picture flies from `src` to `dst` (null: the navigation bar's spot).
    signal profileFlight(var src, var dst, var profile)
    // True while that picture is in the air (the bar hides its own copy meanwhile).
    property bool profileFlying: false
    // Coming back out to the tabs from a full page: they settle in from a little closer.
    signal arrive
    // One clock for "a profile was picked": its picture's flight, the bar rising in, and
    // the tabs settling, so it reads as one motion.
    readonly property int arriveMs: 720
    readonly property var arriveCurve: [0.2, 0, 0, 1, 1, 1]
    // Your picture's menu grows out of the navigation bar: how far the bar's pill reaches
    // away from the screen's edge for it, and how long it is along the bar meanwhile.
    property real menuExtent: 0
    property real menuLength: 0

    // Every ring showing, the latest last: a page closing hands back to the one under it.
    property var rings: []

    function track(r: Item): void {
        root.rings = root.rings.filter(x => x && x !== r).concat([r]);
        root.ring = r;
    }

    function release(r: Item): void {
        root.rings = root.rings.filter(x => x && x !== r);
        root.ring = root.rings[root.rings.length - 1] ?? null;
    }

    // Named places things morph to (the navigation bar's profile picture ...).
    property var marks: ({})

    function mark(name: string, item: Item): void {
        const m = Object.assign({}, root.marks);
        m[name] = item;
        root.marks = m;
    }

    function rectOf(name: string, target: Item): var {
        const it = root.marks[name];
        // (Asked while the bar is hidden under a page too: it is where it will be.)
        if (!it || !target)
            return null;
        const p = it.mapToItem(target, 0, 0, it.width, it.height);
        return { x: p.x, y: p.y, width: p.width, height: p.height, radius: Math.min(p.width, p.height) / 2 };
    }

    // The focused item itself (what the focus ring is drawn around).
    function item(): Item {
        return root.ring?.parent ?? null;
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
