import QtQuick
import qs.services
import qs.ui

// Watch: being built (next phases).
Item {
    id: root

    property real pixelScale: 1
    property bool active
    readonly property string backdrop: ""
    readonly property var headerItems: Shared.defaultHeader
    readonly property var hints: [{ button: "back", label: qsTr("Back") }]

    function nav(a: string): bool {
        return false;
    }

    TText {
        x: 96
        y: 260
        text: "Watch"
        font.pixelSize: 80
        font.weight: 700
    }
}
