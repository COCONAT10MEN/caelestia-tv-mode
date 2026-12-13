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
        { icon: "download", title: qsTr("Downloads, all on one screen"), text: qsTr("Pick the resolution, the whole show, a season or from your next episode on, and tick episodes, each with its length and size. The total and the room left on your disk are right there.") },
        { icon: "menu_open", title: qsTr("Menus open out of their buttons"), text: qsTr("Download, Edit, Language, New and the player's buttons open into their menus the way Caelestia's bar does, keeping the button's own look, with what's behind blurred. Remove from library is now in Edit.") },
        { icon: "fast_forward", title: qsTr("Skip intro and Skip credits"), text: qsTr("Where a source or the video marks them: Skip intro on the left, Skip credits on the right, and matching buttons in the player's bar. The bar's round buttons show their name when you're on them.") },
        { icon: "timelapse", title: qsTr("How far into a show you are"), text: qsTr("Episodes from sources show their length, and a show's progress bar counts the whole show by time. Home keeps your place on a show when it moves to the front.") },
        { icon: "view_carousel", title: qsTr("No more gap by the season poster"), text: qsTr("Opening a show part-way through puts your episode first, right next to the season poster, even right after starting TV mode. An arrow on the poster says how many earlier episodes are to its left.") }
    ]
}
