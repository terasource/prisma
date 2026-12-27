pragma ComponentBehavior: Bound
import QtQuick

// A deliberately small, deterministic decoration. It is not a weather report.
Item {
    id: layer
    property string effect: "off"
    property bool playing: true
    property bool surfaceVisible: true
    readonly property bool rain: effect === "rain"
    readonly property bool snow: effect === "snow"
    property double expiresAt: 0
    property double currentTime: Date.now()
    readonly property bool validExpiry: expiresAt === 0
        || (Number.isFinite(expiresAt) && expiresAt > currentTime && expiresAt - currentTime <= 1800000)
    readonly property bool scheduled: playing && surfaceVisible && validExpiry && (rain || snow)
    onExpiresAtChanged: currentTime = Date.now()
    onPlayingChanged: currentTime = Date.now()
    onSurfaceVisibleChanged: currentTime = Date.now()
    onEffectChanged: currentTime = Date.now()
    readonly property int particleCount: scheduled ? (rain ? 26 : 18) : 0
    property int phase: 0
    clip: true
    visible: particleCount > 0
    Timer {
        running: layer.scheduled
        repeat: true
        interval: 40
        onTriggered: {
            if (layer.expiresAt !== 0) layer.currentTime = Date.now()
            layer.phase = (layer.phase + 1) % 12000
        }
    }
    Repeater {
        model: layer.particleCount
        delegate: Rectangle {
            required property int index
            readonly property real offset: ((index * 71 + 13) % 101) / 101
            readonly property real progress: ((index * 137 + layer.phase * (layer.rain ? 11 : 2 + index % 3)) % 1200) / 1200
            x: (offset * (layer.width + 30) + (layer.rain ? -progress * 20 : Math.sin(progress * 6.28 + index) * 10)) - 12
            y: progress * (layer.height + 24) - 12
            width: layer.rain ? 1.4 : 2 + index % 3
            height: layer.rain ? 12 + index % 8 : width
            radius: width / 2
            rotation: layer.rain ? 12 : 0
            color: layer.rain ? "#b5d8f1" : "#fff8ed"
            opacity: 0.2 + (index % 5) * 0.07
            antialiasing: true
        }
    }
}
