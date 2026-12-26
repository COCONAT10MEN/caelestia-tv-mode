import QtQuick
import qs.services

// The screen's resolution. A new one goes back by itself after 15 seconds unless it's kept,
// so one the TV can't show never leaves you with a black screen.
SysPage {
    id: root

    property var outputs: []
    property var before: null

    name: "screen"
    title: qsTr("Screen")
    status: qsTr("Pick a resolution. It goes back by itself if the screen can't show it")

    Component.onCompleted: root.read()

    function read(): void {
        root.call(["display", "list"], r => {
            root.outputs = (r.outputs ?? []).filter(o => o.connected !== false);
            for (const row of root.rows)
                if (row.icon === "check") {
                    root.list.focusRow(row.id);
                    break;
                }
        });
    }

    function modeText(m: var): string {
        return `${m.w}x${m.h}@${m.hz}`;
    }

    rows: {
        const r = [];
        for (const o of root.outputs) {
            const seen = new Set();
            for (const m of (o.modes ?? []).slice().sort((a, b) => b.w * b.h - a.w * a.h || b.hz - a.hz)) {
                const id = o.name + ":" + root.modeText(m);
                if (seen.has(id))
                    continue;
                seen.add(id);
                const now = o.current && o.current.w === m.w && o.current.h === m.h && Math.abs(o.current.hz - m.hz) < 0.01;
                r.push({ id: id, output: o, mode: m, lead: "monitor", leadFill: !!now, label: qsTr("%1 × %2").arg(m.w).arg(m.h), sub: root.outputs.length > 1 ? o.name : "", value: qsTr("%1 Hz").arg(Math.round(m.hz * 100) / 100), icon: now ? "check" : "" });
            }
        }
        return r;
    }

    onPicked: r => {
        if (r.icon === "check" || root.before)
            return;
        const old = r.output.current;
        root.call(["display", "set", r.output.name, root.modeText(r.mode)], () => {
            root.before = { output: r.output.name, mode: old };
            root.sheet.timedId = "back";
            root.sheet.seconds = 15;
            // (The safe answer has the focus: a blind press on a black screen goes back.)
            root.sheet.ask({
                icon: "monitor",
                title: qsTr("Keep this resolution?"),
                text: qsTr("%1 × %2. It goes back by itself in a few seconds.").arg(r.mode.w).arg(r.mode.h),
                index: 1,
                buttons: [{ id: "keep", label: qsTr("Keep it") }, { id: "back", label: qsTr("Change back") }]
            });
            countdown.restart();
        });
    }

    function goBack(): void {
        const b = root.before;
        countdown.stop();
        root.before = null;
        if (b?.mode)
            Os.run(["display", "set", b.output, root.modeText(b.mode)], r => {
                if (!root) // The page has closed meanwhile.
                    return;
                if (!r.ok)
                    root.say(r.error, true);
                root.read();
            });
    }

    // (Closed some other way meanwhile: back all the same.)
    onDismissing: if (root.before) root.goBack()

    Timer {
        id: countdown

        interval: 1000
        repeat: true
        onTriggered: if (--root.sheet.seconds <= 0) root.sheet.answer("back")
    }

    Connections {
        target: root.sheet

        function onAnswered(id: string): void {
            if (id === "keep") {
                countdown.stop();
                root.before = null;
                root.read();
            } else {
                root.goBack();
            }
        }
    }
}
