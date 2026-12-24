import QtQuick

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
// Weights add up to the same light at the edge however many layers there are, so more only means smoother.
            readonly property real weight: Math.pow(1 - index / halo.layers, 2) / (halo.layers / 3 + 0.5)
            border.color: Qt.alpha(halo.tone, Math.min(1, 0.36 * halo.strength * weight))
        }
    }
}
