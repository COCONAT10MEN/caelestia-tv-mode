import QtQuick
import QtQuick.Shapes

// A 2 px dashed rounded outline.
Shape {
    id: root

    property real radius: 20
    property color color: "white"

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeWidth: 2
        strokeColor: root.color
        strokeStyle: ShapePath.DashLine
        dashPattern: [4, 3]
        fillColor: "transparent"

        PathRectangle {
            x: 1
            y: 1
            width: root.width - 2
            height: root.height - 2
            radius: root.radius
        }
    }
}
