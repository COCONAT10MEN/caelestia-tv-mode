import QtQuick
import qs.services

// A question over whatever is on screen (an update is ready, the last one was put back):
// AskSheet as a page of its own. `answer(id)` gets the button's id, "" for Back.
TvPage {
    id: root

    readonly property bool overlay: true
    readonly property bool isChoice: true
    property var question: ({})
    property var answer: null
    property string name: "ask"
    readonly property string where: name

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 260
    hints: []

    Component.onCompleted: sheet.ask(root.question)

    function nav(a: string): bool {
        return sheet.nav(a);
    }

    AskSheet {
        id: sheet

        onAnswered: id => {
            root.closed();
            root.answer?.(id);
        }
    }
}
