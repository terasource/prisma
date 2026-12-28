import QtQuick
import "."
import QtQuick.Controls

Slider {
    id: slider
    property color accent: Window.window?.accent ?? "#c9c5ff"
    property color ink: Look.ink
    property color trackTone: "#39393c"
    // A position that cannot be changed is still worth seeing.
    property bool showsWhenDisabled: false
    // For a position that moves by itself: it holds still while dragged, and only the final place is reported.
    // Without live updates `moved` arrives before the value does, so it cannot be used for this.
    property real follows: -1
    // A hairline whose handle appears only under the pointer.
    property bool slim: false
    property bool waveform: false
    property string waveformIdentity: ""
    property bool playing: false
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

    Loader {
        active: slider.waveform && slider.visible
        x: slider.leftPadding
        width: slider.availableWidth
        height: Math.max(0, slider.height - 2)
        anchors.verticalCenter: parent.verticalCenter
        sourceComponent: WaveBars {
            objectName: slider.objectName + "Wave"
            running: slider.playing && !(slider.Window.window?.session?.muted ?? false)
            tone: slider.accent
            ink: slider.ink
            progress: slider.visualPosition
            sampleIdentity: slider.waveformIdentity
        }
    }
    background: GlowBar {
        visible: !slider.waveform
        x: slider.leftPadding
        y: slider.topPadding + (slider.availableHeight - height) / 2
        width: slider.availableWidth
        height: slider.slim ? (slider.hovered || slider.pressed ? 4 : 2.5) : 4
        shines: false
        tone: slider.accent
        color: slider.trackTone
        lit: slider.enabled || slider.showsWhenDisabled
        animated: false
        progress: slider.visualPosition
    }
    // A narrow bar, as on a mixing desk.
    handle: Rectangle {
        x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
        y: slider.topPadding + (slider.availableHeight - height) / 2
        width: slider.slim ? 4 : 5
        height: slider.slim ? 11 : 16
        radius: width / 2
        visible: (!slider.slim && !slider.waveform) || slider.enabled && (slider.hovered || slider.pressed || slider.activeFocus)
        color: slider.enabled || slider.showsWhenDisabled ? slider.ink : Look.quiet
        border.width: 0
        scale: slider.pressed ? 1.2 : slider.hovered || slider.visualFocus ? 1.1 : 1
        Behavior on scale { NumberAnimation { duration: Look.time(110) } }
    }
}
