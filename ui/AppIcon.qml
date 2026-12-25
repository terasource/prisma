import QtQuick
import "."

// A program's picture at the same size and shape as its neighbours, or its initial when it has none.
Item {
    id: tile
    property string icon: ""
    property string name: ""
    readonly property real hue: Array.from(initial.text).reduce((sum, letter) => sum + letter.charCodeAt(0) * 47, 0) % 360 / 360
    Image {
        id: picture
        anchors.fill: parent
        sourceSize: Qt.size(96, 96)
        mipmap: true
        source: tile.icon ? "image://desktop-icons/dock/" + tile.icon : ""
        visible: status === Image.Ready
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: tile.width * 0.06
        visible: !picture.visible
        radius: width * 0.23
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.hsla(tile.hue, 0.42, 0.5, 1) }
            GradientStop { position: 1; color: Qt.hsla(tile.hue, 0.48, 0.32, 1) }
        }
        Text {
            id: initial
            anchors.centerIn: parent
            text: (tile.name || "?").trim().charAt(0).toLocaleUpperCase()
            color: "#ffffff"
            font { family: Look.family; pixelSize: Math.max(8, tile.width * 0.48); weight: Font.DemiBold }
        }
    }
}
