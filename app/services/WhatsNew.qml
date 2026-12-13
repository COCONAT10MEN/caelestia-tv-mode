pragma Singleton

import QtQuick
import Quickshell

// What the "What's new" page shows the first time TV mode opens after an update (once;
// TvConfig.seenVersion). Update `version` and `items` with each release that has
// something worth showing; a release without changes here shows nothing.
Singleton {
    readonly property string version: "3.2.0"
    readonly property string title: qsTr("TV mode 3.2")
    readonly property var items: [
        { icon: "video_library", title: qsTr("Plugin shows, done properly"), text: qsTr("A show you add to your library from a plugin gets real episode names, descriptions, season banners and pictures from TMDB, or AniList and TVmaze when TMDB misses. Shows you added before get them too.") },
        { icon: "image", title: qsTr("Downloaded episodes get a picture"), text: qsTr("A frame from the episode itself, as your own videos have.") },
        { icon: "download", title: qsTr("Download grows out of its button"), text: qsTr("Like Play does with Steam accounts: the button opens up into the whole show, a season, or the episodes you tick.") },
        { icon: "view_carousel", title: qsTr("No more gap by the season poster"), text: qsTr("Opening a show part-way through lines its episodes up next to the poster.") }
    ]
}
