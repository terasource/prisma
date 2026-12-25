import QtQuick

// A level or progress line whose filled part gives off light.
Rectangle {
    id: bar
    property real progress: 0
    property color tone: Window.window?.accent ?? "#c9c5ff"
    property bool lit: true
    property bool animated: true
    property bool shines: true
    readonly property real glow: Window.window?.glow ?? 0

    implicitHeight: 4
    radius: height / 2
    color: "#24ffffff"

    Rectangle {
        id: fill
        width: Math.max(0, Math.min(1, bar.progress)) * bar.width
        height: bar.height
        radius: bar.radius
        visible: bar.lit && width > 0.5
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.darker(bar.tone, 1.35) }
            GradientStop { position: 1; color: Qt.lighter(bar.tone, 1.08) }
        }
        Behavior on width {
            enabled: bar.animated
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }
        Halo { tone: bar.tone; cornerRadius: bar.radius; strength: bar.shines ? 0.95 * bar.glow : 0; spread: 6; }
    }
}
