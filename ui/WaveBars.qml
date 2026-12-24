import QtQuick

// A small moving sign that something is playing. It is decoration, not a measurement of the sound.
Row {
    id: wave
    property bool running: false
    property color tone: "#f5f3f1"
    spacing: 1.5
    property real phase: 0
    Timer {
        interval: 80
        repeat: true
        running: wave.running && wave.visible
        onTriggered: wave.phase += 0.55
    }
    Repeater {
        model: 4
        Rectangle {
            id: bar
            required property int index
            width: 2
            radius: 1
            height: wave.running ? 7.5 + 4.5 * Math.sin(wave.phase * [1, 1.6, 1.25, 0.8][index] + index * 1.7) : 5
            color: wave.tone
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
