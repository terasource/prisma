import QtQuick
import "."
import QtQuick.Controls

// A tall level that fills with white from below.
LevelInput {
    id: level
    property string symbol: "volume"
    readonly property bool dialStyle: Look.dialLevels
    orientation: Look.smoothPanels || dialStyle ? Qt.Horizontal : Qt.Vertical
    leftPadding: dialStyle ? Look.inset : 0
    rightPadding: dialStyle ? Look.inset : 0
    opacity: enabled ? 1 : 0.4
    readonly property real share: Math.max(0, Math.min(1, value / 100))
    background: Rectangle {
        x: 0; y: 0; width: level.width; height: level.height
        radius: Look.smoothPanels || Look.pebbles ? Math.min(width,height)/2 : Look.corner(18)
        color: level.hovered ? Look.raised : Look.card
        border.width: level.visualFocus ? 1.5 : 0
        border.color: Look.focusRing
        Loader {
            anchors.fill: parent
            active: level.dialStyle
            sourceComponent: LevelRing { share: level.share; symbol: level.symbol; available: level.enabled }
        }
        Rectangle {
            visible: !level.dialStyle && Look.smoothPanels
            width: parent.width * level.share
            height: parent.height
            radius: height / 2
            color: Look.bright
        }
        Item {
            visible: !level.dialStyle && !Look.smoothPanels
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
            visible: !level.dialStyle
            anchors { horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: Look.smoothPanels ? parent.width/2-30 : 0; verticalCenter: parent.verticalCenter; verticalCenterOffset: Look.smoothPanels ? 0 : 18-parent.height/2 }
            text: Math.round(level.value) + "%"
            color: level.share > 0.88 ? Look.foregroundFor(Look.smoothPanels || Look.light ? Look.bright : "#f0efea") : Look.ink
            font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium; features: ({ "tnum": 1 }) }
        }
        SymbolIcon {
            visible: !level.dialStyle
            anchors { horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: Look.smoothPanels ? 20-parent.width/2 : 0; verticalCenter: parent.verticalCenter; verticalCenterOffset: Look.smoothPanels ? 0 : parent.height/2-21 }
            width: 19; height: 19
            name: level.symbol
            ink: level.share > 0.16 ? Look.foregroundFor(Look.smoothPanels || Look.light ? Look.bright : "#f0efea") : Look.ink
        }
    }
    handle: Item {}
}
