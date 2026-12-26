import QtQuick
import "."
import QtQuick.Shapes

// An empty place that waits for something.
Shape {
    id: box
    property real corner: 16
    property color tone: "#4a4a4e"
    property bool lit: false
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeWidth: box.lit ? 1.8 : 1.4
        strokeColor: box.lit ? "#f0efea" : box.tone
        strokeStyle: ShapePath.DashLine
        dashPattern: [4, 3.2]
        fillColor: box.lit ? Look.card : "transparent"
        PathRectangle { x: 1; y: 1; width: Math.max(1, box.width - 2); height: Math.max(1, box.height - 2); radius: Look.corner(box.corner) }
    }
}
