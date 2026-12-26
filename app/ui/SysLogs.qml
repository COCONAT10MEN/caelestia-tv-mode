import QtQuick
import qs.services

// The last lines of the system's log, newest at the bottom.
LinkPanel {
    id: root

    readonly property string where: "system:logs"
    property var lines: []

    title: qsTr("System log")
    hints: [{ button: "up", label: qsTr("Older") }, { button: "down", label: qsTr("Newer") }, { button: "back", label: qsTr("Close") }]

    Component.onCompleted: Os.run(["logs"], r => {
        if (!root) // The page has closed meanwhile.
            return;
        const l = r.lines ?? r.logs ?? r.text ?? r.error ?? "";
        root.lines = Array.isArray(l) ? l : String(l).split("\n");
        Qt.callLater(view.positionViewAtEnd);
    })

    function scroll(by: real): void {
        view.contentY = Math.max(view.originY, Math.min(view.originY + Math.max(0, view.contentHeight - view.height), view.contentY + by));
    }

    function nav(a: string): bool {
        switch (a) {
        case "up":
        case "down":
            root.scroll(a === "down" ? 120 : -120);
            return true;
        case "prevPage":
        case "nextPage":
        case "left":
        case "right":
            root.scroll((a === "nextPage" || a === "right" ? 1 : -1) * view.height * 0.9);
            return true;
        case "back":
            return false;
        }
        return true;
    }

    ListView {
        id: view

        x: 68
        y: 130
        width: root.panelWidth - 136
        height: root.panelHeight - y - 40
        clip: true
        interactive: false
        model: root.lines

        delegate: TText {
            required property string modelData

            width: view.width
            text: modelData
            wrapMode: Text.WrapAnywhere
            elide: Text.ElideNone
            font.family: "monospace"
            font.pixelSize: 15
            bottomPadding: 4
            color: Qt.alpha(Colours.palette.m3onSurface, 0.85)
        }
    }
}
