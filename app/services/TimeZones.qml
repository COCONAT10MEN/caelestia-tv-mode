pragma Singleton

import QtQuick
import Quickshell

// Time zone names as people say them.
Singleton {
    id: root

    readonly property var regions: ({ Africa: qsTr("Africa"), America: qsTr("Americas"), Antarctica: qsTr("Antarctica"), Asia: qsTr("Asia"), Atlantic: qsTr("Atlantic"), Australia: qsTr("Australia"), Europe: qsTr("Europe"), Indian: qsTr("Indian Ocean"), Pacific: qsTr("Pacific"), Other: qsTr("Other") })

    function regionOf(z: string): string {
        const r = z.split("/")[0];
        return z.includes("/") && root.regions[r] ? r : "Other";
    }

    /// "Africa/Cairo" is "Cairo", "America/Argentina/Buenos_Aires" is "Buenos Aires, Argentina".
    function city(z: string): string {
        const p = z.split("/");
        return (p.length > 1 ? p.slice(1) : p).map(x => x.replace(/_/g, " ")).reverse().join(", ");
    }
}
