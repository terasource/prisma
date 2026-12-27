pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: editor
    required property var panel
    required property var bridge
    readonly property var outputs: bridge.panelOutputs?.length ? bridge.panelOutputs : [panel.outputName]
    property string output: panel.outputName
    readonly property var arrangement: panel.widgetLayoutFor(output, panel.widgetRevision)
    property string dragged: ""
    property string targetSide: ""
    property int targetIndex: 0
    readonly property int rowHeight: 33

    function dragTo(point) {
        if (point.x < 0 || point.x > zones.width || point.y < 0 || point.y > zones.height) {
            targetSide = ""
            return
        }
        targetSide = point.x < zones.width / 2 ? "left" : "right"
        targetIndex = Math.max(0, Math.min(arrangement[targetSide].length,
                                             Math.floor((point.y - 25 + rowHeight / 2) / rowHeight)))
    }

    function moveAndFocus(key, side, index) {
        panel.placeWidget(output, key, side, index)
        // Rebuilding a Repeater removes the previous focused delegate.
        // Resolve the new delegate by its stable catalog key, not its old row.
        for (let z = 0; z < zoneRepeater.count; ++z) {
            const group = zoneRepeater.itemAt(z)
            if (!group || group.modelData !== side) continue
            const tile = group.tileFor(key)
            if (tile) tile.forceActiveFocus(Qt.OtherFocusReason)
        }
    }

    function commitDrag(side, index) {
        if (targetSide) {
            const position = side === targetSide && index < targetIndex ? targetIndex - 1 : targetIndex
            moveAndFocus(dragged, targetSide, position)
        }
        dragged = ""
        targetSide = ""
    }

    spacing: 7
    SectionHeading { panel: editor.panel; title: Language.text("Widget düzeni"); Layout.fillWidth: true }

    RowLayout {
        Layout.fillWidth: true
        PanelComboBox {
            id: monitor
            objectName: "widgetOutputChoice"
            Layout.fillWidth: true
            Layout.preferredHeight: 29
            model: editor.outputs.map(name => ({label: name || Language.text("Varsayılan ekran"), output: name}))
            textRole: "label"
            currentIndex: Math.max(0, editor.outputs.indexOf(editor.output))
            Accessible.name: Language.text("Monitör")
            onActivated: index => editor.output = model[index].output
            accent: editor.panel.accent
        }
        PanelButton {
            visible: editor.outputs.length > 1
            enabled: editor.output !== editor.panel.outputName
            Layout.preferredHeight: 31
            text: Language.text("Paneli taşı")
            symbol: "windows"
            iconOnly: true
            accent: editor.panel.accent
            onClicked: editor.bridge.movePanel(editor.output)
        }
        PanelButton {
            Layout.preferredHeight: 31
            text: Language.text("Varsayılan düzen")
            symbol: "refresh"
            iconOnly: true
            accent: editor.panel.accent
            onClicked: editor.panel.resetWidgetLayout(editor.output)
        }
    }

    Text {
        Layout.fillWidth: true
        text: Language.text("Sürükle veya Tab ile seç; sıra için ↑↓, taraf için ←→.")
        color: editor.panel.muted
        font { family: editor.panel.typeface; pixelSize: Look.captionSize }
        wrapMode: Text.WordWrap
    }

    Item {
        id: zones
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 25 + editor.rowHeight * 4

        Row {
            anchors.fill: parent
            spacing: Look.gap

            Repeater {
                id: zoneRepeater
                model: ["left", "right"]
                delegate: Rectangle {
                    id: zone
                    required property string modelData
                    readonly property var entries: editor.arrangement[modelData]
                    function tileFor(key) {
                        const position = entries.indexOf(key)
                        return position >= 0 ? tileRepeater.itemAt(position) : null
                    }
                    width: (zones.width - 8) / 2
                    height: zones.height
                    radius: Look.corner(9)
                    color: editor.targetSide === modelData ? Qt.alpha(editor.panel.accent, 0.10) : "#0cffffff"
                    border.color: editor.targetSide === modelData ? Qt.alpha(editor.panel.accent, 0.46) : "#16ffffff"

                    Text {
                        x: 8
                        y: 6
                        text: zone.modelData === "left" ? Language.text("Sol taraf") : Language.text("Sağ taraf")
                        color: editor.panel.muted
                        font { family: editor.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
                    }

                    Column {
                        x: 5
                        y: 25
                        width: parent.width - 10
                        spacing: 3

                        Repeater {
                            id: tileRepeater
                            model: zone.entries
                            delegate: Rectangle {
                                id: tile
                                required property string modelData
                                required property int index
                                objectName: "widgetTile-" + modelData
                                width: parent.width
                                height: editor.rowHeight - 3
                                radius: 6
                                color: "#17ffffff"
                                opacity: editor.dragged === modelData ? 0.45 : 1
                                border.color: activeFocus ? editor.panel.accent : "transparent"
                                activeFocusOnTab: true
                                Accessible.role: Accessible.ListItem
                                Accessible.name: editor.panel.widgetCatalog[modelData].name
                                Accessible.description: Language.text("%1 · %2/%3").arg(Language.text(zone.modelData === "left" ? "Sol taraf" : "Sağ taraf")).arg(index + 1).arg(zone.entries.length)
                                Keys.onUpPressed: if (index > 0)
                                    editor.moveAndFocus(modelData, zone.modelData, index - 1)
                                Keys.onDownPressed: if (index + 1 < zone.entries.length)
                                    editor.moveAndFocus(modelData, zone.modelData, index + 1)
                                Keys.onLeftPressed: if (zone.modelData !== "left")
                                    editor.moveAndFocus(modelData, "left", editor.arrangement.left.length)
                                Keys.onRightPressed: if (zone.modelData !== "right")
                                    editor.moveAndFocus(modelData, "right", editor.arrangement.right.length)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    spacing: 5
                                    SymbolIcon {
                                        name: editor.panel.widgetCatalog[tile.modelData].icon
                                        Layout.preferredWidth: 14
                                        Layout.preferredHeight: 14
                                        ink: editor.panel.accent
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: editor.panel.widgetCatalog[tile.modelData].name
                                        color: editor.panel.ink
                                        elide: Text.ElideRight
                                        font { family: editor.panel.typeface; pixelSize: Look.captionSize }
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                    preventStealing: true
                                    onPressed: mouse => {
                                        tile.forceActiveFocus()
                                        editor.dragged = tile.modelData
                                    }
                                    onPositionChanged: mouse => {
                                        if (pressed)
                                            editor.dragTo(mapToItem(zones, mouse.x, mouse.y))
                                    }
                                    onReleased: editor.commitDrag(zone.modelData, tile.index)
                                    onCanceled: {
                                        editor.dragged = ""
                                        editor.targetSide = ""
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: editor.targetSide === zone.modelData
                        y: 23 + Math.min(editor.targetIndex * editor.rowHeight, zones.height - 26)
                        x: 5
                        width: parent.width - 10
                        height: 2
                        radius: 1
                        color: editor.panel.accent
                    }
                }
            }
        }
    }
}
