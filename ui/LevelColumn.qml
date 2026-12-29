import QtQuick
import "."
import QtQuick.Controls

// A level can show the same input as a vertical or horizontal bar, or a ring.
LevelInput {
    id: level
    property string symbol: "volume"
    property string dialCaption: ""
    property bool dialStyle: Look.dialLevels
    property bool horizontalBar: Look.smoothPanels && !dialStyle
    orientation: level.horizontalBar || dialStyle ? Qt.Horizontal : Qt.Vertical
    leftPadding: dialStyle ? Look.inset : 0
    rightPadding: dialStyle ? Look.inset : 0
    opacity: enabled ? 1 : 0.4
    readonly property real share: Math.max(0, Math.min(1, value / 100))
    property color accentOverride: "transparent"
    readonly property color fillTone: accentOverride.a > 0 ? accentOverride : horizontalBar || Look.light || Look.dialLevels
        ? (Look.bright || "#f0efea") : "#f0efea"
    background: Rectangle {
        x: 0; y: 0; width: level.width; height: level.height
        radius: level.horizontalBar || Look.pebbles ? Math.min(width,height)/2 : Look.corner(18)
        color: level.hovered ? Look.raised : Look.card
        border.width: level.visualFocus ? 1.5 : 0
        border.color: Look.focusRing
        Loader {
            anchors.fill: parent
            active: level.dialStyle
            sourceComponent: LevelRing { share: level.share; symbol: level.symbol; available: level.enabled; caption: level.dialCaption }
        }
        Rectangle {
            visible: !level.dialStyle && level.horizontalBar
            width: parent.width * level.share
            height: parent.height
            radius: height / 2
            color: level.fillTone
        }
        Item {
            visible: !level.dialStyle && !level.horizontalBar
            // The fill keeps the round corners of the column at every height.
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: parent.height * level.share
            clip: true
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: level.height
                radius: level.horizontalBar || Look.pebbles ? Math.min(width,height)/2 : Look.corner(18)
                color: level.fillTone
            }
        }
        Text {
            visible: !level.dialStyle
            anchors { horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: level.horizontalBar ? parent.width/2-30 : 0; verticalCenter: parent.verticalCenter; verticalCenterOffset: level.horizontalBar ? 0 : 18-parent.height/2 }
            text: Math.round(level.value) + "%"
            color: level.share > 0.88 ? Look.foregroundFor(level.fillTone) : Look.ink
            font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium; features: ({ "tnum": 1 }) }
        }
        SymbolIcon {
            visible: !level.dialStyle
            anchors { horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: level.horizontalBar ? 20-parent.width/2 : 0; verticalCenter: parent.verticalCenter; verticalCenterOffset: level.horizontalBar ? 0 : parent.height/2-21 }
            width: 19; height: 19
            name: level.symbol
            ink: level.share > 0.16 ? Look.foregroundFor(level.fillTone) : Look.ink
        }
    }
    handle: Item {}
}
