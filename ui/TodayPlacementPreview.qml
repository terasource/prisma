import QtQuick
import QtQuick.Layouts
import "."
import "Language.js" as Language

// A static miniature of the placement, not a live Today pane. It neither
// reads agenda/media/system data nor opens the actual desktop board.
Rectangle {
    id: preview
    required property string side
    property bool chosen: false
    property color selectionColor: Look.focusRing
    readonly property color surface: Qt.tint(Look.ground, Look.slab)
    readonly property string label: Language.text(side === "left" ? "Bugün solda" : side === "right" ? "Bugün sağda" : "Bugün kapalı")
    radius: Look.cardRadius
    color: Look.ground
    border.width: chosen ? 2 : 1
    border.color: chosen ? selectionColor : Look.hairline
    Accessible.name: label

    component MiniRail: Rectangle {
        Layout.preferredWidth: 48
        Layout.minimumWidth: 32
        Layout.fillHeight: true
        radius: Look.smallRadius
        clip: true
        color: Qt.tint(preview.surface, Qt.alpha(preview.selectionColor, 0.18))
        border.width: 1
        border.color: preview.selectionColor
        Column {
            width: parent.width - 6
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top; anchors.topMargin: 5
            spacing: 4
            SymbolIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 15; height: 15
                name: "calendar"; ink: preview.selectionColor
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: Language.text("Bugün"); color: Look.ink
                font { family: Look.family; pixelSize: Look.type(9); weight: Font.DemiBold }
                elide: Text.ElideRight
            }
            Repeater {
                model: 3
                Rectangle {
                    width: parent.width; height: 8
                    radius: 2
                    color: preview.surface
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 3; width: Math.max(0, parent.width - 9); height: 2
                        radius: 1; color: Look.quiet
                    }
                }
            }
        }
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Look.gap
        spacing: Look.unit
        RowLayout {
            Layout.fillWidth: true
            SymbolIcon {
                Layout.preferredWidth: 13; Layout.preferredHeight: 13
                name: "grid"; ink: Look.quiet
            }
            Text {
                Layout.fillWidth: true
                text: "Prisma"; color: Look.quiet
                font { family: Look.family; pixelSize: Look.type(9); weight: Font.Medium }
            }
            Rectangle { Layout.preferredWidth: 13; Layout.preferredHeight: 3; radius: 1; color: Look.faint }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Look.unit
            MiniRail { visible: preview.side === "left" }
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0
                Rectangle {
                    x: 1; y: 3
                    width: Math.max(0, parent.width * 0.55)
                    height: Math.min(48, parent.height * 0.66)
                    radius: Look.smallRadius
                    color: preview.surface
                    Column {
                        anchors.fill: parent
                        anchors.margins: 4
                        spacing: 4
                        Rectangle { width: parent.width * .65; height: 3; radius: 1; color: Look.quiet }
                        Rectangle { width: parent.width; height: 7; radius: 2; color: Look.chip }
                        Rectangle { width: parent.width; height: 7; radius: 2; color: Look.chip }
                    }
                }
                Rectangle {
                    anchors.right: parent.right
                    y: 13
                    width: Math.max(0, parent.width * 0.37)
                    height: Math.min(35, parent.height * .46)
                    radius: Look.smallRadius
                    color: preview.surface
                    Column {
                        anchors.fill: parent
                        anchors.margins: 4
                        spacing: 4
                        Rectangle { width: parent.width * .7; height: 3; radius: 1; color: Look.quiet }
                        Rectangle { width: parent.width; height: 7; radius: 2; color: Look.chip }
                    }
                }
            }
            MiniRail { visible: preview.side === "right" }
        }
        Text {
            Layout.fillWidth: true
            text: preview.label
            horizontalAlignment: Text.AlignHCenter
            color: Look.ink
            elide: Text.ElideRight
            font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
        }
    }
}
