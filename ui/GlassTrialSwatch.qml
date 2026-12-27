import QtQuick
import "."
import QtQuick.Layouts

ColumnLayout {
    id: swatch
    required property string label
    required property string effectLabel
    required property string imageName
    required property int widgetSpacing
    required property bool blurred
    required property real glassRadius
    required property var material
    required property color shade
    required property color tint
    required property color ink
    required property color muted
    spacing: Look.unit

    RowLayout {
        Layout.fillWidth: true
        spacing: Look.unit
        Text {
            Layout.fillWidth: true
            text: swatch.label
            color: swatch.ink
            font.pixelSize: Look.bodySize
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            text: swatch.effectLabel
            color: swatch.muted
            font.pixelSize: Look.type(10)
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 53
        radius: 9
        color: "#1c202c"
        border.color: "#29ffffff"

        Image {
            objectName: swatch.imageName
            anchors.fill: parent
            anchors.margins: 3
            source: swatch.blurred ? "assets/glass-sample-blur.png" : "assets/glass-sample.png"
            fillMode: Image.PreserveAspectCrop
            clip: true
        }
        Row {
            id: widgetStrip
            objectName: swatch.imageName + "Widgets"
            anchors.centerIn: parent
            spacing: Math.min(swatch.widgetSpacing, Math.max(0, Math.floor((parent.width - 48) / 2)))

            Repeater {
                model: ["search", "spark", "calendar"]
                delegate: GlassSurface {
                    required property string modelData
                    width: Math.max(0, Math.min(29, (widgetStrip.parent.width - 8 - 2 * widgetStrip.spacing) / 3))
                    height: 30
                    radius: swatch.glassRadius
                    material: swatch.material
                    shade: swatch.shade
                    tint: swatch.tint
                    slim: true

                    SymbolIcon {
                        anchors.centerIn: parent
                        name: parent.modelData
                        ink: swatch.tint
                        width: Math.max(0, Math.min(13, parent.width - 2))
                        height: width
                        visible: width > 0
                    }
                }
            }
        }
    }
}
