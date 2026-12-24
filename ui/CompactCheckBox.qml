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
        radius: 4
        color: control.checked ? control.accent : "#1cffffff"
        border.color: control.activeFocus || control.checked ? control.accent : control.hovered ? "#90ffffff" : "#50ffffff"
        Behavior on color { ColorAnimation { duration: 130 } }
        Halo {
            tone: control.accent
            cornerRadius: 4
            strength: control.checked && control.enabled ? 0.9 * (Window.window?.glow ?? 0) : 0
            spread: 5
        }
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
