import QtQuick
import QtQuick.Controls

Slider {
    id: slider
    property color accent: Window.window?.accent ?? "#c9c5ff"
    property color ink: "#f5f3f1"
    // A position that cannot be changed is still worth seeing.
    property bool showsWhenDisabled: false
    // For a position that moves by itself: it holds still while dragged, and only the final place is reported.
    // Without live updates `moved` arrives before the value does, so it cannot be used for this.
    property real follows: -1
    // A hairline whose handle appears only under the pointer.
    property bool slim: false
    signal chosen(real target)
    property real picked: -1
    Binding on value { when: slider.follows >= 0 && !slider.pressed; value: slider.follows; restoreMode: Binding.RestoreNone }
    onValueChanged: if (pressed) picked = value
    onMoved: if (!pressed) chosen(value)
    onPressedChanged: {
        if (!pressed && picked >= 0) chosen(picked)
        picked = -1
    }
    leftPadding: 2
    rightPadding: 2
    hoverEnabled: true

    background: GlowBar {
        x: slider.leftPadding
        y: slider.topPadding + (slider.availableHeight - height) / 2
        width: slider.availableWidth
        height: slider.slim ? (slider.hovered || slider.pressed ? 4 : 2.5) : 4
        shines: !slider.slim
        tone: slider.accent
        lit: slider.enabled || slider.showsWhenDisabled
        animated: false
        progress: slider.visualPosition
    }
    handle: Rectangle {
        x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
        y: slider.topPadding + (slider.availableHeight - height) / 2
        width: slider.slim ? 10 : 13
        visible: !slider.slim || slider.enabled && (slider.hovered || slider.pressed || slider.activeFocus)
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
