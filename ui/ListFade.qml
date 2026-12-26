import QtQuick
import "."

// The last rows of a longer list sink into the black instead of being cut through the middle.
Rectangle {
    required property var list
    anchors { left: list.left; right: list.right; bottom: list.bottom }
    height: 30
    // Over clear glass there is no colour to sink into.
    visible: !Look.frosted && list.visible && !list.atYEnd && list.contentHeight > list.height
    gradient: Gradient {
        GradientStop { position: 0; color: Qt.alpha(Look.ground, 0) }
        GradientStop { position: 1; color: Look.ground }
    }
}
