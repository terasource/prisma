import QtQuick
import QtQuick.Controls

CheckBox {
    id: control
    property color ink: "#f5f3f1"
    property color accent: Window.window?.accent ?? "#c9c5ff"
    spacing: 6
    padding: 3
    font.pixelSize: 12

    indicator: Rectangle {
        implicitWidth: 15
        implicitHeight: 15
        x: control.leftPadding
        y: Math.round((control.height - height) / 2)
        radius: 5
        color: control.checked ? control.accent : control.hovered ? "#3a3a3d" : "#2b2b2e"
        border.width: control.visualFocus ? 1.5 : 0
        border.color: "#f0efea"
        Behavior on color { ColorAnimation { duration: 130 } }
        opacity: control.enabled ? 1 : 0.54
        Text {
            anchors.centerIn: parent
            text: "✓"
            visible: control.checked
            font.pixelSize: 11
            font.bold: true
            color: "#17171c"
        }
    }

    contentItem: Text {
        leftPadding: control.indicator.width + control.spacing
        text: control.text
        textFormat: Text.PlainText
        font: control.font
        color: control.enabled ? control.ink : Qt.alpha(control.ink, 0.57)
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
}
