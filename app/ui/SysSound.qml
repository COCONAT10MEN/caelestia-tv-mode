import QtQuick
import qs.services

// Where the sound comes out.
SysPage {
    id: root

    property var outputs: []
    readonly property var icons: ({ hdmi: "tv", speakers: "speaker", headphones: "headphones", bluetooth: "bluetooth" })
    readonly property var kinds: ({ hdmi: qsTr("Through the HDMI cable"), speakers: qsTr("Built in"), headphones: qsTr("Headphones"), bluetooth: qsTr("Bluetooth") })

    name: "sound"
    title: qsTr("Sound output")
    status: qsTr("Pick where the sound comes out")

    Component.onCompleted: root.read()

    function read(): void {
        root.call(["sound", "outputs"], r => {
            root.outputs = r.outputs ?? [];
            const d = root.outputs.find(o => o.default);
            if (d)
                root.list.focusRow(String(d.id));
            else if (!root.outputs.length)
                root.say(qsTr("No sound output found"), true);
        });
    }

    rows: root.outputs.map(o => ({ id: String(o.id), lead: root.icons[o.kind] ?? "speaker", leadFill: !!o.default, label: o.name, sub: root.kinds[o.kind] ?? "", icon: o.default ? "check" : "" }))

    onPicked: r => root.call(["sound", "set", r.id], () => {
        root.outputs = root.outputs.map(o => Object.assign({}, o, { default: String(o.id) === r.id }));
        // TV mode's own sound goes to the system's output then, not one of its own choosing.
        if (TvConfig.data.audioOutput !== "default") {
            TvConfig.data.audioOutput = "default";
            TvConfig.save();
        }
    })
}
