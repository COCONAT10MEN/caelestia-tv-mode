import QtQuick
import Quickshell
import qs.services

// Everything Caelestia TV OS puts over TvRoot (`tv`): the first setup, installing, Settings →
// System's pages, and asking about updates. Does nothing on a normal desktop.
Item {
    id: root

    required property var tv
    // The boot animation is over (or was off).
    property bool begun: false

    // After the boot animation. True when something here takes over from the profile picker:
    // the first setup, or still waiting for the system to say whether that was done.
    function begin(): bool {
        if (!Os.enabled)
            return false;
        root.begun = true;
        if (Os.needsSetup)
            root.startSetup("welcome");
        return Os.needsSetup || !Os.infoLoaded;
    }

    Connections {
        target: Os

        function onInfoLoadedChanged(): void {
            if (!root.begun)
                return;
            if (Os.needsSetup)
                root.startSetup("welcome");
            else
                root.tv.enter();
        }

        // "Set up again", in Settings → System → Advanced.
        function onNeedsSetupChanged(): void {
            if (Os.needsSetup && root.begun && !(root.tv.topPage?.forced ?? false))
                root.startSetup("welcome");
        }
    }

    // ---------------------------------------------------------------- the first setup

    function startSetup(step: string): void {
        root.tv.closeAllPages();
        const page = root.tv.openPage(setupPage, { step: step, morphFrom: null });
        page.install.connect(() => root.tv.openPage(installPage, { morphFrom: null }));
        page.tour.connect(() => {
            root.tv.startTour();
            root.tv.topPage.closed.connect(() => root.startSetup("done"));
        });
        page.finished.connect(() => {
            // Somewhere for shows and movies, so there's nothing to pick before watching
            // (Settings → Watch changes them).
            for (const [key, name] of [["showsFolder", "Shows"], ["moviesFolder", "Movies"]])
                if (!TvConfig.data[key]) {
                    const dir = Quickshell.env("HOME") + "/Videos/" + name;
                    Quickshell.execDetached(["mkdir", "-p", dir]);
                    TvConfig.data[key] = dir;
                }
            TvConfig.data.toured = true;
            // Skipped the tour: its questions about the look don't come one by one after it
            // (Settings → Look → "Ask me about the look again").
            const asked = (TvConfig.data.asked ?? "").split(",").filter(x => x);
            TvConfig.data.asked = Array.from(new Set(asked.concat(["home", "games", "watch", "search", "music", "show"], ...Object.values(root.tv.addedQuestions)))).join(",");
            TvConfig.save();
            root.tv.goHome();
            Morph.arrive();
        });
    }

    Component {
        id: setupPage

        SetupPage {}
    }

    Component {
        id: installPage

        InstallPage {}
    }

    // ---------------------------------------------------------------- Settings → System

    readonly property var pages: ({ install: installPage, wifi: wifiPage, bluetooth: bluetoothPage, screen: screenPage, sound: soundPage, time: timePage, updates: updatesPage, power: powerPage, about: aboutPage, advanced: advancedPage, logs: logsPage, update: updatePage })

    function open(id: string): void {
        if (root.pages[id])
            root.tv.openPage(root.pages[id], {});
    }

    function update(): void {
        Updates.apply();
        root.tv.openPage(updatePage, { morphFrom: null });
    }

    Component {
        id: wifiPage

        SysWifi {}
    }

    Component {
        id: bluetoothPage

        SysBluetooth {}
    }

    Component {
        id: screenPage

        SysScreen {}
    }

    Component {
        id: soundPage

        SysSound {}
    }

    Component {
        id: timePage

        SysTime {}
    }

    Component {
        id: updatesPage

        SysUpdates {
            onUpdate: root.update()
        }
    }

    Component {
        id: powerPage

        SysPower {}
    }

    Component {
        id: aboutPage

        SysAbout {}
    }

    Component {
        id: advancedPage

        SysAdvanced {
            onOpen: id => root.open(id)
        }
    }

    Component {
        id: logsPage

        SysLogs {}
    }

    Component {
        id: updatePage

        UpdatePage {}
    }

    // ---------------------------------------------------------------- updates

    Component {
        id: askPage

        AskPage {}
    }

    // Only over the tabs, with nothing playing, open or being pressed.
    Timer {
        running: Os.enabled && root.begun && (Updates.asking || Updates.rolledBack)
        repeat: true
        interval: 2000
        onTriggered: {
            if (root.tv.topPage || !root.tv.present || root.tv.resting || Os.needsSetup || TvState.booting || Player.running || Launcher.covering || TvState.steppedAside || root.tv.currentScreen?.typing || Date.now() - Input.lastActive < 3000)
                return;
            if (Updates.rolledBack)
                root.askRolledBack();
            else
                root.askUpdate();
        }
    }

    function askUpdate(): void {
        const u = Updates.found;
        root.tv.openPage(askPage, {
            morphFrom: null,
            name: "ask:update",
            question: {
                icon: "system_update_alt",
                title: qsTr("There's a new update. Do you want to update?"),
                text: [qsTr("Version %1").arg(u.latest), Updates.size, qsTr("you have %1").arg(u.current)].filter(t => t).join(" · "),
                notes: u.notes ?? "",
                buttons: [{ id: "now", label: qsTr("Update now") }, { id: "later", label: qsTr("Later") }]
            },
            answer: id => {
                if (id === "now")
                    root.update();
                else
                    Updates.later();
            }
        });
    }

    function askRolledBack(): void {
        root.tv.openPage(askPage, {
            morphFrom: null,
            name: "ask:rolledback",
            question: {
                icon: "history",
                title: qsTr("The last update didn't start properly"),
                text: qsTr("So the previous version was put back. Your profiles, history and videos are as they were, and there's nothing you need to do."),
                buttons: [{ id: "ok", label: qsTr("OK") }]
            },
            answer: () => Updates.acknowledge()
        });
    }
}
