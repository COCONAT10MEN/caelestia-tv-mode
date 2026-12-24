import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.services
import qs.components

// A year in TV mode, one card at a time: how long you spent, your top show, movie, song,
// artist and game, your biggest day, then everything on one card. The artwork of each
// card is the backdrop (and its colours). Right / A next, left back, B closes.
TvPage {
    id: root

    property string year: String(Stats.thisYear)
    property int index: 0
    readonly property var sum: Stats.summary(root.year)

    function art(p: string): string {
        return p ? (p.startsWith("/") ? "file://" + p : p) : "";
    }

    function plays(n: int): string {
        return n === 1 ? qsTr("1 play") : qsTr("%1 plays").arg(n);
    }

    readonly property var slides: {
        const s = root.sum, out = [];
        const show = s.shows[0], movie = s.movies[0], song = s.songs[0], artist = s.artists[0], game = s.games[0];
        const mediaOf = e => Media.view(e?.id ?? "");
        const songOf = e => Music.tracks.find(t => t.path === e?.id);
        const total = s.watchSecs + s.musicSecs + s.gameSecs;
        out.push({ kicker: qsTr("YOUR %1 IN TV MODE").arg(root.year), big: qsTr("Let's look back"), line: qsTr("What you watched, heard and played this year."), cover: "", art: root.art(mediaOf(show)?.backdrop ?? mediaOf(show)?.cover ?? Library.find(game?.id ?? "")?.hero ?? "") });
        out.push({ kicker: qsTr("ALL TOGETHER"), big: Stats.duration(total), line: [s.watchSecs ? qsTr("%1 watching").arg(Stats.duration(s.watchSecs)) : "", s.musicSecs ? qsTr("%1 listening").arg(Stats.duration(s.musicSecs)) : "", s.gameSecs ? qsTr("%1 playing").arg(Stats.duration(s.gameSecs)) : ""].filter(x => x).join(" · "), cover: "", art: "" });
        if (show)
            out.push({ kicker: qsTr("YOUR TOP SHOW"), big: show.t, line: qsTr("%1 · %2 episodes").arg(Stats.duration(show.s)).arg(show.p), cover: root.art(mediaOf(show)?.cover ?? ""), art: root.art(mediaOf(show)?.backdrop ?? "") });
        if (movie)
            out.push({ kicker: qsTr("YOUR TOP MOVIE"), big: movie.t, line: movie.f > 1 ? qsTr("You watched it %1 times").arg(movie.f) : Stats.duration(movie.s), cover: root.art(mediaOf(movie)?.cover ?? ""), art: root.art(mediaOf(movie)?.backdrop ?? "") });
        if (song)
            out.push({ kicker: qsTr("YOUR SONG OF THE YEAR"), big: song.t, line: [song.a, root.plays(song.p)].filter(x => x).join(" · "), cover: root.art(songOf(song)?.cover ?? ""), square: true, art: "" });
        if (artist && s.musicSecs > 0)
            out.push({ kicker: qsTr("YOUR TOP ARTIST"), big: artist.t, line: qsTr("%1 · %2% of your listening").arg(Stats.duration(artist.s)).arg(Math.round(artist.s / s.musicSecs * 100)), cover: root.art(Music.tracks.find(t => t.artist === artist.t && t.cover)?.cover ?? ""), square: true, round: true, art: "" });
        if (game && game.s > 0)
            out.push({ kicker: qsTr("YOUR TOP GAME"), big: game.t, line: Stats.duration(game.s), cover: root.art(Library.find(game.id)?.cover ?? ""), art: root.art(Library.find(game.id)?.hero ?? "") });
        if (s.busiest)
            out.push({ kicker: qsTr("YOUR BIGGEST DAY"), big: Qt.formatDate(new Date(s.busiest.day + "T12:00:00"), "MMMM d"), line: (s.activeDays === 1 ? qsTr("%1 in one day").arg(Stats.duration(s.busiest.s)) : qsTr("%1 in one day · you came back on %2 days").arg(Stats.duration(s.busiest.s)).arg(s.activeDays)), cover: "", art: "" });
        out.push({ kicker: qsTr("THAT WAS %1").arg(root.year), big: "", line: "", cover: "", art: out[0].art, wrap: true });
        return out;
    }
    readonly property var slide: root.slides[root.index] ?? null
    readonly property bool last: root.index >= root.slides.length - 1

    // Each card's own artwork (a song's cover for a song), else none.
    backdrop: root.slide?.art || root.slide?.cover || ""
    hints: [{ button: "accept", label: root.last ? qsTr("Done") : qsTr("Next") }, { button: "back", label: qsTr("Close") }]

    Component.onCompleted: {
        if (root.year === String(Stats.thisYear))
            Stats.markRecapSeen();
    }

    function go(step: int): void {
        const i = root.index + step;
        if (i < 0 || swap.running)
            return;
        if (i >= root.slides.length) {
            root.closed();
            return;
        }
        swap.to = i;
        swap.dir = step;
        swap.restart();
    }

    SequentialAnimation {
        id: swap

        property int to: 0
        property int dir: 1

        ParallelAnimation {
            NumberAnimation {
                target: body
                property: "opacity"
                to: 0
                duration: 140
                easing.type: Easing.InQuad
            }
            NumberAnimation {
                target: body
                property: "shift"
                to: -40 * swap.dir
                duration: 140
                easing.type: Easing.InQuad
            }
        }
        ScriptAction {
            script: {
                root.index = swap.to;
                body.shift = 60 * swap.dir;
            }
        }
        ParallelAnimation {
            NumberAnimation {
                target: body
                property: "opacity"
                to: 1
                duration: 360
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: body
                property: "shift"
                to: 0
                duration: 420
                easing.type: Easing.OutCubic
            }
        }
    }

    function nav(a: string): bool {
        switch (a) {
        case "right":
        case "accept":
            root.go(1);
            return true;
        case "left":
            root.go(-1);
            return true;
        case "up":
        case "down":
            return true;
        }
        return false;
    }

    // Where you are.
    Row {
        x: 160
        y: 132
        spacing: 10

        Repeater {
            model: root.slides.length

            Rectangle {
                required property int index

                width: (1600 - 10 * (root.slides.length - 1)) / root.slides.length
                height: 6
                radius: 3
                color: index <= root.index ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.2)

                Behavior on color {
                    CAnim {}
                }
            }
        }
    }

    Item {
        id: body

        property real shift: 0

        x: shift
        width: parent.width
        height: parent.height

        // One thing at a time.
        Item {
            visible: !(root.slide?.wrap ?? false)
            anchors.fill: parent

            Column {
                x: 160
                width: root.slide?.cover ? 900 : 1500
                anchors.verticalCenter: parent.verticalCenter
                spacing: 22

                TText {
                    text: root.slide?.kicker ?? ""
                    font.pixelSize: 22
                    font.weight: 700
                    font.letterSpacing: 3
                    color: Colours.palette.m3primary
                }

                TText {
                    width: parent.width
                    text: root.slide?.big ?? ""
                    font.pixelSize: (root.slide?.big ?? "").length > 22 ? 76 : 112
                    font.weight: 800
                    lineHeight: 0.95
                    wrapMode: Text.WordWrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }

                TText {
                    width: parent.width
                    text: root.slide?.line ?? ""
                    font.pixelSize: 30
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
                    wrapMode: Text.WordWrap
                }
            }

            Item {
                visible: !!root.slide?.cover
                x: 1760 - width
                anchors.verticalCenter: parent.verticalCenter
                width: root.slide?.square ? 520 : 400
                height: root.slide?.square ? 520 : 600

                RectangularShadow {
                    anchors.fill: parent
                    radius: root.slide?.round ? width / 2 : 32
                    offset.y: 24
                    blur: 60
                    color: Qt.rgba(0, 0, 0, 0.55)
                }

                ClippingRectangle {
                    anchors.fill: parent
                    radius: root.slide?.round ? width / 2 : 32
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.1)

                    Image {
                        anchors.fill: parent
                        source: root.slide?.cover ?? ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 640
                        asynchronous: true
                    }
                }
            }
        }

        // Everything on one card.
        Item {
            visible: root.slide?.wrap ?? false
            anchors.fill: parent

            TText {
                x: 160
                y: 170
                text: root.slide?.kicker ?? ""
                font.pixelSize: 22
                font.weight: 700
                font.letterSpacing: 3
                color: Colours.palette.m3primary
            }

            TText {
                x: 160
                y: 214
                text: Stats.duration(root.sum.watchSecs + root.sum.musicSecs + root.sum.gameSecs)
                font.pixelSize: 96
                font.weight: 800
            }

            Grid {
                x: 160
                y: 380
                columns: 3
                columnSpacing: 40
                rowSpacing: 34

                Repeater {
                    model: [
                        { label: qsTr("Top show"), value: root.sum.shows[0]?.t },
                        { label: qsTr("Top movie"), value: root.sum.movies[0]?.t },
                        { label: qsTr("Song of the year"), value: root.sum.songs[0]?.t },
                        { label: qsTr("Top artist"), value: root.sum.artists[0]?.t },
                        { label: qsTr("Top game"), value: root.sum.games.find(g => g.s > 0)?.t },
                        { label: qsTr("Days in TV mode"), value: root.sum.activeDays ? String(root.sum.activeDays) : "" }
                    ].filter(x => x.value)

                    Column {
                        required property var modelData

                        width: 500
                        spacing: 8

                        TText {
                            text: parent.modelData.label.toUpperCase()
                            font.pixelSize: 17
                            font.weight: 600
                            font.letterSpacing: 1.6
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
                        }

                        TText {
                            width: parent.width
                            text: parent.modelData.value
                            font.pixelSize: 36
                            font.weight: 700
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            TText {
                x: 160
                y: 820
                text: qsTr("It's all in Stats, in your picture's menu, any time.")
                font.pixelSize: 22
                color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
            }
        }
    }
}
