pragma Singleton

import QtQuick
import Quickshell

// Small shared pieces: turning library entries into cards, and the standard top-bar
// items (Search, controller battery, clock, Settings, profile).
Singleton {
    id: root

    readonly property var defaultHeader: [
        { id: "search", type: "button", icon: "search", label: qsTr("Search") },
        { id: "battery", type: "battery" },
        { id: "clock", type: "clock" },
        { id: "settings", type: "round", icon: "settings" },
        { id: "profile", type: "avatar" }
    ]

    function gameCard(g: var): var {
        const src = Library.sourceLabel(g.source);
        let fallback = "";
        if (g.source === "steam")
            fallback = qsTr("Launches through Steam. TV mode steps aside while you play and comes back when the game closes.");
        else if (g.source === "atlauncher")
            fallback = qsTr("Launches this instance straight from ATLauncher.");
        else if (g.source === "shortcut")
            fallback = qsTr("Runs your launch command. TV mode steps aside while you play.");
        return {
            id: g.id,
            type: "game",
            kind: qsTr("Game"),
            badge: qsTr("Game"),
            tag: g.tag ?? "",
            title: g.title,
            cover: g.cover || "",
            wideCover: g.hero || g.header || g.cover || "",
            hero: g.hero || g.header || "",
            sourceLabel: src,
            meta: Library.gameMeta(g),
            description: g.description || fallback,
            cta: g.installed === false ? qsTr("Install") : qsTr("Play"),
            secondary: g.secondary ?? null,
            update: g.update ?? null,
            progress: 0,
            lastPlayed: g.lastPlayed || 0,
            item: g
        };
    }

    function mediaCard(m: var): var {
        return Object.assign({ type: "media", badge: m.kind ?? "" }, m);
    }
}
