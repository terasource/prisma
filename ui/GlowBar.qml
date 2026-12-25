import QtQuick
import "."

// A level or progress line.
Rectangle {
    id: bar
    property real progress: 0
    property color tone: Window.window?.accent ?? "#c9c5ff"
    property bool lit: true
    property bool animated: true
    property bool shines: false // Kept for callers; bars are flat.

    implicitHeight: 4
    radius: height / 2
    color: "#39393c"

    Rectangle {
        id: fill
        width: Math.max(0, Math.min(1, bar.progress)) * bar.width
        height: bar.height
        radius: bar.radius
        visible: bar.lit && width > 0.5
        color: bar.tone
        Behavior on width {
            enabled: bar.animated
            NumberAnimation { duration: Look.time(180); easing.type: Easing.OutCubic }
        }
    }
}
