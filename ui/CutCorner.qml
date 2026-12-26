import QtQuick
import "."

// Takes the lower right corner off a rectangle by laying the ground over it. A turned square in a clipped box:
// a Shape would ignore the edges of a list that is scrolled under them.
Item {
    id: corner
    property real size: 11
    property color ground: Look.ground
    anchors { right: parent.right; bottom: parent.bottom }
    width: size; height: size
    clip: true
    Rectangle {
        width: corner.size * Math.SQRT2; height: width
        x: corner.size - width / 2; y: corner.size - height / 2
        rotation: 45
        antialiasing: true
        color: corner.ground
    }
}
