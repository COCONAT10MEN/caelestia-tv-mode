import QtQuick
import Quickshell.Widgets
import qs.services
import qs.components

// Your stats (services/Stats.qml: kept on this computer, per profile): time spent,
// what you watched, heard and played most, a few fun facts, and what your game
// libraries say (Steam's and ATLauncher's own play time, all time). Grows out of
// "Stats" in your picture's menu like Settings does.
TvPage {
    id: root

    readonly property bool overlay: true
    // A big panel: the screen under it (header, bar) fades rather than being cut by its edges.
    readonly property bool coversScreen: true
    property real shown: 0
    // 0: the years, 1: the recap button (when there is one).
    property int focusRow: 0
    // Which year ("" = all time).
    property string which: String(Stats.thisYear)

    readonly property var choices: {
        const ys = Stats.years.slice();
        if (!ys.includes(String(Stats.thisYear)))
            ys.unshift(String(Stats.thisYear));
        return ys.concat([""]);
    }
    readonly property int choice: Math.max(0, root.choices.indexOf(root.which))
    readonly property var sum: Stats.summary(root.which)
    // A recap is there for a year that's over, or this one in December.
    readonly property bool hasRecap: root.which !== "" && !root.sum.empty && (Number(root.which) < Stats.thisYear || Stats.recapSeason)

    signal openRecap(string year)

    backLabel: ""
    scrim: "none"
    selfAnimated: true
    outDuration: 320
    hints: root.focusRow === 1 ? [{ button: "accept", label: qsTr("Watch recap") }, { button: "back", label: qsTr("Close") }] : [{ button: "back", label: qsTr("Close") }]

    Component.onCompleted: {
        Stats.refresh();
        root.shown = 1;
    }
    onLeave: shown = 0

    Behavior on shown {
        NumberAnimation {
            duration: root.shown > 0.5 ? 320 : 560
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.shown > 0.5 ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1]
        }
    }

    readonly property var src: root.morphFrom ?? { x: 960 - 200, y: 540 - 40, width: 400, height: 80, radius: 40 }
    readonly property var dest: ({ x: (1920 - 1560) / 2, y: 60, width: 1560, height: 960 })

    function lerp(a: real, b: real, t: real): real {
        return a + (b - a) * t;
    }

    function art(p: string): string {
        return p ? (p.startsWith("/") ? "file://" + p : p) : "";
    }

    function coverOf(kind: string, id: string): string {
        if (kind === "song")
            return root.art(Music.tracks.find(t => t.path === id)?.cover ?? "");
        if (kind === "game")
            return root.art(Library.find(id)?.cover ?? "");
        if (kind === "artist")
            return root.art(Music.tracks.find(t => t.artist === id && t.cover)?.cover ?? "");
        return root.art(Media.view(id)?.cover ?? "");
    }

    function plays(n: int): string {
        return n === 1 ? qsTr("1 play") : qsTr("%1 plays").arg(n);
    }

    function times(n: int): string {
        return n === 1 ? qsTr("once") : n === 2 ? qsTr("twice") : qsTr("%1 times").arg(n);
    }

    function dayName(d: string): string {
        return Qt.formatDate(new Date(d + "T12:00:00"), "dddd, MMMM d");
    }

    // A few lines about the numbers, the way a friend would put them.
    readonly property var facts: {
        const s = root.sum, f = [];
        const show = s.shows[0], movie = s.movies[0], song = s.songs[0], artist = s.artists[0], game = s.games[0];
        if (show && show.s >= 600)
            f.push({ icon: "live_tv", text: qsTr("You spent %1 with %2.").arg(Stats.duration(show.s)).arg(show.t) });
        if (s.watchSecs >= 4 * 3600)
            f.push({ icon: "movie", text: qsTr("All your watching adds up to about %1 movies back to back.").arg(Math.round(s.watchSecs / 7200)) });
        if (movie && movie.f >= 2)
            f.push({ icon: "replay", text: qsTr("You watched %1 %2.").arg(movie.t).arg(root.times(movie.f)) });
        if (song && song.p >= 3)
            f.push({ icon: "music_note", text: qsTr("%1 was on repeat: %2.").arg(song.t).arg(root.plays(song.p)) });
        if (artist && s.musicSecs >= 1800)
            f.push({ icon: "mic", text: qsTr("%1 was %2% of everything you listened to.").arg(artist.t).arg(Math.round(artist.s / s.musicSecs * 100)) });
        if (game && game.s >= 1800)
            f.push({ icon: "sports_esports", text: qsTr("You put %1 into %2.").arg(Stats.duration(game.s)).arg(game.t) });
        if (s.busiest && s.busiest.s >= 1800)
            f.push({ icon: "event", text: qsTr("Your biggest day was %1, with %2.").arg(root.dayName(s.busiest.day)).arg(Stats.duration(s.busiest.s)) });
        if (s.activeDays >= 3)
            f.push({ icon: "calendar_month", text: qsTr("You came back on %1 different days.").arg(s.activeDays) });
        return f.slice(0, 6);
    }

    // What the game libraries know (all time, from Steam and ATLauncher themselves).
    function libraryOf(source: string): var {
        const all = Library.games.filter(g => g.source === source);
        const played = all.filter(g => g.playtime > 0).sort((a, b) => b.playtime - a.playtime);
        return {
            count: all.length,
            installed: all.filter(g => g.installed).length,
            minutes: played.reduce((n, g) => n + g.playtime, 0),
            top: played.slice(0, 3)
        };
    }
    readonly property var steam: root.libraryOf("steam")
    readonly property var atl: root.libraryOf("atlauncher")

    function nav(a: string): bool {
        switch (a) {
        case "left":
        case "right":
            if (root.focusRow === 0) {
                const i = Math.max(0, Math.min(root.choices.length - 1, root.choice + (a === "right" ? 1 : -1)));
                root.which = root.choices[i];
                flick.contentY = 0;
            }
            return true;
        case "down":
            if (root.focusRow === 0 && root.hasRecap)
                root.focusRow = 1;
            else
                flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), flick.contentY + 320);
            return true;
        case "up":
            if (flick.contentY > 0)
                flick.contentY = Math.max(0, flick.contentY - 320);
            else
                root.focusRow = 0;
            return true;
        case "accept":
            if (root.focusRow === 1 && root.hasRecap)
                root.openRecap(root.which);
            return true;
        }
        return false;
    }

    onHasRecapChanged: if (!hasRecap) focusRow = 0

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45 * root.shown)

        MouseArea {
            anchors.fill: parent
            onClicked: root.closed()
        }
    }

    Rectangle {
        id: panel

        x: root.lerp(root.src.x, root.dest.x, root.shown)
        y: root.lerp(root.src.y, root.dest.y, root.shown)
        width: root.lerp(root.src.width, root.dest.width, root.shown)
        height: root.lerp(root.src.height, root.dest.height, root.shown)
        radius: root.lerp(root.src.radius ?? 36, 44, root.shown)
        color: Qt.tint(Colours.palette.m3surfaceContainer, Qt.alpha(Colours.palette.m3primary, 0.1))
        clip: true

        MouseArea {
            anchors.fill: parent
        }

        Item {
            width: root.dest.width
            height: root.dest.height
            opacity: Math.max(0, root.shown * 1.8 - 0.8)

            TText {
                x: 68
                y: 44
                text: qsTr("Stats")
                font.pixelSize: 44
                font.weight: 700
            }

            TText {
                x: 68
                y: 104
                text: (Stats.phones.length ? qsTr("This computer and your phones, only for %1") : qsTr("Only on this computer, only for %1")).arg(Profiles.active.name || qsTr("you"))
                font.pixelSize: 18
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }

            Hints {
                anchors.right: parent.right
                anchors.rightMargin: 52
                y: 60
                showHome: false
                hints: root.hints
            }

            // The years, and the recap.
            Row {
                x: 68
                y: 156
                spacing: 12

                Repeater {
                    model: root.choices

                    Chip {
                        required property string modelData
                        required property int index

                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData || qsTr("All time")
                        fontSize: 17
                        selected: index === root.choice
                        focused: root.focusRow === 0 && index === root.choice

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.focusRow = 0;
                                root.which = parent.modelData;
                            }
                        }
                    }
                }
            }

            PillButton {
                anchors.right: parent.right
                anchors.rightMargin: 68
                y: 142
                visible: root.hasRecap
                primary: true
                fontSize: 19
                icon: "auto_awesome"
                button: ""
                text: qsTr("Your %1 recap").arg(root.which)
                focused: root.focusRow === 1
                onClicked: root.openRecap(root.which)
            }

            ScrollFade {
                view: flick
                // (Clear of the panel's round corners.)
                x: 56
                width: flick.width - 112
                base: panel.color
                atTop: true
            }

            ScrollFade {
                view: flick
                // (Clear of the panel's round corners.)
                x: 56
                width: flick.width - 112
                base: panel.color
            }

            Flickable {
                id: flick

                x: 0
                y: 226
                width: parent.width
                height: parent.height - y
                contentHeight: body.implicitHeight + 60
                clip: true
                interactive: false

                Behavior on contentY {
                    Anim {
                        type: Anim.DefaultSpatial
                    }
                }

                Column {
                    id: body

                    x: 68
                    width: parent.width - 136
                    spacing: 40

                    // ---------------------------------------- the big numbers
                    Row {
                        spacing: 20

                        Repeater {
                            model: [
                                { icon: "live_tv", value: Stats.duration(root.sum.watchSecs), label: root.sum.episodes || root.sum.moviesSeen ? qsTr("watching · %1, %2").arg(root.sum.episodes === 1 ? qsTr("1 episode") : qsTr("%1 episodes").arg(root.sum.episodes)).arg(root.sum.moviesSeen === 1 ? qsTr("1 movie") : qsTr("%1 movies").arg(root.sum.moviesSeen)) : qsTr("watching") },
                                { icon: "music_note", value: Stats.duration(root.sum.musicSecs), label: root.sum.songPlays ? qsTr("listening · %1").arg(root.plays(root.sum.songPlays)) : qsTr("listening") },
                                { icon: "sports_esports", value: Stats.duration(root.sum.gameSecs), label: root.sum.launches ? (root.sum.launches === 1 ? qsTr("playing · 1 launch") : qsTr("playing · %1 launches").arg(root.sum.launches)) : qsTr("playing") },
                                { icon: "tv", value: Stats.duration(root.sum.openSecs), label: root.sum.activeDays ? (root.sum.activeDays === 1 ? qsTr("in TV mode · 1 day") : qsTr("in TV mode · %1 days").arg(root.sum.activeDays)) : qsTr("in TV mode") }
                            ]

                            Rectangle {
                                required property var modelData

                                width: (body.width - 60) / 4
                                height: 168
                                radius: 28
                                color: Qt.alpha(Colours.palette.m3onSurface, 0.06)

                                Symbol {
                                    x: 28
                                    y: 26
                                    text: parent.modelData.icon
                                    size: 30
                                    fill: 1
                                    color: Colours.palette.m3primary
                                }

                                TText {
                                    x: 28
                                    y: 66
                                    width: parent.width - 56
                                    text: parent.modelData.value
                                    font.pixelSize: 40
                                    font.weight: 700
                                    // Long values ("under a minute") shrink to fit rather than being cut.
                                    fontSizeMode: Text.HorizontalFit
                                    minimumPixelSize: 26
                                    elide: Text.ElideRight
                                }

                                TText {
                                    x: 28
                                    y: 120
                                    width: parent.width - 56
                                    text: parent.modelData.label
                                    font.pixelSize: 17
                                    color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    TText {
                        visible: root.sum.empty
                        width: parent.width
                        text: root.which === "" ? qsTr("Nothing yet. Watch, listen or play something and it'll show up here.") : qsTr("Nothing in %1 yet. Watch, listen or play something and it'll show up here.").arg(root.which)
                        font.pixelSize: 21
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
                        wrapMode: Text.WordWrap
                    }

                    // ---------------------------------------- fun facts
                    Grid {
                        visible: root.facts.length > 0
                        columns: 2
                        columnSpacing: 20
                        rowSpacing: 14

                        Repeater {
                            model: root.facts

                            Rectangle {
                                required property var modelData

                                width: (body.width - 20) / 2
                                height: 76
                                radius: 22
                                color: Qt.alpha(Colours.palette.m3primary, 0.1)

                                Symbol {
                                    x: 24
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: parent.modelData.icon
                                    size: 26
                                    color: Colours.palette.m3primary
                                }

                                TText {
                                    x: 66
                                    width: parent.width - 90
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: parent.modelData.text
                                    font.pixelSize: 19
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    // ---------------------------------------- the tops
                    Row {
                        visible: !root.sum.empty
                        spacing: 24

                        Repeater {
                            model: [
                                { title: qsTr("Shows"), kind: "show", list: root.sum.shows, line: e => Stats.duration(e.s) },
                                { title: qsTr("Movies"), kind: "movie", list: root.sum.movies, line: e => e.f > 1 ? qsTr("watched %1").arg(root.times(e.f)) : Stats.duration(e.s) },
                                { title: qsTr("Songs"), kind: "song", list: root.sum.songs, line: e => e.p > 0 ? root.plays(e.p) : Stats.duration(e.s) },
                                { title: qsTr("Artists"), kind: "artist", list: root.sum.artists, line: e => Stats.duration(e.s) },
                                { title: qsTr("Games"), kind: "game", list: root.sum.games, line: e => e.s > 0 ? Stats.duration(e.s) : e.p === 1 ? qsTr("1 launch") : qsTr("%1 launches").arg(e.p) }
                            ].filter(c => c.list.length > 0)

                            Column {
                                id: col

                                required property var modelData

                                width: (body.width - 4 * 24) / 5
                                spacing: 14

                                TText {
                                    text: qsTr("TOP %1").arg(col.modelData.title.toUpperCase())
                                    font.pixelSize: 15
                                    font.weight: 600
                                    font.letterSpacing: 1.4
                                    color: Colours.palette.m3primary
                                }

                                Repeater {
                                    model: col.modelData.list.slice(0, 5)

                                    Item {
                                        id: entry

                                        required property var modelData
                                        required property int index
                                        readonly property bool square: col.modelData.kind === "song" || col.modelData.kind === "artist"

                                        width: col.width
                                        height: 78

                                        TText {
                                            width: 26
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: entry.index + 1
                                            font.pixelSize: 20
                                            font.weight: 700
                                            color: Qt.alpha(Colours.palette.m3onSurface, entry.index === 0 ? 0.9 : 0.45)
                                        }

                                        ClippingRectangle {
                                            id: thumb

                                            x: 30
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: entry.square ? 66 : 48
                                            height: entry.square ? 66 : 72
                                            radius: col.modelData.kind === "artist" ? 33 : 10
                                            color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                                            Image {
                                                anchors.fill: parent
                                                source: root.coverOf(col.modelData.kind, entry.modelData.id)
                                                fillMode: Image.PreserveAspectCrop
                                                sourceSize.width: 96
                                                asynchronous: true
                                            }
                                        }

                                        Column {
                                            x: thumb.x + thumb.width + 14
                                            width: parent.width - x
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 3

                                            TText {
                                                width: parent.width
                                                text: entry.modelData.t || entry.modelData.id
                                                font.pixelSize: 18
                                                font.weight: 600
                                                elide: Text.ElideRight
                                            }

                                            TText {
                                                width: parent.width
                                                text: col.modelData.kind === "song" && entry.modelData.a ? entry.modelData.a + " · " + col.modelData.line(entry.modelData) : col.modelData.line(entry.modelData)
                                                font.pixelSize: 15
                                                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---------------------------------------- the libraries, all time
                    Column {
                        width: parent.width
                        spacing: 18
                        visible: root.steam.count + root.atl.count > 0

                        TText {
                            text: qsTr("YOUR GAME LIBRARIES · ALL TIME")
                            font.pixelSize: 15
                            font.weight: 600
                            font.letterSpacing: 1.4
                            color: Colours.palette.m3primary
                        }

                        Row {
                            spacing: 20

                            Repeater {
                                model: [
                                    { name: "Steam", d: root.steam },
                                    { name: "ATLauncher", d: root.atl }
                                ].filter(x => x.d.count > 0)

                                Rectangle {
                                    id: lib

                                    required property var modelData

                                    width: (body.width - 20) / 2
                                    height: 200
                                    radius: 28
                                    color: Qt.alpha(Colours.palette.m3onSurface, 0.06)

                                    TText {
                                        x: 28
                                        y: 24
                                        text: lib.modelData.name
                                        font.pixelSize: 24
                                        font.weight: 700
                                    }

                                    TText {
                                        x: 28
                                        y: 60
                                        text: [lib.modelData.d.minutes ? qsTr("%1 h played").arg(Math.round(lib.modelData.d.minutes / 60).toLocaleString(Qt.locale(), "f", 0)) : "", lib.modelData.d.count === 1 ? qsTr("1 game") : qsTr("%1 games").arg(lib.modelData.d.count), qsTr("%1 installed").arg(lib.modelData.d.installed)].filter(x => x).join(" · ")
                                        font.pixelSize: 17
                                        color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                                    }

                                    Row {
                                        x: 28
                                        y: 100
                                        spacing: 16

                                        Repeater {
                                            model: lib.modelData.d.top

                                            Row {
                                                id: topGame

                                                required property var modelData

                                                spacing: 12

                                                ClippingRectangle {
                                                    width: 52
                                                    height: 78
                                                    radius: 10
                                                    color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                                                    Image {
                                                        anchors.fill: parent
                                                        source: root.art(topGame.modelData.cover ?? "")
                                                        fillMode: Image.PreserveAspectCrop
                                                        sourceSize.width: 104
                                                        asynchronous: true
                                                    }
                                                }

                                                Column {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: (lib.width - 56 - 32) / 3 - 64
                                                    spacing: 3

                                                    TText {
                                                        width: parent.width
                                                        text: topGame.modelData.title
                                                        font.pixelSize: 17
                                                        font.weight: 600
                                                        elide: Text.ElideRight
                                                    }

                                                    TText {
                                                        width: parent.width
                                                        text: topGame.modelData.playtime >= 120 ? qsTr("%1 h").arg(Math.round(topGame.modelData.playtime / 60).toLocaleString(Qt.locale(), "f", 0)) : Stats.duration(topGame.modelData.playtime * 60)
                                                        font.pixelSize: 15
                                                        color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
