import QtQuick
import qs.services
import qs.components

// The first time you reach a page that has a look of your choosing (Home, Watch, Music,
// a show), a card asks how you'd like it, with a drawn example of each option. One
// question after another; B keeps what's there and moves on. Everything here is also
// in Settings.
TvPage {
    id: root

    readonly property bool overlay: true
    readonly property bool isChoice: true
    // "home", "watch", "music" or "show".
    property string set: ""
    // Only these questions (by key): the ones added since this part was first asked.
    property var only: null
    property int step: 0
    property int choice: 0
    property real shown: 0

    readonly property var questions: ({
            home: [
                { key: "navPosition", title: qsTr("Where should the bar sit?"), options: [
                        { value: "bottom", label: qsTr("Bottom"), preview: "nav:bottom" },
                        { value: "top", label: qsTr("Top"), preview: "nav:top" },
                        { value: "left", label: qsTr("Left"), preview: "nav:left" },
                        { value: "right", label: qsTr("Right"), preview: "nav:right" }
                    ] },
                { key: "homeCovers", title: qsTr("How should covers look?"), options: [
                        { value: "portrait", label: qsTr("Portrait"), preview: "cover:portrait" },
                        { value: "mixed", label: qsTr("Mixed"), preview: "cover:mixed" },
                        { value: "landscape", label: qsTr("Landscape"), preview: "cover:landscape" }
                    ] },
                { key: "showHints", title: qsTr("Show buttons on the controls?"), options: [
                        { value: true, label: qsTr("Show them"), preview: "hints:on" },
                        { value: false, label: qsTr("Hide them"), preview: "hints:off" }
                    ] },
                { key: "dynamicColour", title: qsTr("Where should colours come from?"), options: [
                        { value: true, label: qsTr("The artwork"), preview: "colour:on" },
                        { value: false, label: Os.enabled ? qsTr("Always the same") : qsTr("Your desktop"), preview: "colour:off" }
                    ] }
            ],
            watch: [
                { key: "watchLayout", title: qsTr("Which layout?"), options: [
                        { value: "home", label: qsTr("Cozy"), preview: "layout:home" },
                        { value: "grid", label: qsTr("Compact"), preview: "layout:grid" }
                    ] },
                { key: "detailsSide", title: qsTr("In grids, details on which side?"), options: [
                        { value: "right", label: qsTr("Right"), preview: "side:right" },
                        { value: "left", label: qsTr("Left"), preview: "side:left" }
                    ] },
                { key: "coverStyle", title: qsTr("How should covers look?"), options: [
                        { value: "portrait", label: qsTr("Portrait"), preview: "cover:portrait" },
                        { value: "mixed", label: qsTr("Mixed"), preview: "cover:mixed" },
                        { value: "landscape", label: qsTr("Landscape"), preview: "cover:landscape" }
                    ] }
            ],
            games: [
                { key: "gamesLayout", title: qsTr("Which layout?"), options: [
                        { value: "home", label: qsTr("Cozy"), preview: "layout:home" },
                        { value: "grid", label: qsTr("Compact"), preview: "layout:grid" }
                    ] },
                { key: "gamesCovers", title: qsTr("How should covers look?"), options: [
                        { value: "portrait", label: qsTr("Portrait"), preview: "cover:portrait" },
                        { value: "mixed", label: qsTr("Mixed"), preview: "cover:mixed" },
                        { value: "landscape", label: qsTr("Landscape"), preview: "cover:landscape" }
                    ] }
            ],
            search: [
                { key: "searchLayout", title: qsTr("Which layout?"), options: [
                        { value: "home", label: qsTr("Cozy"), preview: "layout:home" },
                        { value: "grid", label: qsTr("Compact"), preview: "layout:grid" }
                    ] },
                { key: "searchCovers", title: qsTr("How should covers look?"), options: [
                        { value: "portrait", label: qsTr("Portrait"), preview: "cover:portrait" },
                        { value: "mixed", label: qsTr("Mixed"), preview: "cover:mixed" },
                        { value: "landscape", label: qsTr("Landscape"), preview: "cover:landscape" }
                    ] }
            ],
            show: [
                { key: "seasonLayout", title: qsTr("How should seasons show?"), options: [
                        { value: "tabs", label: qsTr("Tabs"), preview: "seasons:tabs" },
                        { value: "stacked", label: qsTr("One under another"), preview: "seasons:stacked" }
                    ] },
                { key: "seasonPosters", title: qsTr("A poster beside each season?"), options: [
                        { value: true, label: qsTr("With posters"), preview: "posters:on" },
                        { value: false, label: qsTr("Just episodes"), preview: "posters:off" }
                    ] },
                { key: "episodeNames", title: qsTr("Show episode names?"), options: [
                        { value: true, label: qsTr("With names"), preview: "epnames:on" },
                        { value: false, label: qsTr("Numbers only"), preview: "epnames:off" }
                    ] }
            ],
            music: [
                { key: "deckLyrics", title: qsTr("Lyrics over the cover?"), options: [
                        { value: true, label: qsTr("Lyrics"), preview: "lyrics:on" },
                        { value: false, label: qsTr("Just the cover"), preview: "lyrics:off" }
                    ] }
            ]
        })[root.set]?.filter(q => !root.only || root.only.includes(q.key)) ?? []
    readonly property var question: root.questions[root.step] ?? null
    readonly property var options: root.question?.options ?? []

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 240
    hints: []

    // Starts on what's set now.
    function current(): int {
        const v = TvConfig.data[root.question?.key ?? ""];
        return Math.max(0, root.options.findIndex(o => o.value === v));
    }

    Component.onCompleted: {
        root.choice = root.current();
        root.shown = 1;
    }
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 240 : 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    function pick(i: int): void {
        const q = root.question;
        if (q && root.options[i] !== undefined) {
            TvConfig.data[q.key] = root.options[i].value;
            TvConfig.save();
        }
        root.next();
    }

    // Answered or skipped by you: not asked again (closed along with everything else,
    // it will be).
    function finish(): void {
        // The part, and each question in it (so ones added later are still asked).
        const done = (TvConfig.data.asked ?? "").split(",").filter(x => x);
        const add = [root.set].concat(root.questions.map(q => q.key)).filter(k => !done.includes(k));
        if (add.length) {
            TvConfig.data.asked = done.concat(add).join(",");
            TvConfig.save();
        }
        root.closed();
    }

    function next(): void {
        if (root.step >= root.questions.length - 1)
            root.finish();
        else
            swap.restart();
    }

    SequentialAnimation {
        id: swap

        NumberAnimation {
            target: body
            property: "opacity"
            to: 0
            duration: 120
            easing.type: Easing.InQuad
        }
        ScriptAction {
            script: {
                root.step++;
                root.choice = root.current();
            }
        }
        NumberAnimation {
            target: body
            property: "opacity"
            to: 1
            duration: 260
            easing.type: Easing.OutCubic
        }
    }

    function nav(a: string): bool {
        if (swap.running)
            return true;
        switch (a) {
        case "left":
            root.choice = Math.max(0, root.choice - 1);
            return true;
        case "right":
            root.choice = Math.min(root.options.length - 1, root.choice + 1);
            return true;
        case "accept":
            root.pick(root.choice);
            return true;
        case "back":
            // Keep it as it is.
            root.next();
            return true;
        case "up":
        case "down":
            return true;
        }
        return false;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.55 * root.shown)

        MouseArea {
            anchors.fill: parent
            onClicked: root.finish()
        }
    }

    Rectangle {
        id: panel

        anchors.centerIn: parent
        width: Math.max(900, cards.implicitWidth + 112)
        height: body.implicitHeight + 120
        radius: 40
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1))
        opacity: root.shown
        scale: 0.94 + 0.06 * root.shown

        Behavior on width {
            NumberAnimation {
                duration: 320
                easing.type: Easing.OutCubic
            }
        }

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: body

            x: 56
            y: 52
            width: parent.width - 112
            spacing: 34

            TText {
                text: root.question?.title ?? ""
                font.pixelSize: 34
                font.weight: 700
            }

            Row {
                id: cards

                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 24

                Repeater {
                    model: root.options

                    Column {
                        id: card

                        required property var modelData
                        required property int index
                        readonly property bool on: root.choice === index

                        spacing: 16

                        Item {
                            width: preview.width
                            height: preview.height

                            ChoicePreview {
                                id: preview

                                kind: card.modelData.preview
                                scale: card.on ? 1.04 : 1

                                Behavior on scale {
                                    Anim {
                                        type: Anim.FastSpatial
                                    }
                                }
                            }

                            FocusRing {
                                anchors.fill: parent
                                radius: preview.radius + 7
                                gap: 3
                                shown: card.on
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: if (TvConfig.data.hoverFocus) root.choice = card.index
                                onClicked: root.pick(card.index)
                            }
                        }

                        TText {
                            width: preview.width
                            horizontalAlignment: Text.AlignHCenter
                            text: card.modelData.label
                            font.pixelSize: 21
                            font.weight: card.on ? 700 : 500
                            color: card.on ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.7)
                        }
                    }
                }
            }

            // Where you are, and that it can change later.
            Item {
                width: parent.width
                height: 26

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    visible: root.questions.length > 1

                    Repeater {
                        model: root.questions.length

                        Rectangle {
                            required property int index

                            anchors.verticalCenter: parent.verticalCenter
                            width: index === root.step ? 26 : 10
                            height: 10
                            radius: 5
                            color: index === root.step ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.25)

                            Behavior on width {
                                Anim {
                                    type: Anim.FastSpatial
                                }
                            }
                        }
                    }
                }

                TText {
                    x: root.questions.length > 1 ? root.questions.length * 18 + 36 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("You can change this in Settings")
                    font.pixelSize: 17
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.55)
                }

                // The basic buttons.
                Hints {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    showHome: false
                    hints: [
                        { button: "accept", label: qsTr("Choose") },
                        { button: "back", label: root.step < root.questions.length - 1 ? qsTr("Skip") : qsTr("Keep") }
                    ]
                }
            }
        }
    }
}
