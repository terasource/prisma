import QtQuick
import "."

// The last 1.92 seconds of output peaks. Track position only controls the tint.
Item {
    id: wave
    property bool running: false
    property color tone: Look.ink
    property color ink: Look.ink
    property real progress: 1
    property bool compact: false
    readonly property var meter: typeof prizmaOutputMeter === "undefined" ? null : prizmaOutputMeter
    readonly property int count: compact ? 4 : Math.max(1, Math.min(48, Math.floor(width / Look.unit)))
    readonly property real pitch: width / count
    readonly property bool animating: visible && running && width > 0 && height > 0
        && !Look.motionOff && (Window.window?.visible ?? false)
    // Keep the displayed output peaks for a paused seek bar. The final
    // listener detaches and clears the shared meter; that is not new audio.
    // Compact activity glyphs and reduced motion still use their flat state.
    property string sampleIdentity: ""
    property var storedLevels: []
    readonly property var levels: animating || (!compact && !Look.motionOff && visible) ? storedLevels : []
    function rememberLevels() {
        storedLevels = Array.from(meter?.levels ?? []).slice(-48)
    }
    function subscribe() {
        if (!meter) return
        if (animating && !storedLevels.length) rememberLevels()
        meter.listen(wave, animating)
    }
    onSampleIdentityChanged: storedLevels = []
    onAnimatingChanged: subscribe()
    Component.onCompleted: subscribe()
    Connections {
        target: wave.meter
        enabled: wave.animating
        function onLevelsChanged() {
            if (wave.animating) wave.rememberLevels()
        }
    }
    function amplitude(index) {
        return levels[levels.length - count + index] ?? 0
    }
    Rectangle {
        visible: !wave.compact && !wave.levels.length
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 2
        radius: 1
        color: Qt.alpha(wave.ink, 0.22)
        Rectangle { width: parent.width * wave.progress; height: 2; radius: 1; color: wave.tone }
    }
    Repeater {
        model: wave.count
        Rectangle {
            required property int index
            readonly property real at: (index + 0.5) / wave.count
            visible: wave.compact || wave.levels.length > 0
            width: Math.max(1, Math.min(wave.pitch * 0.62, 5))
            height: Math.min(wave.height, Math.max(2, wave.height * wave.amplitude(index)))
            x: at * wave.width - width / 2
            anchors.verticalCenter: parent.verticalCenter
            radius: width / 2
            color: at <= wave.progress ? wave.tone : Qt.alpha(wave.ink, 0.32)
            Behavior on height { enabled: wave.animating; NumberAnimation { duration: 38 } }
        }
    }
}
