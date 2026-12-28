import QtQuick
import QtQuick.Shapes
import "."
import "Language.js" as Language
import "Themes.js" as Themes

// A tiny, read-only theme specimen. Never uses the currently worn theme's
// shape, ink, accent or dial style; the data is the theme being advertised.
Rectangle {
    id: specimen
    required property var theme
    property bool chosen: false
    property color selectionColor: accent
    property string previewPrefix: "themePreview"
    readonly property string prefix: previewPrefix + "-" + theme.id
    readonly property color accent: theme.bright || "#f0efea"
    readonly property color ink: Look.foregroundFor(theme.ground)
    readonly property bool glass: theme.cards === "glass"
    readonly property bool liquid: Themes.isLiquid(theme)
    readonly property bool line: theme.cards === "line"
    readonly property bool cut: theme.cards === "cut"
    readonly property bool ring: theme.levels === "ring"
    readonly property int miniatureRadius: cut ? 0 : theme.outer ? Math.max(1, Math.round(theme.inner / 3)) : 5
    readonly property color track: theme.chip || "#335d6b"
    readonly property int gap: 3
    objectName: prefix
    color: theme.ground
    radius: 7

    Item {
        id: scene
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: caption.top; margins: 4 }
        clip: true
        Image {
            objectName: specimen.prefix + "-backdrop"
            anchors.fill: parent
            visible: specimen.glass
            source: visible ? "assets/glass-sample-blur.png" : ""
            opacity: specimen.liquid ? 0.75 : 0.42
            fillMode: Image.PreserveAspectCrop
        }
        Rectangle {
            anchors.fill: parent
            visible: specimen.glass
            opacity: specimen.liquid ? 0.32 : 0.42
            color: specimen.theme.ground
        }
        // Miniature navigation is distinct in filled, dotted and text themes.
        Rectangle {
            id: tabs
            x: 3; y: 2
            width: Math.max(0, parent.width - 6)
            height: 13
            color: specimen.glass ? Qt.alpha(specimen.theme.ground, 0.73) : "transparent"
            radius: specimen.glass ? height / 2 : 0
            border.width: specimen.glass ? 1 : 0
            border.color: specimen.theme.edge || "transparent"
            Rectangle {
                visible: specimen.liquid
                anchors.fill: parent
                radius: parent.radius
                gradient: Gradient {
                    GradientStop { position: 0; color: "#55ebf5ff" }
                    GradientStop { position: 0.45; color: "#0cebf5ff" }
                    GradientStop { position: 1; color: "#20000814" }
                }
            }
            Row {
                anchors.centerIn: parent
                spacing: 3
                Repeater {
                    model: [Language.text("Ses"), Language.text("Bugün")]
                    Item {
                        required property int index
                        required property string modelData
                        width: specimen.theme.tabs === "words" ? 23 : 12
                        height: 11
                        Rectangle {
                            anchors.fill: parent
                            visible: index === 0 && specimen.theme.tabs === "fill"
                            color: specimen.accent
                            radius: specimen.cut ? 0 : 3
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: specimen.theme.tabs === "words"
                            text: modelData
                            color: index === 0 ? specimen.accent : specimen.ink
                            font { family: Look.family; pixelSize: 7; weight: Font.DemiBold }
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            visible: specimen.theme.tabs !== "words"
                            width: 5; height: width; radius: specimen.cut ? 0 : 1
                            color: index === 0 && specimen.theme.tabs === "fill"
                                ? Look.foregroundFor(specimen.accent) : index === 0 ? specimen.accent : specimen.theme.soft
                        }
                        Rectangle {
                            visible: index === 0 && specimen.theme.tabs === "dot"
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                            width: 2; height: width; radius: 1
                            color: specimen.accent
                        }
                    }
                }
            }
        }

        // Two tiny live-looking measurements, deliberately static: no timers,
        // no data subscriptions, no interaction and no continuous rendering.
        Row {
            id: readings
            anchors { top: tabs.bottom; topMargin: 3; left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 3; rightMargin: 3 }
            spacing: specimen.gap
            Repeater {
                model: [{ value: 68, stain: "plum" }, { value: 42, stain: "teal" }]
                Rectangle {
                    id: reading
                    required property int index
                    required property var modelData
                    width: Math.max(0, (readings.width - readings.spacing) / 2)
                    height: readings.height
                    radius: specimen.miniatureRadius
                    color: specimen.theme.cards === "pane" ? Look.panes[modelData.stain] : specimen.line ? "transparent" : specimen.theme.card
                    border.width: specimen.theme.edge || specimen.theme.cards === "neon" ? 1 : 0
                    border.color: specimen.theme.edge || Look.tubes[modelData.stain]
                    CutCorner {
                        objectName: reading.index === 0 ? specimen.prefix + "-cut" : ""
                        visible: specimen.cut
                        size: Math.min(7, reading.height / 3)
                        ground: specimen.theme.ground
                    }
                    Loader {
                        id: dial
                        objectName: reading.index === 0 ? specimen.prefix + "-rings" : ""
                        active: specimen.ring
                        visible: active
                        width: Math.max(0, Math.min(reading.width - 4, reading.height - 3))
                        height: width
                        anchors.centerIn: parent
                        sourceComponent: Item {
                            Shape {
                                anchors.fill: parent
                                antialiasing: true
                                ShapePath {
                                    strokeWidth: 2.5
                                    strokeColor: specimen.track
                                    fillColor: "transparent"
                                    capStyle: ShapePath.RoundCap
                                    PathAngleArc { centerX: dial.width / 2; centerY: centerX; radiusX: Math.max(0, centerX - 2); radiusY: radiusX; startAngle: 135; sweepAngle: 270 }
                                }
                                ShapePath {
                                    strokeWidth: 2.5
                                    strokeColor: specimen.accent
                                    fillColor: "transparent"
                                    capStyle: ShapePath.RoundCap
                                    PathAngleArc { centerX: dial.width / 2; centerY: centerX; radiusX: Math.max(0, centerX - 2); radiusY: radiusX; startAngle: 135; sweepAngle: 270 * reading.modelData.value / 100 }
                                }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: reading.modelData.value
                                color: specimen.ink
                                font { family: Look.family; pixelSize: 9; weight: Font.DemiBold }
                            }
                        }
                    }
                    Column {
                        visible: !specimen.ring
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 3; rightMargin: 3 }
                        spacing: 3
                        Text {
                            width: parent.width
                            text: reading.modelData.value + "%"
                            horizontalAlignment: Text.AlignHCenter
                            color: specimen.theme.cards === "pane" ? "#ffffff" : specimen.ink
                            font { family: Look.family; pixelSize: 10; weight: specimen.theme.figures === "light" ? Font.Light : Font.DemiBold }
                        }
                        Rectangle {
                            objectName: reading.index === 0 ? specimen.prefix + "-lines" : ""
                            visible: specimen.line
                            width: parent.width
                            height: 1
                            color: Look.spectrum[reading.index * 2]
                        }
                        Rectangle {
                            visible: !specimen.line
                            width: parent.width
                            height: 3
                            radius: specimen.cut ? 0 : height / 2
                            color: specimen.theme.cards === "pane" ? "#40ffffff" : specimen.track
                            Rectangle {
                                width: parent.width * reading.modelData.value / 100
                                height: parent.height
                                radius: parent.radius
                                color: specimen.accent
                            }
                        }
                    }
                }
            }
        }
    }
    Text {
        id: caption
        objectName: specimen.prefix + "-caption"
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 4 }
        horizontalAlignment: Text.AlignHCenter
        text: Language.text(specimen.theme.name)
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: specimen.ink
        font { family: Look.family; pixelSize: Look.captionSize; weight: Font.DemiBold }
    }
    Rectangle {
        anchors { top: parent.top; right: parent.right; margins: 2 }
        visible: specimen.chosen
        width: 14; height: width; radius: width / 2
        color: specimen.selectionColor
        SymbolIcon { anchors.centerIn: parent; width: 9; height: 9; name: "check"; ink: Look.foregroundFor(parent.color) }
    }
}
