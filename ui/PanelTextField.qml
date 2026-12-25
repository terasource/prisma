import QtQuick
import QtQuick.Controls

TextField {
    id: field
    property color accent: Window.window?.accent ?? "#c9c5ff"
    implicitHeight: 34
    leftPadding: 11
    rightPadding: 11
    topPadding: 0
    bottomPadding: 0
    verticalAlignment: TextInput.AlignVCenter
    color: "#f5f3f1"
    placeholderTextColor: "#8e8b93"
    selectionColor: Qt.alpha(accent, 0.45)
    selectedTextColor: "#ffffff"
    selectByMouse: true
    hoverEnabled: true
    opacity: enabled ? 1 : 0.5
    font { family: "Inter Variable"; pixelSize: 12 }
    background: Rectangle {
        radius: 9
        color: field.activeFocus ? "#12ffffff" : field.hovered ? "#16ffffff" : "#0dffffff"
        border.color: field.activeFocus ? Qt.alpha(field.accent, 0.85) : field.hovered ? "#34ffffff" : "#20ffffff"
        Behavior on border.color { ColorAnimation { duration: 130 } }
        Halo {
            tone: field.accent
            cornerRadius: parent.radius
            strength: field.activeFocus ? 0.8 * (Window.window?.glow ?? 0) : 0
            spread: 6
        }
    }
}
