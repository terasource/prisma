import QtQuick
import "."
import QtQuick.Controls
import QtQuick.Layouts

// One line of settings: the words on the left, a small switch on the right.
CheckBox {
    id: control
    property color ink: Look.ink
    property color accent: Window.window?.accent ?? "#c9c5ff"
    // What the switch changes, in one small line below the words.
    property string hint: ""
    Layout.fillWidth: true
    implicitHeight: hint ? 42 : 28
    Accessible.description: hint
    padding: 0
    leftPadding: 2
    rightPadding: 2
    hoverEnabled: true
    font.pixelSize: Look.bodySize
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
        Behavior on color { ColorAnimation { duration: Look.time(130) } }
        opacity: control.enabled ? 1 : 0.5
        Rectangle {
            x: control.checked ? parent.width - width - 2.5 : 2.5
            anchors.verticalCenter: parent.verticalCenter
            width: 11; height: 11; radius: 5.5
            color: control.checked ? Look.foregroundFor(control.accent) : "#f0efea"
            Behavior on x { NumberAnimation { duration: Look.time(130); easing.type: Easing.OutCubic } }
        }
    }

    contentItem: Item {
        implicitWidth: words.implicitWidth + control.indicator.width + 10
        Column {
            anchors { left: parent.left; right: parent.right; rightMargin: control.indicator.width + 10; verticalCenter: parent.verticalCenter }
            spacing: 1
            Text {
                id: words
                width: parent.width
                text: control.text
                textFormat: Text.PlainText
                font: control.font
                color: control.enabled ? control.ink : Qt.alpha(control.ink, 0.57)
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                visible: control.hint !== ""
                text: control.hint
                textFormat: Text.PlainText
                color: Look.quiet
                elide: Text.ElideRight
                font { family: control.font.family; pixelSize: Look.type(10) }
            }
        }
    }
}
