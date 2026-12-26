import QtQuick
import "."
import QtQuick.Window
import "Language.js" as Language

// Choosing a part of the display, and afterwards the thin frame around it while it is being recorded.
Window {
    id: picker
    property bool framing: false
    property rect area
    signal chosen(rect area)
    signal cancelled()
    title: "Prizma"
    color: "transparent"
    flags: framing ? Qt.FramelessWindowHint | Qt.Tool | Qt.WindowTransparentForInput | Qt.WindowDoesNotAcceptFocus : Qt.FramelessWindowHint | Qt.Tool
    width: Screen.width; height: Screen.height

    // Four shades around the chosen part, so that part stays as it is.
    readonly property bool dims: !framing
    component Shade: Rectangle { color: "#73000000"; visible: picker.dims }
    Shade { width: parent.width; height: picker.area.y }
    Shade { y: picker.area.y; width: picker.area.x; height: picker.area.height }
    Shade { x: picker.area.x + picker.area.width; y: picker.area.y; width: parent.width - x; height: picker.area.height }
    Shade { y: picker.area.y + picker.area.height; width: parent.width; height: parent.height - y }
    Rectangle {
        // Outside the part itself, or it would be in the picture.
        x: picker.area.x - 3; y: picker.area.y - 3
        width: picker.area.width + 6; height: picker.area.height + 6
        visible: picker.area.width > 0
        color: "transparent"
        border { width: 2; color: picker.framing ? "#ff453a" : "#f0efea" }
    }
    Rectangle {
        visible: !picker.framing && !hand.pressed
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 70 }
        width: hint.implicitWidth + 32; height: 38; radius: Look.corner(19)
        color: Look.ground
        border { width: 1; color: Look.chip }
        Text {
            id: hint
            anchors.centerIn: parent
            text: Language.text("GIF olacak alanı çiz, vazgeçmek için Esc")
            color: "#f5f5f7"
            font { family: Look.family; pixelSize: Look.type(13); weight: Font.DemiBold }
        }
    }
    Text {
        visible: hand.pressed && picker.area.width > 40
        x: picker.area.x; y: Math.max(4, picker.area.y - 26)
        text: Math.round(picker.area.width * Screen.devicePixelRatio) + " × " + Math.round(picker.area.height * Screen.devicePixelRatio)
        color: "#f5f5f7"
        font { family: Look.family; pixelSize: Look.type(12); weight: Font.DemiBold }
    }
    MouseArea {
        id: hand
        objectName: "regionHand"
        anchors.fill: parent
        enabled: !picker.framing
        cursorShape: Qt.CrossCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property point start
        onPressed: mouse => { if (mouse.button === Qt.RightButton) { picker.cancelled(); return } start = Qt.point(mouse.x, mouse.y); picker.area = Qt.rect(mouse.x, mouse.y, 0, 0) }
        onPositionChanged: mouse => {
            if (!(pressedButtons & Qt.LeftButton)) return
            const x = Math.max(0, Math.min(width, mouse.x)), y = Math.max(0, Math.min(height, mouse.y))
            picker.area = Qt.rect(Math.min(x, start.x), Math.min(y, start.y), Math.abs(x - start.x), Math.abs(y - start.y))
        }
        onReleased: mouse => {
            if (mouse.button !== Qt.LeftButton) return
            if (picker.area.width >= 24 && picker.area.height >= 24) picker.chosen(picker.area)
            else picker.area = Qt.rect(0, 0, 0, 0)
        }
    }
    Item { focus: true; Keys.onEscapePressed: picker.cancelled() }
}
