import QtQuick
import qs.services

// A time zone in a few presses: the part of the world first, then the city, with left and
// right (or LT / RT) jumping a letter at a time. Opens on the current one.
Item {
    id: root

    property var zones: []
    property string current: ""
    property bool active: true
    property color base: Colours.palette.m3surfaceContainerLowest
    // "" while picking the part of the world.
    property string region: ""
    readonly property string title: region === "" ? qsTr("Where are you?") : TimeZones.regions[root.region]

    signal picked(string zone)
    // Back from the parts of the world.
    signal gone

    readonly property var rows: {
        if (root.region === "") {
            const seen = new Set(root.zones.map(z => TimeZones.regionOf(z)));
            return Object.keys(TimeZones.regions).filter(r => seen.has(r)).map(r => ({ id: r, lead: "public", label: TimeZones.regions[r], icon: "chevron_right" }));
        }
        return root.zones.filter(z => TimeZones.regionOf(z) === root.region).map(z => ({ id: z, label: TimeZones.city(z), icon: z === root.current ? "check" : "" })).sort((a, b) => a.label.localeCompare(b.label));
    }

    function start(): void {
        root.region = "";
        const at = TimeZones.regionOf(root.current);
        list.index = 0;
        // (UTC, before anything was picked, is nowhere in particular.)
        if (at !== "Other")
            list.focusRow(at);
    }

    // Back: from the cities to the parts of the world; false when already there.
    function back(): bool {
        if (root.region === "")
            return false;
        const r = root.region;
        root.region = "";
        list.focusRow(r);
        return true;
    }

    function jump(dir: int): void {
        const letter = i => root.rows[i]?.label.charAt(0).toUpperCase();
        let i = list.index;
        const from = letter(i);
        while (root.rows[i + dir] && letter(i) === from)
            i += dir;
        // (Backwards: to the first one of that letter.)
        if (dir < 0)
            while (root.rows[i - 1] && letter(i - 1) === letter(i))
                i--;
        list.index = i;
    }

    function nav(a: string): bool {
        if (a === "back")
        {
            if (!root.back())
                root.gone();
            return true;
        }
        if (root.region !== "" && (a === "left" || a === "right" || a === "prevPage" || a === "nextPage")) {
            root.jump(a === "right" || a === "nextPage" ? 1 : -1);
            return true;
        }
        return list.nav(a);
    }

    OsList {
        id: list

        anchors.fill: parent
        rowHeight: 72
        rows: root.rows
        active: root.active
        base: root.base
        onPicked: r => {
            if (root.region === "") {
                root.region = r.id;
                list.index = 0;
                list.focusRow(root.current);
            } else {
                root.picked(r.id);
            }
        }
    }
}
