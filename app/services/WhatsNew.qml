pragma Singleton

import QtQuick
import Quickshell

// What the "What's new" page shows the first time TV mode opens after an update (once;
// TvConfig.seenVersion). Update `version` and `items` with each release that has
// something worth showing; a release without changes here shows nothing.
Singleton {
    readonly property string version: "3.0.0"
    readonly property string title: qsTr("TV mode 3.0")
    readonly property var items: [
        { icon: "download", title: qsTr("Downloads, all in one place"), text: qsTr("Your menu → Downloads: episodes and movies from plugins, and Steam installing or updating games, with progress and speed, plus what finished before. You get a note when one finishes.") },
        { icon: "swap_horiz", title: qsTr("Quicker with a controller"), text: qsTr("LT / RT move along a tab's top row (TV shows, Movies, Source, Search, New ...) from anywhere on it, and pressing the right stick searches.") },
        { icon: "volume_up", title: qsTr("Volume from anywhere"), text: qsTr("The volume keys work on every screen, with a bar that pops up. One volume for everything, up to 200%; past 125% it checks with you first.") },
        { icon: "graphic_eq", title: qsTr("Sound effects and vibration"), text: qsTr("Clicks and chimes like the Caelestia desktop's, and the controller buzzes along. Each turns off in Settings → TV.") },
        { icon: "power_settings_new", title: qsTr("Power in your menu"), text: qsTr("Sleep, restart or shut down the PC without going back to the desktop.") },
        { icon: "bedtime", title: qsTr("A screensaver"), text: qsTr("Leave TV mode alone for a while and the Caelestia logo drifts around the screen. It can also put the PC to sleep after a while (Settings → TV).") },
        { icon: "sports_esports", title: qsTr("Start with your controller"), text: qsTr("Optional, in Settings → TV: TV mode starts when a controller turns on, or when you press its logo button.") }
    ]
}
