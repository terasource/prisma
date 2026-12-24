import QtQuick

// A symbol on a small tinted tile. It gives lists and cards one steady left edge.
Rectangle {
    id: badge
    property string symbol: ""
    property color tone: Window.window?.accent ?? "#c9c5ff"
    property real symbolSize: Math.round(width * 0.54)
    implicitWidth: 28
    implicitHeight: 28
    radius: width * 0.29
    gradient: Gradient {
        GradientStop { position: 0; color: Qt.alpha(badge.tone, 0.24) }
        GradientStop { position: 1; color: Qt.alpha(badge.tone, 0.10) }
    }
    SymbolIcon {
        anchors.centerIn: parent
        width: badge.symbolSize
        height: width
        name: badge.symbol
        ink: badge.tone
    }
}
