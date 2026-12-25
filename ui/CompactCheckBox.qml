import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One line of settings: the words on the left, a small switch on the right.
CheckBox {
    id: control
    property color ink: "#f5f3f1"
    property color accent: Window.window?.accent ?? "#c9c5ff"
    Layout.fillWidth: true
    implicitHeight: 28
    padding: 0
    leftPadding: 2
    rightPadding: 2
    hoverEnabled: true
    font.pixelSize: 12
    HoverHandler { cursorShape: Qt.PointingHandCursor }

    indicator: Rectangle {
        implicitWidth: 28
        implicitHeight: 16
        x: control.width - width - control.rightPadding
        y: Math.round((control.height - height) / 2)
        radius: 8
        color: control.checked ? control.accent : control.hovered ? "#4a4a4e" : "#39393c"
        border.width: control.visualFocus ? 1.5 : 0
        border.color: "#f0efea"
        Behavior on color { ColorAnimation { duration: 130 } }
        opacity: control.enabled ? 1 : 0.5
        Rectangle {
            x: control.checked ? parent.width - width - 2.5 : 2.5
            anchors.verticalCenter: parent.verticalCenter
            width: 11; height: 11; radius: 5.5
            color: control.checked ? "#141416" : "#f0efea"
            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        }
    }

    contentItem: Text {
        rightPadding: control.indicator.width + 10
        text: control.text
        textFormat: Text.PlainText
        font: control.font
        color: control.enabled ? control.ink : Qt.alpha(control.ink, 0.57)
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
}
