import QtQuick

// An icon that may be a picture: a plugin's own (a file path), or a Material Symbols
// name like everywhere else.
Item {
    id: root

    property string icon
    property real size: 24
    property real fill: 0
    property color color: sym.color
    readonly property bool picture: icon.startsWith("/")

    implicitWidth: picture ? size : sym.implicitWidth
    implicitHeight: size

    Symbol {
        id: sym

        anchors.centerIn: parent
        visible: !root.picture
        text: root.picture ? "" : root.icon
        size: root.size
        fill: root.fill
        color: root.color
    }

    Image {
        anchors.fill: parent
        visible: root.picture
        source: root.picture ? "file://" + root.icon : ""
        sourceSize: Qt.size(Math.ceil(root.size * 2), Math.ceil(root.size * 2))
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true
        mipmap: true
    }
}
