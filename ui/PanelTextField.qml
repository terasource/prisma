import QtQuick
import "."
import QtQuick.Controls

TextField {
    persistentSelection: true
    EditorMenu {}
    id: field
    property color accent: Window.window?.accent ?? "#c9c5ff"
    implicitHeight: 34
    leftPadding: 11
    rightPadding: 11
    topPadding: 0
    bottomPadding: 0
    verticalAlignment: TextInput.AlignVCenter
    color: (Look.light ? Look.ink : "#f5f3f1")
    placeholderTextColor: (Look.light ? Look.quiet : "#8e8b93")
    selectionColor: Qt.alpha(accent, 0.45)
    selectedTextColor: "#ffffff"
    selectByMouse: true
    hoverEnabled: true
    opacity: enabled ? 1 : 0.5
    font { family: Look.family; pixelSize: Look.type(12) }
    background: Rectangle {
        radius: Look.corner(Math.min(13, height * 0.42))
        color: field.activeFocus ? Look.raised : field.hovered ? Look.card : Look.card
        border.width: field.activeFocus ? 1.2 : 0
        border.color: Qt.alpha(field.accent, 0.55)
    }
}
