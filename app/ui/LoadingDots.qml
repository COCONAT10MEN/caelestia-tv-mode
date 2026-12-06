import QtQuick
import qs.services

// Three dots pulsing in the primary colour.
Row {
    id: root

    spacing: 14

    Repeater {
        model: 3

        Rectangle {
            id: dot

            required property int index

            width: 18
            height: 18
            radius: 9
            color: Colours.palette.m3primary
            opacity: 0.3

            SequentialAnimation on opacity {
                loops: Animation.Infinite
                running: root.visible && TvState.onScreen

                PauseAnimation {
                    duration: dot.index * 160
                }
                NumberAnimation {
                    to: 1
                    duration: 380
                    easing.type: Easing.OutQuad
                }
                NumberAnimation {
                    to: 0.3
                    duration: 380
                    easing.type: Easing.InQuad
                }
                PauseAnimation {
                    duration: (2 - dot.index) * 160
                }
            }
        }
    }
}
