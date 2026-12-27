import QtQuick
import qs.services
import qs.components

// A question over the page: a title, a few words, and its answers one below the other.
TvPage {
    id: root

    readonly property bool overlay: true
    property string title: ""
    property string text: ""
    // [{ id, icon, label, sub }]
    property var rows: []
    property string backHint: qsTr("Back")
    // While it works on something nothing can be chosen.
    property bool busy: false
    // It has to be answered: Back does nothing.
    property bool forced: false
    signal picked(id: string)
    property int index: 0
    property real shown: 0

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 240
    hints: []

    Component.onCompleted: root.shown = 1
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 240 : 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    function nav(a: string): bool {
        switch (a) {
        case "up":
            root.index = Math.max(0, root.index - 1);
            return true;
        case "down":
            root.index = Math.min(root.rows.length - 1, root.index + 1);
            return true;
        case "accept":
            if (!root.busy)
                root.picked(root.rows[root.index].id);
            return true;
        case "back":
            if (!root.forced)
                root.closed();
            return true;
        case "left":
        case "right":
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 0.55 * root.shown

        MouseArea {
            anchors.fill: parent
            onClicked: if (!root.forced) root.closed()
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: 900
        height: body.implicitHeight + 80
        radius: 36
        clip: true
        scale: 0.92 + 0.08 * root.shown
        opacity: root.shown
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1))

        // Other words or answers while it is open: the card follows smoothly.
        Behavior on height {
            enabled: root.shown === 1

            NumberAnimation {
                duration: 300
                easing.type: Easing.BezierSpline
                easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1]
            }
        }

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: body

            opacity: root.busy ? 0.6 : 1

            Behavior on opacity {
                NumberAnimation {
                    duration: 200
                }
            }
            x: 40
            y: 40
            width: parent.width - 80
            spacing: 18

            TText {
                text: root.title
                font.pixelSize: 30
                font.weight: 700
            }

            TText {
                width: parent.width
                wrapMode: Text.WordWrap
                text: root.text
                font.pixelSize: 20
                color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
            }

            Column {
                width: parent.width
                spacing: 8

                Repeater {
                    model: root.rows

                    Rectangle {
                        id: row

                        required property var modelData
                        required property int index
                        readonly property bool on: root.index === index

                        width: parent.width
                        height: 76
                        radius: 22
                        color: on ? Qt.alpha(Colours.palette.m3primary, 0.16) : "transparent"

                        FocusRing {
                            anchors.fill: parent
                            anchors.margins: 3
                            radius: parent.radius - 3
                            shown: row.on
                        }

                        Symbol {
                            x: 24
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.icon
                            size: 30
                            color: Colours.palette.m3primary
                        }

                        TText {
                            x: 76
                            width: parent.width - x - sub.implicitWidth - 48
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: row.modelData.label
                            font.pixelSize: 23
                            font.weight: row.on ? 700 : 500
                        }

                        TText {
                            id: sub

                            anchors.right: parent.right
                            anchors.rightMargin: 24
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.sub
                            font.pixelSize: 18
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: if (TvConfig.data.hoverFocus) root.index = row.index
                            onClicked: if (!root.busy) root.picked(row.modelData.id)
                        }
                    }
                }
            }

            Hints {
                anchors.right: parent.right
                showHome: false
                hints: [{ button: "accept", label: qsTr("Choose") }].concat(root.backHint ? [{ button: "back", label: root.backHint }] : [])
            }
        }
    }
}
