import QtQuick
import "AmbientTime.js" as AmbientTime

// A single non-animated overlay. The underlying video or synthetic scene remains unchanged.
Rectangle {
    id: tint
    property bool tintEnabled: false
    property bool playing: true
    property bool surfaceVisible: true
    property var timeSource: function() { return new Date() }
    readonly property bool ticking: AmbientTime.shouldTick(tintEnabled, playing, surfaceVisible && visible)
    readonly property bool scheduled: alarm.running
    property bool ready: false
    property var phaseStyle: AmbientTime.phaseAt(null)
    visible: tintEnabled
    color: phaseStyle.color
    opacity: tintEnabled ? phaseStyle.opacity : 0

    function refresh() {
        if (!ticking) return
        const now = timeSource()
        phaseStyle = AmbientTime.phaseAt(now)
        alarm.interval = AmbientTime.delayUntilUpdate(now)
        alarm.restart()
    }
    function follow() {
        if (ticking) refresh()
        else alarm.stop()
    }
    onTickingChanged: if (ready) follow()
    Component.onCompleted: { ready = true; follow() }
    Timer {
        id: alarm
        repeat: false
        interval: 3600000
        onTriggered: tint.refresh()
    }
}
