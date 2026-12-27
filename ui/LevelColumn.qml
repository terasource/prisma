import QtQuick
import "."
import QtQuick.Controls

// A tall level that fills with white from below.
LevelInput {
    id: level
    property string symbol: "volume"
    orientation: Look.smoothPanels ? Qt.Horizontal : Qt.Vertical
    opacity: enabled ? 1 : 0.4
    readonly property real share: Math.max(0, Math.min(1, value / 100))
    background: Rectangle {
        radius: Look.smoothPanels || Look.pebbles ? Math.min(width,height)/2 : Look.corner(18)
        color: level.hovered ? Look.raised : Look.card
        border.width: level.visualFocus ? 1.5 : 0
        border.color: "#f2f1ec"
        Rectangle {
            visible: Look.smoothPanels
            width: parent.width * level.share
            height: parent.height
            radius: height / 2
            color: Look.bright
        }
        Item {
            visible: !Look.smoothPanels
            // The fill keeps the round corners of the column at every height.
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: parent.height * level.share
            clip: true
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: level.height
                radius: Look.smoothPanels || Look.pebbles ? Math.min(width,height)/2 : Look.corner(18)
                color: Look.light ? Look.bright : "#f0efea"
            }
        }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: Look.smoothPanels ? parent.width/2-30 : 0; verticalCenter: parent.verticalCenter; verticalCenterOffset: Look.smoothPanels ? 0 : 18-parent.height/2 }
            text: Math.round(level.value) + "%"
            color: level.share > 0.88 ? Look.light ? "#ffffff" : "#1a1a1c" : Look.ink
            font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium; features: ({ "tnum": 1 }) }
        }
        SymbolIcon {
            anchors { horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: Look.smoothPanels ? 20-parent.width/2 : 0; verticalCenter: parent.verticalCenter; verticalCenterOffset: Look.smoothPanels ? 0 : parent.height/2-21 }
            width: 19; height: 19
            name: level.symbol
            ink: level.share > 0.16 ? Look.light ? "#ffffff" : "#1a1a1c" : Look.ink
        }
    }
    handle: Item {}
}
