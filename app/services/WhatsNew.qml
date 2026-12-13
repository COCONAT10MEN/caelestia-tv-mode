pragma Singleton

import QtQuick
import Quickshell

// What the "What's new" page shows the first time TV mode opens after an update (once;
// TvConfig.seenVersion). Update `version` and `items` with each release that has
// something worth showing; a release without changes here shows nothing.
Singleton {
    readonly property string version: "3.1.0"
    readonly property string title: qsTr("TV mode 3.1")
    readonly property var items: [
        { icon: "download", title: qsTr("Downloads, like Steam's"), text: qsTr("What's downloading now, big, with its size, speed and time left; what's up next, in order (move one up, or remove it); and what finished, with where it went. One thing at a time.") },
        { icon: "sports_esports", title: qsTr("Steam's downloads, from your couch"), text: qsTr("Pause, resume, reorder or remove the games Steam is downloading, right in Downloads. The first time, it asks to restart Steam once.") },
        { icon: "expand_more", title: qsTr("A simpler download menu"), text: qsTr("It opens right out of the Download button: the whole show, a season, or the episodes you tick.") },
        { icon: "image", title: qsTr("Pick any poster"), text: qsTr("Edit → Cover or Backdrop shows every one TMDB has for the show or movie, or use your own picture. Plugin shows keep the one you pick.") },
        { icon: "video_library", title: qsTr("Season banners everywhere"), text: qsTr("Plugin shows get them too; a season without one shows the show's picture, blurred, with its number.") },
        { icon: "graphic_eq", title: qsTr("Softer sounds"), text: qsTr("All the effects sit under your video's volume now, and TV mode starts with a gentler two-note chime.") },
        { icon: "notifications", title: qsTr("Smoother notifications"), text: qsTr("Clear all can be reached with the controller, and notifications swipe away as they go.") },
        { icon: "list", title: qsTr("Lists stay put"), text: qsTr("Ticking or changing something in a list no longer throws you back to the top.") }
    ]
}
