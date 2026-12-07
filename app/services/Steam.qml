pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Steam beyond the library (helpers/steam.py): your friends who are online and your
// wishlist, for the active profile's Steam accounts. Friends need the Steam Web API key
// (Settings -> Games); the wishlist and each game's page work without it.
Singleton {
    id: root

    readonly property string pluginDir: Quickshell.env("TV_PLUGIN_DIR") || ""
    readonly property string key: TvConfig.data.steamKey ?? ""
    readonly property bool hasKey: key !== ""

    // SteamID64 of the accounts the active profile plays on.
    readonly property var ids: Profiles.steamAllowed(Profiles.active).map(a => String(a.id ?? "")).filter(i => i !== "")
    // Every account on this PC (the library is shared).
    readonly property var allIds: Profiles.steamAccounts.map(a => String(a.id ?? "")).filter(i => i !== "")

    property var friends: []
    // "" | "key" | "private": why there are no friends to show.
    property string friendsError: ""
    readonly property var playing: friends.filter(f => f.game)
    property var wishlist: []

    function accountArgs(list: var): var {
        const out = [];
        for (const i of list ?? [])
            out.push("--account", i);
        return out;
    }

    // The key goes to the helpers in their environment, never on a command line.
    function env(): var {
        return root.hasKey ? { STEAM_API_KEY: root.key } : {};
    }

    function command(args: var): var {
        return ["python3", "-I", root.pluginDir + "/helpers/steam.py"].concat(args);
    }

    function refreshFriends(): void {
        if (!root.pluginDir || friendsProc.running || !root.hasKey || !root.ids.length || !TvConfig.data.steamFriends) {
            if (!root.hasKey || !TvConfig.data.steamFriends)
                root.friends = [];
            return;
        }
        friendsProc.command = root.command(["friends"].concat(root.accountArgs(root.ids.slice(0, 1))));
        friendsProc.environment = root.env();
        friendsProc.running = true;
    }

    function refreshWishlist(): void {
        if (!root.pluginDir || wishProc.running || !root.ids.length || !TvConfig.data.steamWishlist) {
            if (!TvConfig.data.steamWishlist)
                root.wishlist = [];
            return;
        }
        wishProc.command = root.command(["wishlist"].concat(root.accountArgs(root.ids.slice(0, 1))));
        wishProc.environment = root.env();
        wishProc.running = true;
    }

    // A wishlist game as a card for the Games rows.
    function wishCard(w: var): var {
        const sale = w.discount > 0;
        return {
            id: "wish:" + w.appid,
            type: "wish",
            appid: w.appid,
            kind: qsTr("Wishlist"),
            badge: sale ? "−" + w.discount + "%" : "",
            title: w.title,
            cover: w.cover || "",
            wideCover: w.hero || w.cover || "",
            hero: w.hero || "",
            sourceLabel: "Steam",
            meta: sale ? qsTr("%1, was %2 · on sale").arg(w.price).arg(w.was) : (w.price || qsTr("On your wishlist")),
            description: "",
            cta: qsTr("Store page"),
            secondary: null,
            progress: 0,
            lastPlayed: 0,
            item: { id: "wish:" + w.appid, appid: w.appid, source: "steam", title: w.title, wish: true }
        };
    }

    Process {
        id: friendsProc

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    root.friends = j.friends ?? [];
                    root.friendsError = j.error ?? "";
                } catch (e) {}
            }
        }
    }

    Process {
        id: wishProc

        stdout: SplitParser {
            onRead: line => {
                try {
                    const j = JSON.parse(line);
                    root.wishlist = j.items ?? [];
                } catch (e) {}
            }
        }
    }

    // Friends every two minutes while TV mode is on screen; the wishlist every few hours.
    Timer {
        running: TvState.onScreen && root.hasKey && TvConfig.data.steamFriends && root.ids.length > 0
        repeat: true
        triggeredOnStart: true
        interval: 2 * 60 * 1000
        onTriggered: root.refreshFriends()
    }

    Timer {
        running: TvState.onScreen && TvConfig.data.steamWishlist && root.ids.length > 0
        repeat: true
        triggeredOnStart: true
        interval: 3 * 60 * 60 * 1000
        onTriggered: root.refreshWishlist()
    }

    onKeyChanged: {
        root.friends = [];
        Qt.callLater(root.refreshFriends);
        Library.rescan();
    }
    onIdsChanged: {
        Qt.callLater(root.refreshFriends);
        Qt.callLater(root.refreshWishlist);
    }

    Connections {
        target: TvConfig.data

        function onSteamFriendsChanged(): void {
            root.refreshFriends();
        }

        function onSteamWishlistChanged(): void {
            root.refreshWishlist();
        }
    }
}
