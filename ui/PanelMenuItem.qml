import QtQuick
import "."
import QtQuick.Controls

MenuItem {
    id: item
    property color accent: Window.window?.accent ?? "#c9c5ff"
    implicitHeight: Look.controlHeight
    leftPadding: Look.inset
    rightPadding: Look.inset
    contentItem: Text {
        text: item.text
        textFormat: Text.PlainText
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
        color: item.enabled ? Look.ink : Look.quiet
        font { family: Look.family; pixelSize: Look.bodySize }
    }
    background: Rectangle {
        radius: Look.smallRadius
        color: item.enabled && (item.highlighted || item.hovered) ? Qt.alpha(item.accent, 0.2) : "transparent"
    }
}
