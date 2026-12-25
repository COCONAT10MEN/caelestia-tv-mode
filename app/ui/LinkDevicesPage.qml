import QtQuick
import qs.services
import qs.components

// The phones, browsers and other PCs connected to this one: which are home, which share
// their videos, and removing one (A, twice).
LinkPanel {
    id: root

    signal connect

    property int index: 0
    // The device whose removal needs a second press.
    property string confirm: ""
    onConfirmChanged: if (root.confirm !== "") Sounds.play("warn")

    // Home ones first, then by name.
    readonly property var rows: [{ id: "" }].concat(Link.devices.slice().sort((a, b) => (b.home ? 1 : 0) - (a.home ? 1 : 0) || (a.name ?? "").localeCompare(b.name ?? "")))
    readonly property var current: root.rows[root.index] ?? null

    // One that comes home moves up the list: the focus goes along with it.
    property string focusId: ""
    onIndexChanged: root.focusId = root.rows[root.index]?.id ?? ""
    onRowsChanged: {
        const i = root.rows.findIndex(r => r.id === root.focusId);
        root.index = i >= 0 ? i : Math.min(root.index, root.rows.length - 1);
    }

    title: qsTr("Devices")
    hints: [
        { button: "accept", label: root.index === 0 ? qsTr("Connect") : qsTr("Remove") },
        { button: "back", label: qsTr("Close") }
    ]

    function sub(d: var): string {
        if (root.confirm === d.id)
            return qsTr("Press again to remove it. It has to be connected again to come back.");
        const seen = d.seen > 0 ? new Date(d.seen > 1e12 ? d.seen : d.seen * 1000) : null;
        const today = seen && seen.toDateString() === new Date().toDateString();
        return [d.home ? qsTr("At home") : seen ? qsTr("Away · last seen %1").arg(Qt.formatDateTime(seen, today ? "hh:mm" : "d MMM, hh:mm")) : qsTr("Away"), d.shares ? qsTr("Shares its videos") : qsTr("Doesn't share its videos")].join(" · ");
    }

    function run(i: int): void {
        const d = root.rows[i];
        root.index = i;
        if (!d?.id) {
            root.connect();
        } else if (root.confirm === d.id) {
            root.confirm = "";
            Link.send({ t: "forget", id: d.id });
        } else {
            root.confirm = d.id;
        }
    }

    function nav(a: string): bool {
        switch (a) {
        case "up":
        case "down":
            root.confirm = "";
            root.index = Math.max(0, Math.min(root.rows.length - 1, root.index + (a === "down" ? 1 : -1)));
            return true;
        case "accept":
            root.run(root.index);
            return true;
        case "back":
            return false;
        }
        return true;
    }

    ScrollFade {
        view: list
        base: root.base
        atTop: true
    }

    ScrollFade {
        view: list
        base: root.base
    }

    ListView {
        id: list

        x: 56
        y: 128
        width: root.panelWidth - 112
        height: root.panelHeight - y - 24
        clip: true
        interactive: false
        topMargin: 12
        bottomMargin: 40
        // (A count: a change updates the rows in place.)
        model: root.rows.length
        currentIndex: root.index
        highlight: Item {}
        highlightFollowsCurrentItem: true
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: 100
        preferredHighlightEnd: height - 120
        highlightMoveDuration: 280

        delegate: Item {
            id: row

            required property int index
            readonly property var d: root.rows[index] ?? ({})
            readonly property bool on: root.index === index
            readonly property bool add: !row.d.id

            width: list.width
            height: 90

            Rectangle {
                anchors.fill: parent
                anchors.margins: 4
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                radius: 24
                color: row.on ? Qt.alpha(Colours.palette.m3primary, 0.16) : Qt.alpha(Colours.palette.m3surfaceContainerHighest, 0.45)

                Behavior on color {
                    CAnim {}
                }

                FocusRing {
                    anchors.fill: parent
                    radius: 28
                    shown: row.on
                }

                Symbol {
                    x: 26
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.add ? "add_to_home_screen" : Link.icon(row.d.kind)
                    size: 32
                    fill: row.d.home ? 1 : 0
                    color: Colours.palette.m3primary
                    opacity: row.add || row.d.home ? 1 : 0.5
                }

                Column {
                    x: 80
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 90
                    spacing: 3

                    TText {
                        width: parent.width
                        text: row.add ? qsTr("Connect a phone") : row.d.name ?? ""
                        font.pixelSize: 21
                        font.weight: 500
                    }

                    TText {
                        width: parent.width
                        text: row.add ? qsTr("Or a tablet, or another computer") : root.sub(row.d)
                        font.pixelSize: 16
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.62)
                    }
                }

                Symbol {
                    anchors.right: parent.right
                    anchors.rightMargin: 26
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.add ? "qr_code_2" : "delete"
                    size: 28
                    color: !row.add && root.confirm === row.d.id ? Colours.palette.m3error : Colours.palette.m3onSurface
                    opacity: row.on ? 1 : 0.5
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: if (TvConfig.data.hoverFocus) root.index = row.index
                    onClicked: root.run(row.index)
                }
            }
        }
    }
}
