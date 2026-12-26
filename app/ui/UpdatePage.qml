import QtQuick
import qs.services

// The update being installed (Updates.apply started it), then a restart, or what went wrong.
// It can't be left while it runs.
TvPage {
    id: root

    readonly property bool forced: true
    readonly property string step: Updates.applying ? "progress" : Updates.needsRestart ? "done" : Updates.applyError !== "" ? "failed" : "finished"
    readonly property string where: "update:" + root.step

    morphs: false
    enterSlide: false
    exitSlide: false
    backLabel: ""
    hints: root.step === "progress" ? [] : [{ button: "accept", label: qsTr("Select") }]

    onStepChanged: {
        list.index = 0;
        Sounds.play(root.step === "failed" ? "error" : "open");
    }

    readonly property var words: ({
            progress: { icon: "system_update_alt", title: qsTr("Updating"), text: qsTr("Keep it plugged in. A copy of the version you have now is kept, in case the new one doesn't start.") },
            done: { icon: "check_circle", title: qsTr("The update is in"), text: qsTr("Restart to start using it.") },
            finished: { icon: "check_circle", title: qsTr("The update is in"), text: "" },
            failed: { icon: "error", title: qsTr("The update didn't finish"), text: Updates.applyError + "\n\n" + qsTr("You can go on using this TV and try again later.") }
        })

    readonly property var rows: ({
            progress: [],
            done: [{ id: "restart", lead: "restart_alt", label: qsTr("Restart now") }, { id: "close", lead: "schedule", label: qsTr("Later"), sub: qsTr("It starts with the new version next time") }],
            finished: [{ id: "close", lead: "check", label: qsTr("Close") }],
            failed: [{ id: "again", lead: "refresh", label: qsTr("Try again") }, { id: "close", lead: "close", label: qsTr("Close") }]
        })

    function nav(a: string): bool {
        if (root.step === "progress")
            return true;
        return a === "back" ? false : (list.nav(a), true);
    }

    SetupFrame {
        id: frame

        icon: root.words[root.step].icon
        title: root.words[root.step].title
        text: root.words[root.step].text
        wrong: root.step === "failed"

        OsList {
            id: list

            y: (parent.height - height) / 2
            width: parent.width
            height: Math.min(implicitHeight, parent.height)
            visible: root.step !== "progress"
            rowHeight: 96
            base: frame.base
            rows: root.rows[root.step]
            onPicked: r => {
                if (r.id === "restart")
                    Power.restart();
                else if (r.id === "again")
                    Updates.apply();
                else
                    root.closed();
            }
        }

        ProgressLine {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            visible: root.step === "progress"
            value: Updates.progress
            label: Updates.stage
        }
    }
}
