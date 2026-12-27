import QtQuick
import "."
import QtQuick.Controls

// A tall level that fills with white from below.
LevelInput {
    id: level
    property string symbol: "volume"
    orientation: Qt.Vertical
    opacity: enabled ? 1 : 0.4
    readonly property real share: Math.max(0, Math.min(1, value / 100))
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
                color: Look.light ? Look.bright : "#f0efea"
            }
        }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 11 }
            text: Math.round(level.value) + "%"
            color: level.share > 0.88 ? Look.light ? "#ffffff" : "#1a1a1c" : Look.ink
            font { family: Look.family; pixelSize: Look.type(11); weight: Font.Medium; features: ({ "tnum": 1 }) }
        }
        SymbolIcon {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 12 }
            width: 19; height: 19
            name: level.symbol
            ink: level.share > 0.16 ? Look.light ? "#ffffff" : "#1a1a1c" : Look.ink
        }
    }
    handle: Item {}
}
