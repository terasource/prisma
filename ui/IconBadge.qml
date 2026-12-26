import QtQuick
import "."
import "Tones.js" as Tones

// A white symbol on a small coloured tile. It gives lists and cards one steady left edge.
Rectangle {
    id: badge
    property string symbol: ""
    property color tone: Tones.of(symbol)
    property real symbolSize: Math.round(width * 0.54)
    implicitWidth: 28
    implicitHeight: 28
    radius: Look.corner(width * 0.34)
    gradient: Gradient {
        GradientStop { position: 0; color: Qt.lighter(badge.tone, 1.2) }
        GradientStop { position: 1; color: Qt.darker(badge.tone, 1.16) }
    }
    SymbolIcon {
        anchors.centerIn: parent
        width: badge.symbolSize
        height: width
        name: badge.symbol
        ink: badge.tone.hslLightness > 0.8 ? "#141416" : "#ffffff"
    }
}
