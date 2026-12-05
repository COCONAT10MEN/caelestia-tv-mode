import QtQuick
import qs.services

TvPage {
    id: root

    property string section: ""

    TText {
        x: 96
        y: 200
        text: qsTr("Settings")
        font.pixelSize: 80
        font.weight: 700
    }
}
