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
        { icon: "folder_open", title: qsTr("Your folders, asked once"), text: qsTr("TV mode asks for your TV shows and Movies folders once (it needs both). Watch fills from them, and downloads are saved there, sorted like the rest.") },
        { icon: "notifications_off", title: qsTr("Quieter"), text: qsTr("While TV mode is open, desktop notifications stay silent (they show here instead) and its own notes don't chime. Sound effects never get boosted past 100% volume.") },
        { icon: "schedule", title: qsTr("The clock stays up"), text: qsTr("The clock, downloads and notifications stay in the top right on show, game and search pages too.") },
        { icon: "wallpaper", title: qsTr("Backgrounds show the whole scene"), text: qsTr("Game art is centred and zoomed only as much as the screen needs.") },
        { icon: "download", title: qsTr("Menus open out of their buttons"), text: qsTr("Download and the player's buttons open into their menus the way Caelestia's bar does, keeping the button's own look: the whole show, a season, or the episodes you tick.") },
        { icon: "view_carousel", title: qsTr("No more gap by the season poster"), text: qsTr("Opening a show part-way through puts your episode first, right next to the season poster, even right after starting TV mode. An arrow on the poster says how many earlier episodes are to its left.") }
    ]
}
