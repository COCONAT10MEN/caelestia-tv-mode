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
        { icon: "download", title: qsTr("Downloads keep going when you leave"), text: qsTr("Leaving with downloads going asks first: keep them going in the background (TV mode hides until they're done), stay, or stop them.") },
        { icon: "video_library", title: qsTr("Plugin shows, done properly"), text: qsTr("A show you add to your library from a plugin gets real episode names, descriptions and season banners from TMDB, or the closest match on AniList or TVmaze when TMDB misses. Shows you added before get them too.") },
        { icon: "image", title: qsTr("Episode pictures are frames"), text: qsTr("A downloaded episode's picture is a frame from the episode itself, never a picture from online.") },
        { icon: "skip_next", title: qsTr("Intro skip, three ways"), text: qsTr("Off, Synced (Skip intro where the source marks the intro) or your own length. R3 / S skips either way. Subtitles took the Hide button's place.") },
        { icon: "wallpaper", title: qsTr("Backgrounds show the whole scene"), text: qsTr("Game art is centred and zoomed only as much as the screen needs.") },
        { icon: "download", title: qsTr("Download grows out of its button"), text: qsTr("Like Play does with Steam accounts: the button opens up into the whole show, a season, or the episodes you tick.") },
        { icon: "view_carousel", title: qsTr("No more gap by the season poster"), text: qsTr("Opening a show part-way through lines its episodes up next to the poster, on your episode, even right after starting TV mode.") }
    ]
}
