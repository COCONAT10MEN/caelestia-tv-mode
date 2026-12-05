import QtQuick
import qs.services

TvPage {
    id: root

    signal play(var card)

    TText {
        x: 96
        y: 200
        text: qsTr("Search")
        font.pixelSize: 80
        font.weight: 700
    }
}
