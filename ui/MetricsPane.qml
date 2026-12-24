import QtQuick
import "Language.js" as Language
import QtQuick.Layouts
import QtQuick.Controls

ColumnLayout {
    id: pane
    required property var panel
    spacing: 8

    SectionHeading { panel: pane.panel; title: Language.text("Sistem"); Layout.fillWidth: true }

    Repeater {
        model: [
            { key: "cpuDetail", label: Language.text("İşlemci"), icon: "cpu", value: pane.panel.cpuPercent, tint: "#f3bd9f" },
            { key: "memoryDetail", label: Language.text("Bellek"), icon: "memory", value: pane.panel.memoryPercent, tint: "#d3c4fc" },
            { key: "batteryDetail", label: pane.panel.metrics.charging ? Language.text("Pil · Şarj oluyor")
                : pane.panel.metrics.full ? Language.text("Pil · Dolu") : Language.text("Pil"),
              icon: pane.panel.metrics.charging ? "charging" : "battery", value: pane.panel.batteryPercent, tint: "#b6e4c4" }
        ]
        delegate: PanelCard {
            id: tile
            required property var modelData
            objectName: modelData.key
            readonly property int value: modelData.value
            visible: value >= 0
            Layout.fillWidth: true
            Layout.minimumHeight: 45
            Layout.preferredHeight: 53

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 7

                RowLayout {
                    Layout.fillWidth: true
                    SymbolIcon {
                        Layout.preferredWidth: 15
                        Layout.preferredHeight: 15
                        name: tile.modelData.icon
                        ink: tile.modelData.tint
                    }
                    Text {
                        Layout.fillWidth: true
                        text: tile.modelData.label
                        elide: Text.ElideRight
                        color: pane.panel.ink
                        font { family: pane.panel.typeface; pixelSize: 12; weight: Font.Medium }
                    }
                    Text {
                        text: tile.value + "%"
                        color: pane.panel.ink
                        font { family: pane.panel.typeface; pixelSize: 12; weight: Font.DemiBold }
                    }
                }

                GlowBar {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 4
                    tone: tile.modelData.tint
                    progress: tile.value / 100
                }
            }
        }
    }

    Text {
        visible: !pane.panel.hasMetrics
        text: Language.text("Sistem verileri henüz hazır değil.")
        color: pane.panel.muted
        font { family: pane.panel.typeface; pixelSize: 12 }
    }
    Text {
        Layout.fillWidth: true
        visible: pane.panel.metrics.totalKiB > 0
        readonly property var m: pane.panel.metrics
        function size(kib) { return Language.locale().formattedDataSize(kib * 1024) }
        text: "RAM  " + size(m.usedKiB ?? 0) + " / " + size(m.totalKiB ?? 0)
            + (m.availableKiB >= 0 ? Language.text("    Kullanılabilir ") + size(m.availableKiB) : "")
            + (m.swapTotalKiB > 0 ? "\nTakas  " + size(m.swapTotalKiB - m.swapFreeKiB) + " / " + size(m.swapTotalKiB) : "")
        color: pane.panel.muted; wrapMode: Text.WordWrap; font.pixelSize: 11
    }
    Text {
        text: Language.text("Uygulamaya göre bellek · RSS")
        color: pane.panel.ink
        font { pixelSize: 13; weight: Font.DemiBold }
    }
    Component.onCompleted: pane.panel.session.refreshMemoryApps?.()
    Timer { interval: 5000; running: pane.visible; repeat: true; onTriggered: pane.panel.session.refreshMemoryApps?.() }
    ListView {
        id: apps
        Layout.fillWidth: true; Layout.fillHeight: true
        clip: true
        model: pane.panel.session.memoryApps ?? []
        ScrollBar.vertical: ScrollBar {}
        delegate: RowLayout {
            required property var modelData
            width: apps.width - 10; height: 27
            Text {
                Layout.fillWidth: true; Layout.minimumWidth: 0
                text: modelData.name; textFormat: Text.PlainText; elide: Text.ElideMiddle
                color: pane.panel.ink; font.pixelSize: 12
            }
            Text {
                text: modelData.processes > 1 ? modelData.processes + Language.text(" süreç") : ""
                color: pane.panel.muted; font.pixelSize: 10
            }
            Text {
                text: Language.locale().formattedDataSize(modelData.kib * 1024)
                color: pane.panel.ink; font.pixelSize: 12
            }
        }
    }
}
