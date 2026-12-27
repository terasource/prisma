import QtQuick
import QtQuick.Shapes

// The colours of a cover, spread softly over the whole island.
Shape {
    id: backdrop
    property var colors: []
    property real cornerRadius: 24
    property bool attached: false
    readonly property bool ready: colors.length === 4
    preferredRendererType: Shape.CurveRenderer
    // Preserve readable white text even when the host wears a light theme.
    // The radial pools tint one opaque, dark surface rather than exposing
    // bright gaps in the wallpaper or theme behind them.
    ShapePath {
        strokeWidth: -1
        fillColor: "#171820"
        PathRectangle {
            width: backdrop.width
            height: backdrop.height
            radius: Math.min(backdrop.cornerRadius, backdrop.width / 2, backdrop.height / 2)
            topLeftRadius: backdrop.attached ? 0 : radius
            topRightRadius: topLeftRadius
        }
    }
    component Pool: ShapePath {
        id: pool
        required property real fx
        required property real fy
        required property color tone
        property real reach: Math.max(1, backdrop.width * 0.62)
        strokeWidth: -1
        fillGradient: RadialGradient {
            centerX: backdrop.width * pool.fx; centerY: backdrop.height * pool.fy
            focalX: centerX; focalY: centerY
            centerRadius: pool.reach
            GradientStop { position: 0; color: pool.tone }
            GradientStop { position: 0.5; color: Qt.alpha(pool.tone, 0.55) }
            GradientStop { position: 1; color: Qt.alpha(pool.tone, 0) }
        }
        PathRectangle {
            width: backdrop.width
            height: backdrop.height
            radius: Math.min(backdrop.cornerRadius, backdrop.width / 2, backdrop.height / 2)
            topLeftRadius: backdrop.attached ? 0 : radius
            topRightRadius: topLeftRadius
        }
    }
    Pool { fx: 0.12; fy: 0.05; tone: backdrop.colors[0] ?? "#000000" }
    Pool { fx: 0.92; fy: 0.0; tone: backdrop.colors[1] ?? "#000000" }
    Pool { fx: 0.05; fy: 1.0; tone: backdrop.colors[2] ?? "#000000" }
    Pool { fx: 0.88; fy: 1.05; tone: backdrop.colors[3] ?? "#000000" }
}
