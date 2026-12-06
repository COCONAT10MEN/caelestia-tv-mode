import QtQuick
import Quickshell.Widgets
import qs.services

// A profile's picture: your KDE account picture for your own profile, else a colour
// with an icon or the first letter of the name. Also used for Steam accounts
// (`picture` set to the Steam avatar).
Item {
    id: root

    property var profile: null
    property real size: 52
    property bool instant: false
    property string picture: profile?.picture ?? ""
    property string name: profile?.name ?? ""
    property string icon: profile?.icon ?? ""
    property color colour: profile ? Profiles.colourOf(profile) : Colours.palette.m3primary
    readonly property bool hasPicture: picture !== "" && img.status === Image.Ready

    implicitWidth: size
    implicitHeight: size

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: root.colour
    }

    ClippingRectangle {
        anchors.fill: parent
        radius: width / 2
        color: "transparent"
        visible: root.hasPicture

        Image {
            id: img

            anchors.fill: parent
            source: root.picture
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: Math.ceil(root.size * TvState.pixelScale)
            sourceSize.height: Math.ceil(root.size * TvState.pixelScale)
            // Loaded right away where it has to show at once (a picture in flight).
            asynchronous: !root.instant
            cache: false
        }
    }

    Symbol {
        anchors.centerIn: parent
        visible: !root.hasPicture && root.icon !== ""
        text: root.icon
        fill: 1
        size: Math.round(root.size * 0.52)
        color: "#1b1b1f"
    }

    TText {
        anchors.centerIn: parent
        visible: !root.hasPicture && root.icon === ""
        text: (root.name || "?").charAt(0).toUpperCase()
        font.pixelSize: Math.round(root.size * 0.44)
        font.weight: 700
        color: "#1b1b1f"
    }
}
