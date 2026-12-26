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
//   steam: "all" every Steam account on this PC (asks which on Play when there are
//   several; the default), "steam" whatever Steam is signed in to, or a list of account
//   names (one: always that one; several: asks which of those).
Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/caelestia-tv-mode"
    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""

    readonly property var colours: ["#9ccaff", "#ffb4a9", "#a6d388", "#f4c06d", "#d4b5ff", "#7dd8d0", "#ff9fcf", "#c8c6ba"]
    readonly property var icons: ["", "face", "sentiment_very_satisfied", "pets", "sports_esports", "star", "rocket_launch", "local_florist", "music_note", "favorite", "bolt", "cruelty_free"]

    property string current: "me"
    // "" asks at every start; a profile id starts as that profile.
    property string defaultProfile: ""
    // (A profile with a PIN is never opened without asking.)
    readonly property bool askAtStart: defaultProfile === "" || !!root.all.find(p => p.id === root.defaultProfile)?.locked
    property var meData: ({})
    property var others: []
    property bool loaded: false

    // The KDE account picture (~/.face.icon), when there is one.
    readonly property string face: Quickshell.env("HOME") + "/.face.icon"

    readonly property var me: ({
            id: "me",
            session: true,
            name: TvState.userName || qsTr("You"),
            colour: root.meData.colour ?? 0,
            icon: root.meData.icon ?? "",
            // (Caelestia TV OS has no account picture.)
            picture: root.meData.picture || !Os.enabled ? "file://" + (root.meData.picture || root.face) : "",
            steam: root.meData.steam ?? "all",
            locked: !!root.meData.locked
        })
    readonly property var all: [root.me].concat(root.others.map(p => p.picture ? Object.assign({}, p, { picture: "file://" + p.picture }) : p))
    readonly property var active: root.all.find(p => p.id === root.current) ?? root.me

    // Where the active profile's watch history lives (yours: history.json, as before).
    readonly property string historyPath: root.dir + (root.active.id === "me" ? "/history.json" : "/history-" + root.active.id + ".json")

    // ---------------------------------------------------------------- profiles

    // PINs (helpers/pin.py: a hash in your KDE Wallet, or a private file, asked for in TV mode itself).
    function pin(cmd: string, id: string, value: string, done: var): void {
        pinRun.createObject(root, { command: ["python3", "-I", root.pluginDir + "/helpers/pin.py", cmd, id], value: value, done: done });
    }

    function setPin(id: string, value: string, done: var): void {
        root.pin("set", id, value, ok => {
            if (ok)
                root.update(id, { locked: true });
            done?.(ok);
        });
    }

    function clearPin(id: string, done: var): void {
        root.pin("clear", id, "", ok => {
            root.update(id, { locked: false });
            done?.(ok);
        });
    }

    Component {
        id: pinRun

        Process {
            id: proc

            property string value
            property var done

            running: true
            stdinEnabled: true
            onStarted: {
                proc.write(proc.value + "\n");
                proc.stdinEnabled = false;
            }
            stdout: StdioCollector {
                onStreamFinished: {
                    let ok = false;
                    try {
                        ok = JSON.parse(text).ok === true;
                    } catch (e) {}
                    proc.done?.(ok);
                    proc.destroy();
                }
            }
        }
    }

    function switchTo(id: string): void {
        if (id === root.current || !root.all.some(p => p.id === id))
            return;
        History.flush();
        Stats.flush();
        root.current = id;
        save.restart();
    }

    function add(fields: var): string {
        const id = "p" + Date.now().toString(36);
        const n = root.others.length + 1;
        const p = Object.assign({ id: id, name: qsTr("Profile %1").arg(n + 1), colour: n % root.colours.length, icon: "", steam: "all" }, fields ?? {});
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
            if (fields.picture !== undefined)
                root.meData = Object.assign({}, root.meData, { picture: fields.picture });
            if (fields.steam !== undefined)
                root.meData = Object.assign({}, root.meData, { steam: fields.steam });
            for (const k of ["icon", "colour"])
                if (fields[k] !== undefined)
                    root.meData = Object.assign({}, root.meData, { [k]: fields[k] });
            if (fields.locked !== undefined)
                root.meData = Object.assign({}, root.meData, { locked: fields.locked });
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
        // (a phone changes profiles too; who is watching here stays)
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const j = JSON.parse(text());
                root.others = Array.isArray(j.profiles) ? j.profiles.filter(p => p && p.id && p.id !== "me") : [];
                root.meData = j.me ?? {};
                root.defaultProfile = root.all.some(p => p.id === j.defaultProfile) ? j.defaultProfile : "";
                const start = root.loaded ? root.current : root.defaultProfile || j.current;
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
        if (!root.pluginDir || steamList.running || !Launchers.present)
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

    // A profile's Steam access, tidied: "all", "steam", or a list of account names.
    // (Older versions stored "" / "ask" / one name.)
    function steamAccess(p: var): var {
        const s = p?.steam;
        if (Array.isArray(s))
            return s.length ? s : "all";
        if (s === "steam")
            return "steam";
        if (s && s !== "ask" && s !== "all")
            return [s];
        return "all";
    }

    // The accounts a profile may play on.
    function steamAllowed(p: var): var {
        const acc = root.steamAccess(p);
        if (acc === "steam")
            return [];
        if (acc === "all")
            return root.steamAccounts;
        return root.steamAccounts.filter(a => acc.some(n => n.toLowerCase() === a.account.toLowerCase()));
    }

    // "All accounts", "Main", "Main, Alt" ...
    function steamSummary(p: var): string {
        const acc = root.steamAccess(p);
        if (acc === "steam")
            return qsTr("Whatever Steam is signed in to");
        if (acc === "all")
            return root.steamAccounts.length > 1 ? qsTr("All accounts (asks which)") : qsTr("All accounts");
        const names = root.steamAllowed(p).map(a => a.persona || a.account);
        if (!names.length)
            return qsTr("Whatever Steam is signed in to");
        return names.length > 1 ? qsTr("%1 (asks which)").arg(names.join(", ")) : names[0];
    }

    // What Play on a Steam game does for the active profile:
    // { mode: "start" } just start it, { mode: "account", account } start it on that
    // account, { mode: "ask", accounts } show the picker with those accounts.
    function steamChoice(): var {
        const acc = root.steamAccess(root.active);
        if (acc === "steam")
            return { mode: "start" };
        const list = root.steamAllowed(root.active);
        if (list.length === 0)
            return { mode: "start" };
        if (list.length === 1)
            return { mode: "account", account: list[0].account };
        return { mode: "ask", accounts: list };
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

    Connections {
        target: Launchers

        function onPresentChanged(): void {
            root.refreshSteam();
        }
    }

    // Cheap (two small files): keeps "signed in" right if Steam is switched elsewhere.
    // (Paused while a game has the screen.)
    Timer {
        running: TvState.onScreen
        repeat: true
        interval: 60000
        onTriggered: root.refreshSteam()
    }
}
