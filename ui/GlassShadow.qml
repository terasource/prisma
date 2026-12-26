import QtQuick

// Nested frames bound to the surface's own geometry. They start at its edge, so nothing darkens
// the translucent glass, and they can never lag behind an animation the way a painted shadow does.
Item {
    id: shadow
    required property real cornerRadius
    property bool floating: false
    property bool attached: false
    property real strength: 1
    readonly property int layers: floating ? 11 : 8
    readonly property real spread: floating ? 20 : 13

    anchors.fill: parent
    z: -1

    Repeater {
        model: shadow.layers
        Rectangle {
            required property int index
            readonly property real outset: shadow.spread * (index + 1) / shadow.layers
            anchors.fill: parent
            anchors.margins: -outset
            radius: Math.max(0, Math.min(shadow.cornerRadius, shadow.width / 2, shadow.height / 2)) + outset
            topLeftRadius: shadow.attached ? outset : radius
            topRightRadius: topLeftRadius
            color: "transparent"
            border.width: outset
            border.pixelAligned: false
            border.color: Qt.rgba(0, 0, 0, Math.min(1, (shadow.floating ? 0.075 : 0.085) * shadow.strength
                                                       * Math.pow(1 - index / shadow.layers, 2)))
        }
    }
}
