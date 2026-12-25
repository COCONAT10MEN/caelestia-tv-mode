pragma Singleton

import QtQuick
import Quickshell

// What the "What's new" page shows the first time TV mode opens after an update (once;
// TvConfig.seenVersion). Update `version` and `items` with each release that has
// something worth showing; a release without changes here shows nothing.
Singleton {
    readonly property string version: "3.5.0"
    readonly property string title: qsTr("TV mode 3.5")
    readonly property var items: [
        { icon: "wallpaper", title: qsTr("Each season, its own background"), text: qsTr("Combined Beyblade Burst with Evolution? On an Evolution episode the background is Evolution's. TV mode finds it by itself, and Edit → Artwork changes any season's poster and backdrop.") },
        { icon: "smart_display", title: qsTr("Trailers and intros"), text: qsTr("Give a show or movie its own in Edit → Videos, from a link or a file, or let its plugin send them. They get a button beside Play.") },
        { icon: "speed", title: qsTr("Smoother"), text: qsTr("Opening a show no longer skips, and a video starts after the screen has faded instead of freezing it.") },
        { icon: "auto_fix_high", title: qsTr("Tidied up everywhere"), text: qsTr("Lists fade out at their edges instead of being cut, tips no longer cover things, notifications close again, achievement pictures show, and subtitles in the same language are told apart.") }
    ]
}
