import QtQuick
import "GlowMath.js" as GlowMath

// Coloured light around a rounded item. Like GlassShadow it follows the geometry and stays outside it.
Item {
    id: halo
    property color tone: "#a9b8ff"
    property real strength: 1
    property real spread: 9
    property int layers: 7
    property real cornerRadius: 0
    property bool attached: false

    anchors.fill: parent
    z: -1
    visible: strength > 0.01

    Repeater {
        model: halo.visible ? halo.layers : 0
        Rectangle {
            required property int index
            readonly property real outset: halo.spread * (index + 1) / halo.layers
            anchors.fill: parent
            anchors.margins: -outset
            radius: Math.min(halo.cornerRadius, halo.width / 2, halo.height / 2) + outset
            topLeftRadius: halo.attached ? outset : radius
            topRightRadius: topLeftRadius
            color: "transparent"
            border.width: outset
            border.pixelAligned: false
            // The outside-to-inside composited alpha follows a smooth falloff.
            border.color: Qt.alpha(halo.tone, GlowMath.layerOpacity(index, halo.layers, halo.strength))
        }
    }
}
