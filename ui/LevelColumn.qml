import QtQuick
import "."
import QtQuick.Controls

// A tall level that fills with white from below.
Slider {
    id: level
    property string symbol: "volume"
    property int reading: 0
    signal adjusted(int percent)
    orientation: Qt.Vertical
    from: 0; to: 100; stepSize: 1
    padding: 0
    hoverEnabled: true
    opacity: enabled ? 1 : 0.4
    readonly property real share: Math.max(0, Math.min(1, value / 100))
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    Binding on value { when: !level.pressed && !sending.running; value: Math.max(level.from, Math.min(100, level.reading)); restoreMode: Binding.RestoreNone }
    onMoved: if (!sending.running) sending.start()
    Timer { id: sending; interval: 110; onTriggered: level.adjusted(Math.round(level.value)) }
    WheelHandler { onWheel: event => level.adjusted(Math.max(level.from, Math.min(100, level.reading + (event.angleDelta.y > 0 ? 5 : -5)))) }
    background: Rectangle {
        radius: Look.corner(18)
        color: level.hovered ? Look.raised : Look.card
        border.width: level.visualFocus ? 1.5 : 0
        border.color: "#f2f1ec"
        Item {
            // The fill keeps the round corners of the column at every height.
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: parent.height * level.share
            clip: true
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: level.height
                radius: Look.corner(18)
                color: "#f0efea"
            }
        }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 11 }
            text: Math.round(level.value) + "%"
            color: level.share > 0.88 ? "#1a1a1c" : "#f2f1ec"
            font { family: Look.family; pixelSize: Look.type(11); weight: Font.Medium; features: ({ "tnum": 1 }) }
        }
        SymbolIcon {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 12 }
            width: 19; height: 19
            name: level.symbol
            ink: level.share > 0.16 ? "#1a1a1c" : "#f2f1ec"
        }
    }
    handle: Item {}
}
