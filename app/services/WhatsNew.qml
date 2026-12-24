pragma Singleton

import QtQuick
import Quickshell

// What the "What's new" page shows the first time TV mode opens after an update (once;
// TvConfig.seenVersion). Update `version` and `items` with each release that has
// something worth showing; a release without changes here shows nothing.
Singleton {
    readonly property string version: "3.4.1"
    readonly property string title: qsTr("TV mode 3.4")
    readonly property var items: [
        { icon: "fast_forward", title: qsTr("Finds intros and credits by itself"), text: qsTr("Synced is part of TV mode now, for your files and every plugin. It asks four databases, and when they don't know an episode it listens for the music it shares with the next one. The surest one is used.") },
        { icon: "sports_esports", title: qsTr("You're playing …"), text: qsTr("TV mode stays full screen behind your game and is right there when you close it. Home brings it up while you play: A goes back to the game, B opens TV mode.") },
        { icon: "manage_search", title: qsTr("Fix match"), text: qsTr("Wrong show or wrong season? Edit → Fix match: write the name, pick the right one, and say which season it is.") },
        { icon: "layers", title: qsTr("Seasons under their own name"), text: qsTr("A show that's really a later season, like Beyblade Burst Evolution, gets that season's names and pictures. Ones you already have get a suggestion in Edit.") },
        { icon: "merge", title: qsTr("Combine shows, or separate them"), text: qsTr("Edit → Combine or separate: make two shows one, a season after another, or give a season its own place in Watch. Where you stopped stays, and you can always go back.") },
        { icon: "edit", title: qsTr("A new Edit"), text: qsTr("Details, artwork, match, episodes and skips in tabs, with a live preview. Pictures from TMDB, AniList and TVmaze, everything says where it came from, and what you change stays yours.") }
    ]
}
