import QtQuick
import QtQuick.Controls

// Follow the pointer every frame. Limit hardware writes during a drag and
// always commit the last position before returning to device feedback.
Slider {
    id: level
    property int reading: 0
    property bool commitOnRelease: false
    property int pending: -1
    signal adjusted(int percent)
    from: 0; to: 100; stepSize: 1
    padding: 0
    hoverEnabled: true
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    Binding on value { when: !level.pressed && level.pending < 0; value: Math.max(level.from, Math.min(100, level.reading)); restoreMode: Binding.RestoreNone }
    function send() {
        if (pending < 0) return
        adjusted(pending)
        pending = -1
    }
    onMoved: {
        pending = Math.round(value)
        if (commitOnRelease) {
            sending.stop()
            if (!pressed) send()
        } else if (!pressed || !sending.running) {
            send()
            sending.restart()
        }
    }
    onPressedChanged: if (!pressed) send()
    Timer { id: sending; interval: level.commitOnRelease ? 145 : 50; onTriggered: level.send() }
    WheelHandler {
        onWheel: event => {
            if (!event.angleDelta.y || level.pressed) return
            const base = level.pending >= 0 ? level.pending : level.reading
            const next = Math.max(level.from, Math.min(100, base + (event.angleDelta.y > 0 ? 5 : -5)))
            if (!level.commitOnRelease) { level.adjusted(next); return }
            level.pending = next
            level.value = next
            sending.restart()
        }
    }
}
