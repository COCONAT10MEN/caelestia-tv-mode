pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Who's watching. The first profile is you: the name and picture of your KDE account.
// More profiles can be added; each keeps its own watch history (what was played, where
// it stopped, Continue watching). A profile can also say which Steam account its games
// start on, or ask every time.
//   ~/.local/share/caelestia-tv-mode/profiles.json
//     { current, defaultProfile, me: { steam }, profiles: [{ id, name, color, icon, steam }] }
// TV mode asks who's watching each time it opens, unless a default profile is set
// ("Don't ask again" on the picker).
//   steam: "" whatever Steam is signed in to, "ask" ask on Play, else an account name.
Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/caelestia-tv-mode"
    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""

    readonly property var colours: ["#9ccaff", "#ffb4a9", "#a6d388", "#f4c06d", "#d4b5ff", "#7dd8d0", "#ff9fcf", "#c8c6ba"]
    readonly property var icons: ["", "face", "sentiment_very_satisfied", "pets", "sports_esports", "star", "rocket_launch", "local_florist", "music_note", "favorite", "bolt", "cruelty_free"]

    property string current: "me"
    // "" asks at every start; a profile id starts as that profile.
    property string defaultProfile: ""
    readonly property bool askAtStart: defaultProfile === ""
    property var meData: ({})
    property var others: []
    property bool loaded: false

    // The KDE account picture (~/.face.icon), when there is one.
    readonly property string face: Quickshell.env("HOME") + "/.face.icon"

    readonly property var me: ({
            id: "me",
            session: true,
            name: TvState.userName || qsTr("You"),
            colour: 0,
            icon: "",
            picture: "file://" + root.face,
            steam: root.meData.steam ?? (root.steamAccounts.length > 1 ? "ask" : "")
        })
    readonly property var all: [root.me].concat(root.others)
    readonly property var active: root.all.find(p => p.id === root.current) ?? root.me

    // Where the active profile's watch history lives (yours: history.json, as before).
    readonly property string historyPath: root.dir + (root.active.id === "me" ? "/history.json" : "/history-" + root.active.id + ".json")

    // ---------------------------------------------------------------- profiles

    function switchTo(id: string): void {
        if (id === root.current || !root.all.some(p => p.id === id))
            return;
        History.flush();
        root.current = id;
        save.restart();
    }

    function add(fields: var): string {
        const id = "p" + Date.now().toString(36);
        const n = root.others.length + 1;
        const p = Object.assign({ id: id, name: qsTr("Profile %1").arg(n + 1), colour: n % root.colours.length, icon: "", steam: "" }, fields ?? {});
        root.others = root.others.concat([p]);
        save.restart();
        return id;
    }

    function update(id: string, fields: var): void {
        if (id === "me") {
            if (fields.name !== undefined) {
                TvConfig.data.profileName = fields.name;
                TvConfig.save();
            }
            if (fields.steam !== undefined)
                root.meData = Object.assign({}, root.meData, { steam: fields.steam });
        } else {
            root.others = root.others.map(p => p.id === id ? Object.assign({}, p, fields) : p);
        }
        save.restart();
    }

    function remove(id: string): void {
        if (id === "me")
            return;
        if (root.current === id)
            root.switchTo("me");
        root.others = root.others.filter(p => p.id !== id);
        if (root.defaultProfile === id)
            root.defaultProfile = "";
        Quickshell.execDetached(["rm", "-f", root.dir + "/history-" + id + ".json"]);
        save.restart();
    }

    function setDefault(id: string): void {
        root.defaultProfile = id;
        save.restart();
    }

    function colourOf(p: var): color {
        return root.colours[(p?.colour ?? 0) % root.colours.length];
    }

    Timer {
        id: save

        interval: 300
        onTriggered: {
            if (!root.loaded)
                return;
            Quickshell.execDetached(["mkdir", "-p", root.dir]);
            file.setText(JSON.stringify({
                current: root.current,
                defaultProfile: root.defaultProfile,
                me: root.meData,
                profiles: root.others
            }, null, 1));
        }
    }

    FileView {
        id: file

        path: root.dir + "/profiles.json"
        printErrors: false
        onLoaded: {
            try {
                const j = JSON.parse(text());
                root.others = Array.isArray(j.profiles) ? j.profiles.filter(p => p && p.id && p.id !== "me") : [];
                root.meData = j.me ?? {};
                root.defaultProfile = root.all.some(p => p.id === j.defaultProfile) ? j.defaultProfile : "";
                const start = root.defaultProfile || j.current;
                root.current = root.all.some(p => p.id === start) ? start : "me";
            } catch (e) {}
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }

    // ----------------------------------------------------------- Steam accounts

    // [{ id, account, persona, avatar, remembered }], and the account Steam is (or
    // will be) signed in to.
    property var steamAccounts: []
    property string steamCurrent: ""
    property bool steamRunning: false

    function refreshSteam(): void {
        if (!root.pluginDir || steamList.running)
            return;
        steamList.command = ["python3", "-I", root.pluginDir + "/helpers/steam_accounts.py", "list"].concat(root.testArgs);
        steamList.running = true;
    }

    // Tests point the helper at a copy of Steam's files.
    readonly property var testArgs: {
        const a = [];
        if (Quickshell.env("TV_STEAM_ROOT"))
            a.push("--root", Quickshell.env("TV_STEAM_ROOT"));
        if (Quickshell.env("TV_STEAM_REGISTRY"))
            a.push("--registry", Quickshell.env("TV_STEAM_REGISTRY"));
        if (Quickshell.env("TV_DRY_RUN") === "1")
            a.push("--test");
        return a;
    }

    function steamAccount(name: string): var {
        return root.steamAccounts.find(a => a.account.toLowerCase() === (name ?? "").toLowerCase()) ?? null;
    }

    // What Play on a Steam game should do for the active profile: "" just start it,
    // "ask" show the account picker, else start it on this account.
    function steamChoice(): string {
        const s = root.active.steam ?? "";
        if (s === "ask")
            return root.steamAccounts.length > 1 ? "ask" : "";
        return s && root.steamAccount(s) ? s : "";
    }

    Process {
        id: steamList

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    root.steamAccounts = j.accounts ?? [];
                    root.steamCurrent = j.current ?? "";
                    root.steamRunning = !!j.running;
                } catch (e) {}
            }
        }
    }

    Component.onCompleted: refreshSteam()

    // Cheap (two small files): keeps "signed in" right if Steam is switched elsewhere.
    Timer {
        running: true
        repeat: true
        interval: 60000
        onTriggered: root.refreshSteam()
    }
}
