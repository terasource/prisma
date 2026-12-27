import QtQuick
import "."
import QtQuick.Controls

MenuItem {
    id: item
    property color accent: Window.window?.accent ?? "#c9c5ff"
    implicitHeight: 31
    leftPadding: 10
    rightPadding: 10
    contentItem: Text {
        text: item.text
        textFormat: Text.PlainText
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
        color: item.enabled ? (Look.light ? Look.ink : "#f5f3f1") : "#77747c"
        font { family: Look.family; pixelSize: Look.type(12) }
    }
    background: Rectangle {
        radius: Look.corner(7)
        color: item.enabled && (item.highlighted || item.hovered) ? Qt.alpha(item.accent, 0.2) : "transparent"
    }
}
