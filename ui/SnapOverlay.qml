pragma ComponentBehavior: Bound
import QtQuick
import "."
import QtQuick.Window

// Layouts to drop a dragged window on. KWin moves the window; nothing here takes the pointer.
Window {
    id: overlay
    required property var snap
    title: "Prizma"
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.Tool | Qt.WindowTransparentForInput | Qt.WindowDoesNotAcceptFocus
    width: Screen.width; height: Screen.height
    function finishEntrance() {
        arriving.stop()
        shift.y = 0
        card.opacity = 1
    }
    onVisibleChanged: {
        if (visible && !Look.motionOff) arriving.restart()
        else finishEntrance()
    }
    Connections {
        target: Look
        function onMotionOffChanged() { if (Look.motionOff) overlay.finishEntrance() }
    }

    // Where the window would go.
    Rectangle {
        objectName: "snapGhost"
        readonly property rect target: overlay.snap.target
        visible: overlay.snap.zone >= 0
        x: target.x + 6; y: target.y + 6
        width: Math.max(0, target.width - 12); height: Math.max(0, target.height - 12)
        radius: 18
        color: "#33f0efea"
        border { width: 1.5; color: "#b3f0efea" }
        Behavior on x { enabled: overlay.snap.zone >= 0 && !Look.motionOff; NumberAnimation { duration: Look.time(130); easing.type: Easing.OutCubic } }
        Behavior on y { enabled: overlay.snap.zone >= 0 && !Look.motionOff; NumberAnimation { duration: Look.time(130); easing.type: Easing.OutCubic } }
        Behavior on width { enabled: overlay.snap.zone >= 0 && !Look.motionOff; NumberAnimation { duration: Look.time(130); easing.type: Easing.OutCubic } }
        Behavior on height { enabled: overlay.snap.zone >= 0 && !Look.motionOff; NumberAnimation { duration: Look.time(130); easing.type: Easing.OutCubic } }
    }
    Rectangle {
        id: card
        objectName: "snapCard"
        readonly property rect box: overlay.snap.box
        x: (parent.width - width) / 2
        y: box.y
        width: box.width; height: box.height
        radius: Look.corner(26)
        color: Look.ground
        border { width: 1; color: Look.chip }
        transform: Translate { id: shift }
        ParallelAnimation {
            id: arriving
            NumberAnimation { target: shift; property: "y"; from: -26; to: 0; duration: Look.time(220); easing.type: Easing.OutCubic }
            NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: Look.time(150) }
        }
        Repeater {
            model: overlay.snap.zones
            Rectangle {
                required property var modelData
                required property int index
                readonly property bool aimed: overlay.snap.zone === index
                x: modelData.x; y: modelData.y
                width: modelData.width; height: modelData.height
                radius: 8
                color: aimed ? "#f0efea" : Look.chip
                Behavior on color { enabled: !Look.motionOff; ColorAnimation { duration: Look.time(90) } }
            }
        }
    }
}
