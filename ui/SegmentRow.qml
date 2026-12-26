import QtQuick
import "."
import QtQuick.Controls

// One choice out of a few: a grey track with a white pill on the chosen one.
Rectangle {
    id: segments
    property var options: [] // [{ value, name, label }]
    property var chosen
    signal picked(var value)
    implicitHeight: 38
    radius: Look.corner(14)
    color: Look.card
    Row {
        anchors.fill: parent
        anchors.margins: 4
        Repeater {
            model: segments.options
            Button {
                id: option
                required property var modelData
                readonly property bool current: segments.chosen === modelData.value
                objectName: modelData.name ?? ""
                width: (segments.width - 8) / Math.max(1, segments.options.length)
                height: segments.height - 8
                padding: 0
                hoverEnabled: true
                Accessible.name: modelData.label
                Accessible.checkable: true
                Accessible.checked: current
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: if (!current) segments.picked(modelData.value)
                background: Rectangle {
                    radius: Look.corner(10.5)
                    color: option.current ? (Look.bright || "#f0efea") : option.hovered ? Look.raised : "transparent"
                    border.width: option.visualFocus ? 1.5 : 0
                    border.color: option.current ? "#6b6b70" : "#f0efea"
                }
                contentItem: Text {
                    text: option.modelData.label
                    color: option.current ? "#141416" : Look.soft
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    font { family: Look.family; pixelSize: Look.type(12); weight: Font.DemiBold }
                }
            }
        }
    }
}
