import QtQuick
import QtQuick.Shapes

// Load only for the hovered surface. A shader gradient follows the pointer without a repaint timer.
Shape {
    id: light
    required property color tone
    required property real corner
    required property point position
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeWidth: -1
        fillGradient: RadialGradient {
            centerX: light.position.x; centerY: light.position.y
            focalX: centerX; focalY: centerY
            centerRadius: Math.min(100, light.width * 0.8)
            GradientStop { position: 0; color: light.tone }
            GradientStop { position: 1; color: Qt.alpha(light.tone, 0) }
        }
        PathRectangle { width: light.width; height: light.height; radius: light.corner }
    }
}
