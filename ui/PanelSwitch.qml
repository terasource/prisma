import QtQuick
import "."
import QtQuick.Controls

Switch {
    id: control
    property color accent: Window.window?.accent ?? "#c9c5ff"
    padding: 2
    hoverEnabled: true
    opacity: enabled ? 1 : 0.45
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    indicator: Rectangle {
        implicitWidth: 34
        implicitHeight: 20
        x: control.leftPadding
        y: (control.height - height) / 2
        radius: height / 2
        color: control.checked ? control.accent : control.hovered ? "#38ffffff" : "#28ffffff"
        border.width: control.activeFocus ? 1.5 : 0
        border.color: "#f5f3f1"
        Behavior on color { ColorAnimation { duration: Look.time(150) } }
        Rectangle {
            x: control.checked ? parent.width - width - 3 : 3
            y: 3
            width: 14
            height: 14
            radius: 7
            color: control.checked ? "#1a1a20" : "#f5f3f1"
            Behavior on x { NumberAnimation { duration: Look.time(150); easing.type: Easing.OutCubic } }
        }
    }
    contentItem: Item {}
}
