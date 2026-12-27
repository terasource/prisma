import QtQuick
import "."
import QtQuick.Controls

TextField {
    persistentSelection: true
    EditorMenu {}
    id: field
    property color accent: Window.window?.accent ?? "#c9c5ff"
    implicitHeight: Look.controlHeight
    leftPadding: Look.inset
    rightPadding: Look.inset
    topPadding: 0
    bottomPadding: 0
    verticalAlignment: TextInput.AlignVCenter
    color: Look.ink
    placeholderTextColor: Look.quiet
    selectionColor: Qt.alpha(accent, 0.45)
    selectedTextColor: Look.ink
    selectByMouse: true
    hoverEnabled: true
    opacity: enabled ? 1 : 0.5
    font { family: Look.family; pixelSize: Look.bodySize }
    background: Rectangle {
        radius: Math.min(Look.controlRadius, height / 2)
        color: field.activeFocus || field.hovered ? Look.raised : Look.card
        border.width: field.activeFocus ? 2 : 1
        border.color: field.activeFocus ? field.accent : Look.hairline
    }
}
