import QtQuick

// More above or below in a list over a picture: its rows fade out at that edge instead of
// being cut (on a solid panel, ScrollFade is lighter). In the list:
//   layer.enabled: true
//   layer.textureSize: Qt.size(Math.ceil(width * TvState.pixelScale), Math.ceil(height * TvState.pixelScale))
//   layer.effect: EdgeFade { view: theList }
ShaderEffect {
    id: root

    required property Flickable view
    property real fadeTop: view.contentY > view.originY - view.topMargin + 4 ? 56 / Math.max(56, view.height) : 0
    property real fadeBottom: view.contentY + view.height < view.originY + view.contentHeight + view.bottomMargin - 2 ? 72 / Math.max(72, view.height) : 0

    fragmentShader: Qt.resolvedUrl("shaders/edgefade.frag.qsb")

    Behavior on fadeTop {
        NumberAnimation {
            duration: 160
        }
    }

    Behavior on fadeBottom {
        NumberAnimation {
            duration: 160
        }
    }
}
