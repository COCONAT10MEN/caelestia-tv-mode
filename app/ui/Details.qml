import QtQuick
import qs.services
import qs.components

// The focused cover's details, in the panel beside a grid: chips (kind, source), the
// title, a line of details and the description.
Column {
    id: root

    property var card: null
    property int descriptionLines: 4

    spacing: 14

    Row {
        spacing: 10

        Chip {
            visible: text !== ""
            text: root.card?.kind ?? ""
            accent: true
            fontSize: 14
        }

        Chip {
            visible: text !== ""
            text: root.card?.sourceLabel ?? ""
            fontSize: 14
        }
    }

    TText {
        width: parent.width
        animate: true
        text: root.card?.title ?? ""
        font.pixelSize: 48
        font.weight: 700
        font.letterSpacing: -1
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    TText {
        width: parent.width
        visible: text !== ""
        animate: true
        text: root.card?.meta ?? ""
        font.pixelSize: 20
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        color: Qt.alpha(Colours.palette.m3onSurface, 0.78)
    }

    TText {
        width: parent.width
        visible: text !== ""
        animate: true
        text: root.card?.description ?? ""
        font.pixelSize: 19
        lineHeight: 1.4
        wrapMode: Text.Wrap
        maximumLineCount: root.descriptionLines
        elide: Text.ElideRight
        color: Qt.alpha(Colours.palette.m3onSurface, 0.82)
    }
}
