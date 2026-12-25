import QtQuick

Item {
    id: view
    property string scene: "aurora"
    property bool playing: true
    readonly property var known: ["aurora", "waves", "stars", "silk"]
    // Soft shapes need neither every pixel nor every frame of the display.
    ShaderEffect {
        id: drawing
        anchors.fill: parent
        property real time: 40
        property real ratio: height > 0 ? width / height : 1.6
        fragmentShader: Qt.resolvedUrl("../shaders/" + (view.known.includes(view.scene) ? view.scene : "aurora") + ".frag.qsb")
        layer.enabled: true
        layer.smooth: true
        layer.textureSize: view.scene === "stars" ? Qt.size(width, height) : Qt.size(Math.max(1, width / 2), Math.max(1, height / 2))
    }
    Timer {
        interval: 33; repeat: true
        running: view.playing && view.visible
        onTriggered: drawing.time = (drawing.time + interval / 1000) % 3600
    }
}
