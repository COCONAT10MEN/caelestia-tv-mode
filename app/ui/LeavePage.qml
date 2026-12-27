import QtQuick
import qs.services

// Leaving TV mode while something of its own is downloading (Steam's games carry on by
// themselves): keep downloading in the background (TV mode hides, the desktop works as
// usual, and it closes itself when they're done), stay, or stop them and leave.
AskPage {
    id: root

    readonly property bool isLeave: true
    readonly property int count: Downloads.own.filter(o => o.state !== "failed").length

    title: qsTr("Downloads are still going")
    text: qsTr("Leaving stops them. Or keep them going: TV mode hides, the desktop works as usual, and it closes by itself when they're done. Steam's downloads carry on either way.")
    rows: [
        { id: "background", icon: "download", label: qsTr("Keep downloading in the background"), sub: "" },
        { id: "stay", icon: "tv", label: qsTr("Stay in TV mode"), sub: "" },
        { id: "stop", icon: "stop_circle", label: qsTr("Stop downloads and leave"), sub: root.count === 1 ? qsTr("1 download") : qsTr("%1 downloads").arg(root.count) }
    ]
    backHint: qsTr("Stay")

    onPicked: id => {
        root.closed();
        if (id === "background")
            TvState.toBackground();
        else if (id === "stop")
            TvState.exit(true);
    }
    // They finished while it asked: nothing left to ask about.
    onCountChanged: if (root.count === 0) root.picked("stop")
}
