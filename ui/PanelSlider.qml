import QtQuick
import QtQuick.Controls

Slider {
    id: slider
    property color accent: Window.window?.accent ?? "#c9c5ff"
    property color ink: "#f5f3f1"
    leftPadding: 2
    rightPadding: 2
    hoverEnabled: true

    background: GlowBar {
        x: slider.leftPadding
        y: slider.topPadding + (slider.availableHeight - height) / 2
        width: slider.availableWidth
        height: 4
        tone: slider.accent
        lit: slider.enabled
        animated: false
        progress: slider.visualPosition
    }
    handle: Rectangle {
        x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
        y: slider.topPadding + (slider.availableHeight - height) / 2
        width: 13
        height: width
        radius: width / 2
        color: slider.enabled ? slider.ink : "#626168"
        border.width: slider.activeFocus ? 2 : 0
        border.color: slider.accent
        scale: slider.pressed ? 1.15 : slider.hovered ? 1.06 : 1
        Behavior on scale { NumberAnimation { duration: 110 } }
        Halo {
            tone: slider.accent
            cornerRadius: parent.radius
            strength: !slider.enabled ? 0 : (Window.window?.glow ?? 0) * (slider.pressed ? 2.2 : slider.hovered ? 1.5 : 0.9)
            spread: 7
        }
    }
}
