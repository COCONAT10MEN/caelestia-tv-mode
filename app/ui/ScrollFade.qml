import QtQuick

// More above or below in a list on a solid panel: its rows fade out into the panel at
// that edge instead of being cut. Goes beside the list, after it.
Rectangle {
    id: root

    required property Flickable view
    required property color base
    // At the list's top edge rather than its bottom.
    property bool atTop: false

    x: view.x
    y: atTop ? view.y : view.y + view.height - height
    z: 2
    width: view.width
    height: atTop ? 56 : 72
    opacity: (atTop ? view.contentY > view.originY - view.topMargin + 4 : view.contentY + view.height < view.originY + view.contentHeight + view.bottomMargin - 2) ? 1 : 0
    gradient: Gradient {
        GradientStop {
            position: root.atTop ? 1 : 0
            color: Qt.alpha(root.base, 0)
        }
        GradientStop {
            position: root.atTop ? 0 : 1
            color: root.base
        }
    }

    Behavior on opacity {
        NumberAnimation {
            duration: 160
        }
    }
}
