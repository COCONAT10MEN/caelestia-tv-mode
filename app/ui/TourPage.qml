import QtQuick
import qs.services
import qs.components

// The first time TV mode opens (or from Settings): a walk through the tabs with the
// real thing behind a card, asking how you'd like each part to look as it gets there
// (the same questions as ChoicePopup, which marks them asked). B skips the rest.
TvPage {
    id: root

    readonly property bool overlay: true
    readonly property bool isTour: true
    property int step: 0
    property real shown: 0
    // A question card is up over this: the card steps back meanwhile.
    property bool asking: false

    // Ask the questions of one part (TvRoot opens ChoicePopup, then calls next()).
    signal ask(string set)

    readonly property var steps: [
        { tab: 0, icon: "waving_hand", kicker: qsTr("WELCOME"), title: qsTr("This is TV mode"), text: Launchers.none ? qsTr("Your shows, movies and music, made for the couch and a controller. Let's take a quick look around, and set it up the way you like on the way.") : qsTr("Your games, shows, movies and music, made for the couch and a controller. Let's take a quick look around, and set it up the way you like on the way.") },
        { tab: 0, icon: "home", kicker: qsTr("HOME"), title: qsTr("Pick up where you left off"), text: Launchers.none ? qsTr("What you were watching, the next episode of your shows and what's playing, all on one screen.") : qsTr("What you played last, the next episode of your shows and what's playing, all on one screen."), ask: "home" },
        ...(Launchers.none ? [] : [{ tab: 1, icon: "sports_esports", kicker: qsTr("GAMES"), title: qsTr("Every game in one place"), text: qsTr("Steam, ATLauncher and shortcuts you add yourself. Open one for its details, then play it with whichever Steam account you like."), ask: "games" }]),
        { tab: 2, icon: "smart_display", kicker: qsTr("WATCH"), title: qsTr("Your shows and movies"), text: qsTr("Add a folder in Settings and new videos show up by themselves, with covers, season posters and episode names. Press X here to add one by hand."), ask: "watch" },
        { tab: 2, icon: "view_carousel", kicker: qsTr("SHOWS"), title: qsTr("Seasons and episodes"), text: qsTr("Each show gets its own page with its seasons and how far you got."), ask: "show" },
        { tab: 3, icon: "music_note", kicker: qsTr("MUSIC"), title: qsTr("Your music, with lyrics"), text: qsTr("Everything in your Music folder, by album and artist, with synced lyrics when they can be found."), ask: "music" },
        { tab: 0, icon: "account_circle", kicker: qsTr("YOUR MENU"), title: qsTr("Press %1 any time").arg(!Input.usingPad ? "Q" : Input.padType === "ps" ? "Create" : Input.padType === "switch" ? "−" : "View"), text: Os.enabled ? qsTr("Volume, where the sound goes, profiles, your stats, Settings and Power. Home opens it too, and holding Home goes straight to sleep, restart and power off.") : qsTr("Volume, where the sound goes, notifications, profiles, your stats and Settings. Home opens it too, and holding Home goes back to the desktop.") },
        { tab: 0, icon: "insights", kicker: qsTr("STATS"), title: qsTr("Your year, in numbers"), text: qsTr("What you watch, hear and play is counted on this computer only, per profile. Every December there's a recap of your year.") },
        { tab: 0, icon: "check_circle", kicker: qsTr("ALL SET"), title: qsTr("Enjoy"), text: qsTr("Everything you picked can be changed in Settings, and the tour is there too if you want it again.") }
    ]
    readonly property var cur: root.steps[root.step] ?? null
    readonly property bool last: root.step >= root.steps.length - 1

    scrim: "none"
    backLabel: ""
    selfAnimated: true
    outDuration: 300
    hints: []

    Component.onCompleted: {
        TvState.setTab(root.cur.tab);
        TvState.zone = "content";
        root.shown = 1;
    }
    onLeave: {
        shown = 0;
        TvConfig.data.toured = true;
        // New here: nothing is new to you, so no "What's new" after the tour.
        TvConfig.data.seenVersion = WhatsNew.version;
        TvConfig.save();
    }

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 260 : 480
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    // On to the next part (after its questions, when it has some).
    function next(): void {
        root.asking = false;
        if (root.last) {
            root.closed();
            return;
        }
        swap.to = root.step + 1;
        swap.restart();
    }

    function accept(): void {
        if (swap.running || root.asking)
            return;
        if (root.cur.ask) {
            root.asking = true;
            root.ask(root.cur.ask);
        } else {
            root.next();
        }
    }

    function back(): void {
        if (swap.running || root.step === 0)
            return;
        swap.to = root.step - 1;
        swap.restart();
    }

    SequentialAnimation {
        id: swap

        property int to: 0

        NumberAnimation {
            target: card
            property: "inner"
            to: 0
            duration: 140
            easing.type: Easing.InQuad
        }
        ScriptAction {
            script: {
                root.step = swap.to;
                TvState.setTab(root.cur.tab);
            }
        }
        NumberAnimation {
            target: card
            property: "inner"
            to: 1
            duration: 320
            easing.type: Easing.OutCubic
        }
    }

    function nav(a: string): bool {
        if (root.asking)
            return true;
        switch (a) {
        case "accept":
        case "right":
            root.accept();
            return true;
        case "left":
            root.back();
            return true;
        case "back":
            // Skip the rest (whatever's not asked yet is asked as you get there).
            root.closed();
            return true;
        }
        return true;
    }

    // Dim the tab a little, so the card reads, but keep it in view.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.35 * root.shown * (root.asking ? 0 : 1))

        Behavior on color {
            CAnim {}
        }
    }

    Rectangle {
        id: card

        property real inner: 1

        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - height - 150 + 40 * (1 - root.shown)
        width: 1080
        height: body.implicitHeight + 88
        radius: 40
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.12))
        opacity: root.shown * (root.asking ? 0 : 1)
        border.width: 1
        border.color: Qt.alpha(Colours.palette.m3onSurface, 0.08)

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }

        Behavior on height {
            NumberAnimation {
                duration: 260
                easing.type: Easing.OutCubic
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.accept()
        }

        Row {
            id: body

            x: 48
            y: 44
            spacing: 32
            opacity: card.inner

            Rectangle {
                width: 84
                height: 84
                radius: 26
                color: Colours.palette.m3primaryContainer

                Symbol {
                    anchors.centerIn: parent
                    text: root.cur?.icon ?? ""
                    size: 44
                    fill: 1
                    color: Colours.palette.m3onPrimaryContainer
                }
            }

            Column {
                width: card.width - 96 - 84 - 32
                spacing: 10

                TText {
                    text: root.cur?.kicker ?? ""
                    font.pixelSize: 16
                    font.weight: 700
                    font.letterSpacing: 2
                    color: Colours.palette.m3primary
                }

                TText {
                    width: parent.width
                    text: root.cur?.title ?? ""
                    font.pixelSize: 38
                    font.weight: 700
                    wrapMode: Text.WordWrap
                }

                TText {
                    width: parent.width
                    text: root.cur?.text ?? ""
                    font.pixelSize: 21
                    lineHeight: 1.25
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.78)
                    wrapMode: Text.WordWrap
                }

                Item {
                    width: parent.width
                    height: 54

                    // Where you are.
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: 8
                        spacing: 8

                        Repeater {
                            model: root.steps.length

                            Rectangle {
                                required property int index

                                anchors.verticalCenter: parent.verticalCenter
                                width: index === root.step ? 26 : 10
                                height: 10
                                radius: 5
                                color: index <= root.step ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.25)

                                Behavior on width {
                                    Anim {
                                        type: Anim.FastSpatial
                                    }
                                }
                            }
                        }
                    }

                    Hints {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: 8
                        showHome: false
                        hints: [
                            { button: "accept", label: root.cur?.ask ? qsTr("Set it up") : root.last ? qsTr("Done") : root.step === 0 ? qsTr("Start") : qsTr("Next") }
                        ].concat(root.last ? [] : [{ button: "back", label: qsTr("Skip tour") }])
                    }
                }
            }
        }
    }
}
