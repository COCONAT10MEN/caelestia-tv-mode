import QtQuick
import qs.services
import qs.components

// A short list that opens out of its button (ButtonMenuPage): a language, Edit's
// choices ... items: [{ id, icon, label, sub, on (the current choice), danger,
// confirm (asks "press again" with this text first) }]. choose(id) is called with the
// pick; the menu then closes.
ButtonMenuPage {
    id: root

    property string title: ""
    property var items: []
    property var choose: null
    property int index: Math.max(0, items.findIndex(i => i.on))
    // A row waiting for its second press.
    property string armed: ""

    readonly property real pad: 16
    readonly property real pitch: 72
    readonly property real titleH: root.title ? 52 : 0
    readonly property real tipsH: 52
    readonly property int fit: Math.max(1, Math.floor((root.room - 2 * root.pad - root.titleH - root.tipsH) / root.pitch))
    readonly property int rowsShown: Math.min(root.items.length, root.fit)
    property int first: Math.max(0, Math.min(root.index - Math.floor((root.rowsShown - 1) / 2), root.items.length - root.rowsShown))
    onIndexChanged: root.first = Math.max(Math.min(root.first, root.index), root.index - root.rowsShown + 1)

    endW: Math.max(root.src.width + 40, 480)
    endH: 2 * root.pad + root.titleH + root.rowsShown * root.pitch + root.tipsH
    wantH: 2 * root.pad + root.titleH + root.items.length * root.pitch + root.tipsH

    function pick(i: int): void {
        const it = root.items[i];
        if (!it || it.off)
            return;
        if (it.confirm && root.armed !== it.id) {
            root.armed = it.id;
            return;
        }
        root.closed();
        root.choose?.(it.id);
    }

    function nav(a: string): bool {
        switch (a) {
        case "up":
            root.armed = "";
            root.index = Math.max(0, root.index - 1);
            return true;
        case "down":
            root.armed = "";
            root.index = Math.min(root.items.length - 1, root.index + 1);
            return true;
        case "accept":
            root.pick(root.index);
            return true;
        case "back":
            root.closed();
            return true;
        }
        return true;
    }

    Item {
        anchors.fill: parent
        anchors.margins: root.pad

        TText {
            x: 14
            width: parent.width - 28
            height: root.titleH
            visible: root.title !== ""
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: root.title
            font.pixelSize: 16
            font.weight: 700
            font.letterSpacing: 0.6
            color: Qt.alpha(root.ink, 0.6)
        }

        ListView {
            id: list

            y: root.titleH
            width: parent.width
            height: root.rowsShown * root.pitch
            clip: true
            interactive: false
            spacing: 6
            model: root.items.length
            // Room inside the clip for the focus ring round the first and last rows.
            topMargin: 4
            bottomMargin: 4
            leftMargin: 4
            rightMargin: 4
            contentX: -leftMargin
            contentY: root.first * root.pitch - topMargin

            Behavior on contentY {
                Anim {
                    type: Anim.FastSpatial
                }
            }

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => root.nav(event.angleDelta.y > 0 ? "up" : "down")
            }

            delegate: Rectangle {
                id: row

                required property int index
                readonly property var d: root.items[index] ?? ({})
                readonly property bool focused: root.index === index
                readonly property bool armed: root.armed === d.id
                readonly property color tone: d.danger ? Colours.palette.m3error : root.ink

                width: list.width - list.leftMargin - list.rightMargin
                height: root.pitch - 6
                radius: 22
                color: row.armed ? Qt.alpha(Colours.palette.m3error, 0.18) : row.focused ? Qt.alpha(root.ink, 0.12) : "transparent"
                opacity: (d.off ? 0.45 : 1) * Math.max(0, Math.min(1, (root.shown - 0.5 - Math.max(0, Math.min(row.index - root.first, 5)) * 0.04) / 0.3))

                Behavior on color {
                    CAnim {}
                }

                FocusRing {
                    anchors.fill: parent
                    radius: parent.radius
                    shown: row.focused
                }

                Symbol {
                    id: icon

                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.d.on ? "check_circle" : row.d.icon ?? ""
                    size: 26
                    fill: row.d.on ? 1 : 0
                    color: row.d.on ? Colours.palette.m3primary : Qt.alpha(row.tone, row.d.danger ? 1 : 0.75)
                }

                Column {
                    anchors.left: icon.right
                    anchors.leftMargin: 16
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    TText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: row.armed ? row.d.confirm : row.d.label ?? ""
                        font.pixelSize: 20
                        font.weight: 600
                        color: row.tone
                    }

                    TText {
                        width: parent.width
                        visible: text !== ""
                        elide: Text.ElideRight
                        text: row.armed ? "" : row.d.sub ?? ""
                        font.pixelSize: 15
                        color: Qt.alpha(root.ink, 0.62)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: row.d.off ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onEntered: if (TvConfig.data.hoverFocus) root.index = row.index
                    onClicked: {
                        root.index = row.index;
                        root.pick(row.index);
                    }
                }
            }
        }

        Hints {
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.bottom: parent.bottom
            height: root.tipsH
            showHome: false
            hints: [{ button: "accept", label: root.armed ? qsTr("Confirm") : qsTr("Choose") }, { button: "back", label: qsTr("Cancel") }]
        }
    }
}
