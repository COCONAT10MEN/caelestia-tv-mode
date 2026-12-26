import QtQuick
import qs.services
import qs.components

// Caelestia TV OS's first start: one question a page, from language to the first profile,
// then the tour, then done. It opens by itself after the boot animation (TvRoot) and can't
// be left, only gone back through. On the live USB the first page also offers to install.
TvPage {
    id: root

    readonly property bool forced: true
    readonly property string where: "setup:" + root.step
    property string step: "welcome"
    readonly property Item view: loader.item
    readonly property bool typing: view?.typing ?? false
    // Plugged in: no Wi-Fi question.
    property bool wired: false
    readonly property var order: ["welcome", "language", "wifi", "zone", "name", "profile", "picture", "pin", "done"].filter(s => s !== "wifi" || !root.wired)
    // Something being set: the buttons wait for it.
    property bool waiting: false
    property string error: ""

    signal install
    // The tour comes between the last question and "done": TvRoot runs it.
    signal tour
    signal finished

    morphs: false
    enterSlide: false
    exitSlide: false
    scrim: "page"
    backLabel: root.step === "welcome" || root.step === "done" ? "" : qsTr("Back")
    hints: root.view?.hints ?? [{ button: "accept", label: qsTr("Select") }]

    readonly property var me: Profiles.me

    function typeText(t: string): void {
        root.view?.typeText?.(t);
    }

    function go(to: string, dir: int): void {
        frame.swap(dir, () => {
            root.error = "";
            root.waiting = false;
            root.step = to;
        });
    }

    function next(): void {
        if (root.step === "pin") {
            root.tour();
            return;
        }
        root.go(root.order[root.order.indexOf(root.step) + 1], 1);
    }

    function back(): void {
        const i = root.order.indexOf(root.step);
        if (i > 0 && root.step !== "done")
            root.go(root.order[i - 1], -1);
    }

    // On to the next question once something is set, or say what went wrong, once: the next
    // press goes on without it, as everything here can be set later.
    property bool failedOnce: false

    function settled(r: var): void {
        root.waiting = false;
        if (r.ok || root.failedOnce) {
            root.failedOnce = false;
            root.next();
        } else {
            root.failedOnce = true;
            Sounds.play("error");
            root.error = (r.error || qsTr("That didn't work.")) + " " + qsTr("Try again, or go on and set it later in Settings.");
        }
    }

    function nav(a: string): bool {
        if (frame.swapping || root.waiting)
            return true;
        if (root.view?.nav?.(a) ?? false)
            return true;
        if (a === "back")
            root.back();
        return true;
    }

    Component.onCompleted: Os.run(["ethernet", "state"], r => {
        if (root)
            root.wired = !!r.connected;
    })

    // ---------------------------------------------------------------- the clock

    property var zones: []
    property string zone: ""
    property date now: new Date()

    function readZones(): void {
        Os.run(["time", "zones"], r => {
            if (!root) // The page has closed meanwhile.
                return;
            root.zones = r.zones ?? [];
            root.zone = r.current ?? "";
        });
    }

    Timer {
        running: root.step === "zone"
        repeat: true
        triggeredOnStart: true
        interval: 5000
        onTriggered: root.now = new Date()
    }

    // ---------------------------------------------------------------- the questions

    // Each: icon, title, text and the right side.
    readonly property var pages: ({
            welcome: {
                icon: "waving_hand",
                title: qsTr("Welcome to Caelestia TV"),
                text: Os.live ? qsTr("Try it from the USB stick, or install it on this device.") : qsTr("A few quick questions and you're watching.")
            },
            language: { icon: "language", title: qsTr("Pick a language"), text: "" },
            wifi: { icon: "wifi", title: qsTr("Get online"), text: qsTr("Pick your Wi-Fi network.") },
            zone: {
                icon: "schedule",
                title: qsTr("Is it %1?").arg(Qt.formatTime(root.now, TvState.twelveHour ? "h:mm AP" : "HH:mm")),
                text: root.zone ? qsTr("That's the time in %1.").arg(TimeZones.city(root.zone)) : ""
            },
            name: { icon: "tv", title: qsTr("Name this TV"), text: qsTr("It's what your phones see.") },
            profile: { icon: "person_add", title: qsTr("What's your name?"), text: qsTr("Your profile keeps your own history and stats. You can add more people later.") },
            picture: { icon: "face", title: qsTr("Pick a picture"), text: root.me.name },
            pin: { icon: "lock", title: qsTr("Add a PIN?"), text: qsTr("4 digits, asked before your profile opens.") },
            done: {
                icon: "check_circle",
                title: qsTr("You're all set, %1").arg(root.me.name),
                text: Os.live ? qsTr("Like it? Install it any time from Settings → System.") : qsTr("Everything can be changed in Settings.")
            }
        })
    readonly property var page: pages[step]
    readonly property var views: ({ welcome: welcomeView, language: languageView, wifi: wifiView, zone: zoneView, name: nameView, profile: profileView, picture: pictureView, pin: pinView, done: doneView })

    SetupFrame {
        id: frame

        icon: root.page.icon
        title: root.view?.title || root.page.title
        text: root.error || root.view?.note || (root.view?.title ? "" : root.page.text)
        wrong: root.error !== ""
        hasBadge: root.step === "picture"
        badge: ProfileAvatar {
            profile: root.me
            size: 180
        }
        count: root.order.length
        step: root.order.indexOf(root.step)

        Loader {
            id: loader

            anchors.fill: parent
            sourceComponent: root.views[root.step]
        }
    }

    // A few answers under each other, in the middle.
    component Answers: Item {
        id: answers

        property alias rows: list.rows
        property alias index: list.index
        property alias list: list
        property bool active: true

        signal picked(var row)

        function nav(a: string): bool {
            return list.nav(a);
        }

        anchors.fill: parent

        OsList {
            id: list

            y: (answers.height - height) / 2
            width: parent.width
            height: Math.min(implicitHeight, parent.height)
            rowHeight: 96
            base: frame.base
            active: answers.active && !root.waiting
            onPicked: r => answers.picked(r)
        }
    }

    // A line to type on, with the keys under it.
    component Typing: Item {
        id: typer

        property string value: ""
        property string placeholder: ""
        readonly property bool typing: visible
        readonly property var hints: [
            { button: "accept", label: qsTr("Type") },
            { button: "x", label: qsTr("Delete") },
            { button: "options", label: qsTr("Done") }
        ]

        signal entered(string text)

        function typeText(t: string): void {
            keys.type(t);
        }

        function submit(): void {
            const t = keys.text.trim();
            if (t)
                typer.entered(t);
            else
                Sounds.play("error");
        }

        function nav(a: string): bool {
            if (a === "back")
                return false;
            if (a === "options")
                typer.submit();
            else
                keys.nav(a);
            return true;
        }

        anchors.fill: parent

        Column {
            anchors.centerIn: parent
            spacing: 28

            Rectangle {
                width: keys.implicitWidth
                height: 84
                radius: 28
                color: Colours.palette.m3surfaceContainer
                border.width: 3
                border.color: Colours.palette.m3primary

                TText {
                    x: 28
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 56
                    elide: Text.ElideLeft
                    text: keys.text || typer.placeholder
                    font.pixelSize: 30
                    color: keys.text ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.45)
                }
            }

            Keyboard {
                id: keys

                key: 70
                text: typer.value
                onDone: typer.submit()
            }
        }
    }

    Component {
        id: welcomeView

        Answers {
            rows: Os.live ? [
                { id: "install", lead: "download", label: qsTr("Install"), sub: qsTr("On this device's own disk"), icon: "chevron_right" },
                { id: "try", lead: "play_arrow", label: qsTr("Try it"), sub: qsTr("Nothing on this device is changed"), icon: "chevron_right" }
            ] : [{ id: "start", lead: "play_arrow", label: qsTr("Get started"), icon: "chevron_right" }]
            onPicked: r => {
                if (r.id === "install")
                    root.install();
                else
                    root.next();
            }
        }
    }

    // The language picked here before (TV mode itself only follows it from the next start).
    property string language: Os.language

    Component {
        id: languageView

        Answers {
            // (TV mode's own words are only in English so far.)
            rows: Os.languages.map(l => Object.assign({ lead: "translate", sub: l.id === "ar_EG" ? qsTr("For dates and times. The menus are still in English") : "", icon: l.id === root.language ? "check" : "" }, l))
            Component.onCompleted: list.focusRow(root.language)
            onPicked: r => {
                root.waiting = true;
                // (The cable may have been plugged in meanwhile.)
                Os.run(["ethernet", "state"], e => {
                    if (!root) // The page has closed meanwhile.
                        return;
                    root.wired = !!e.connected;
                    if (r.id === root.language) {
                        root.settled({ ok: true });
                        return;
                    }
                    Os.run(["locale", "set", r.id], x => {
                        if (!root) // The page has closed meanwhile.
                            return;
                        if (x.ok)
                            root.language = r.id;
                        root.settled(x);
                    });
                });
            }
        }
    }

    Component {
        id: wifiView

        WifiPanel {
            readonly property string note: status

            anchors.fill: parent
            page: root
            base: frame.base
            extraRows: [{ id: "skip", lead: "arrow_forward", label: qsTr("Skip for now"), sub: qsTr("You can connect later in Settings → System"), icon: "chevron_right" }]
            onJoined: root.next()
            onExtra: root.next()
        }
    }

    Component {
        id: zoneView

        Item {
            id: zv

            property bool choosing: false
            readonly property string title: choosing ? zones.title : ""

            function nav(a: string): bool {
                if (!zv.choosing)
                    return ask.nav(a);
                return zones.nav(a);
            }

            anchors.fill: parent
            Component.onCompleted: root.readZones()

            Answers {
                id: ask

                visible: !zv.choosing
                active: visible
                rows: [
                    { id: "yes", lead: "check", label: qsTr("Yes, that's right") },
                    { id: "change", lead: "public", label: qsTr("No, pick where I am"), icon: "chevron_right", off: root.zones.length === 0 }
                ]
                onPicked: r => {
                    if (r.id === "change") {
                        zones.start();
                        zv.choosing = true;
                    } else {
                        root.next();
                    }
                }
            }

            ZonePicker {
                id: zones

                anchors.fill: parent
                visible: zv.choosing
                active: visible
                zones: root.zones
                current: root.zone
                base: frame.base
                onGone: zv.choosing = false
                // Back to the question then: the clock says whether it's right now.
                onPicked: z => {
                    root.waiting = true;
                    Os.run(["time", "set-zone", z], r => {
                        if (!root) // The page has closed meanwhile.
                            return;
                        root.waiting = false;
                        root.error = r.ok ? "" : r.error || qsTr("That didn't work.");
                        if (r.ok) {
                            root.zone = z;
                            Date.timeZoneUpdated();
                            root.now = new Date();
                            zv.choosing = false;
                        }
                    });
                }
            }
        }
    }

    Component {
        id: nameView

        Item {
            id: nv

            readonly property bool typing: typed.visible
            readonly property var hints: typing ? typed.hints : [{ button: "accept", label: qsTr("Select") }]

            function typeText(t: string): void {
                typed.typeText(t);
            }

            function use(name: string): void {
                root.waiting = true;
                Os.nameTv(name, r => root.settled(r));
            }

            function nav(a: string): bool {
                if (!typed.visible)
                    return names.nav(a);
                if (a === "back") {
                    typed.visible = false;
                    return true;
                }
                return typed.nav(a);
            }

            anchors.fill: parent

            Answers {
                id: names

                readonly property string own: TvConfig.data.tvName

                visible: !typed.visible
                active: visible
                rows: (own ? [own] : []).concat([qsTr("Living room"), qsTr("Bedroom"), "Caelestia TV"].filter(n => n !== own)).map(n => ({ id: n, lead: "tv", label: n })).concat([{ id: "", lead: "edit", label: qsTr("Type a name"), icon: "chevron_right" }])
                onPicked: r => {
                    if (r.id)
                        nv.use(r.id);
                    else
                        typed.visible = true;
                }
            }

            Typing {
                id: typed

                visible: false
                placeholder: qsTr("Type a name")
                onEntered: t => nv.use(t.slice(0, 40))
            }
        }
    }

    Component {
        id: profileView

        Typing {
            value: TvConfig.data.profileName ?? ""
            placeholder: qsTr("Your name")
            onEntered: t => {
                Profiles.update("me", { name: t.slice(0, 30) });
                root.next();
            }
        }
    }

    Component {
        id: pictureView

        PicturePicker {
            anchors.fill: parent
            profile: root.me
            onNext: root.next()
        }
    }

    Component {
        id: pinView

        Answers {
            id: pins

            readonly property bool asking: root.pinStep !== ""
            readonly property var hints: asking ? [{ button: "accept", label: qsTr("Press") }] : [{ button: "accept", label: qsTr("Select") }]

            function nav(a: string): bool {
                return pins.asking ? pad.nav(a) : pins.list.nav(a);
            }

            active: !asking
            rows: root.me.locked ? [
                { id: "no", lead: "lock", label: qsTr("Keep my PIN") },
                { id: "off", lead: "lock_open", label: qsTr("Take it off") }
            ] : [
                { id: "no", lead: "lock_open", label: qsTr("No PIN") },
                { id: "set", lead: "lock", label: qsTr("Set a PIN"), icon: "chevron_right" }
            ]
            onPicked: r => {
                if (r.id === "no") {
                    root.next();
                } else if (r.id === "off") {
                    Profiles.clearPin("me", null);
                } else {
                    root.firstPin = "";
                    root.pinStep = "new";
                    pad.reset("");
                }
            }
        }
    }

    property string pinStep: ""
    property string firstPin: ""

    PinPad {
        id: pad

        visible: root.pinStep !== ""
        z: 20
        title: root.pinStep === "again" ? qsTr("Once more") : qsTr("Choose a PIN")
        subtitle: root.pinStep === "again" ? qsTr("Enter the same 4 digits") : qsTr("4 digits")
        onCancelled: root.pinStep = ""
        onEntered: pin => {
            if (root.pinStep === "new") {
                root.firstPin = pin;
                root.pinStep = "again";
                pad.reset("");
            } else if (pin !== root.firstPin) {
                root.pinStep = "new";
                pad.reset(qsTr("Those didn't match. Start again"));
            } else {
                Profiles.setPin("me", pin, ok => {
                    if (!ok) {
                        pad.reset(qsTr("Couldn't save it. Try again"));
                        return;
                    }
                    root.pinStep = "";
                    root.next();
                });
            }
        }
    }

    Component {
        id: doneView

        Answers {
            rows: [{ id: "go", lead: "play_arrow", label: qsTr("Start watching"), icon: "chevron_right" }]
            onPicked: {
                root.waiting = true;
                Os.setSetup("done", r => {
                    // (Not kept: it asks again next time, but nobody is stuck here.)
                    if (!r.ok)
                        Os.info = Object.assign({}, Os.info, { setupDone: true });
                    root.finished();
                });
            }
        }
    }
}
