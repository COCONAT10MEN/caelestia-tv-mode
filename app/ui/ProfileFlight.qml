import QtQuick
import qs.services

// A profile picture flying between the navigation bar and "Who's watching?": up into
// its place in the picker when it opens from the bar, and down into the bar when one is
// picked or the picker is closed. Drawn above the pages.
Item {
    id: root

    property var profile: null
    property var a: ({ x: 0, y: 0, width: 1, height: 1 })
    property var b: ({ x: 0, y: 0, width: 1, height: 1 })
    property real t: 0
    // Landing on the bar: its spot is followed live, since the bar rises in meanwhile.
    property bool toBar: false
    readonly property bool flying: flight.running

    onTChanged: if (root.toBar) {
        const r = Morph.rectOf("navProfile", root);
        if (r)
            root.b = r;
    }

    onFlyingChanged: Morph.profileFlying = flying

    function lerp(p: real, q: real, k: real): real {
        return p + (q - p) * k;
    }

    Connections {
        target: Morph

        function onProfileFlight(src: var, dst: var, profile: var): void {
            const to = dst ?? Morph.rectOf("navProfile", root);
            if (!src || !to)
                return;
            root.profile = profile;
            root.toBar = !dst;
            root.a = src;
            root.b = to;
            flight.restart();
        }
    }

    Item {
        id: pic

        // Arcs a little on the way, like it is being carried.
        readonly property real lift: Math.sin(root.t * Math.PI) * 50

        // Drawn once at the larger end's size and scaled, so the picture isn't
        // reloaded at every size on the way (it would flash its initial meanwhile).
        readonly property real big: Math.max(root.a.width, root.b.width)
        readonly property real w: root.lerp(root.a.width, root.b.width, root.t)

        visible: flight.running
        x: root.lerp(root.a.x, root.b.x, root.t)
        y: root.lerp(root.a.y, root.b.y, root.t) - lift
        width: big
        height: big
        scale: w / Math.max(1, big)
        transformOrigin: Item.TopLeft

        ProfileAvatar {
            anchors.fill: parent
            profile: root.profile
            size: pic.big
            instant: true
        }
    }

    NumberAnimation {
        id: flight

        target: root
        property: "t"
        from: 0
        to: 1
        // The bar and the tabs arrive on this same clock and curve.
        duration: Morph.arriveMs
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Morph.arriveCurve
    }
}
