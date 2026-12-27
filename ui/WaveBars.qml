import QtQuick
import "."

// Decorative envelope. The playhead is real, the amplitudes do not sample system audio.
Item {
    id: wave
    property bool running: false
    property color tone: Look.ink
    property real progress: 1
    property bool compact: false
    readonly property int count: compact ? 4 : Math.max(1, Math.min(80, Math.floor(width / Look.unit)))
    readonly property real pitch: width / count
    readonly property bool animating: visible && running && width > 0 && height > 0
        && !Look.motionOff && (Window.window?.visible ?? false)
    property real phase: 0
    Timer {
        interval: 50
        repeat: true
        running: wave.animating
        onTriggered: wave.phase = (wave.phase + 0.16) % (Math.PI * 2)
    }
    Repeater {
        model: wave.count
        Rectangle {
            required property int index
            readonly property real at: (index + 0.5) / wave.count
            readonly property real envelope: 0.48 + 0.25 * Math.sin(index * 0.41) + 0.18 * Math.cos(index * 1.57)
            readonly property real amplitude: wave.compact ? 0.58 + 0.32 * Math.sin(index * 1.68 + wave.phase * 2)
                : envelope + 0.16 * Math.sin(wave.phase * 2 - index * 0.59) + 0.1 * Math.cos(wave.phase + index * 0.28)
            width: Math.max(1, Math.min(wave.pitch * 0.64, 4))
            height: Math.min(wave.height, Math.max(2, wave.height * amplitude))
            x: at * wave.width - width / 2
            anchors.verticalCenter: parent.verticalCenter
            radius: width / 2
            color: at <= wave.progress ? wave.tone : Qt.alpha(Look.ink, 0.29)
            Behavior on height { enabled: wave.animating; NumberAnimation { duration: 50 } }
        }
    }
}
