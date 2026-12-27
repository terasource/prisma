pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Layouts
import QtQuick.Controls

// Memory first, with what fills it; then the processor and the battery.
ColumnLayout {
    id: pane
    required property var panel
    readonly property var m: panel.metrics
    readonly property bool detailsRequested: visible && enabled && panel.mode === "metrics" && panel.memoryDetailsAllowed
    readonly property var programs: detailsRequested ? Array.from(panel.session.memoryApps ?? []) : []
    property bool detailsReady: false
    onDetailsRequestedChanged: if (detailsReady && detailsRequested) panel.session.refreshMemoryApps?.()
    readonly property real heaviest: Math.max(1, programs[0]?.kib ?? 1)
    function size(kib) { return Language.locale().formattedDataSize(Math.max(0, kib) * 1024, 1) }
    spacing: 9

    component Words: Text {
        color: "#f5f5f7"
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: pane.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold; features: ({ "tnum": 1 }) }
    }

    RowLayout {
        objectName: "memoryDetail"
        readonly property int value: pane.panel.memoryPercent
        visible: value >= 0
        Layout.fillWidth: true
        spacing: 14
        // Two rows of cells, filled like the modules on the board.
        Grid {
            columns: 10
            spacing: 3
            Repeater {
                model: 20
                Rectangle {
                    required property int index
                    width: 8; height: 17; radius: 2.5
                    color: index < Math.round(pane.panel.memoryPercent / 5) ? (pane.panel.memoryPercent > 90 ? "#ff453a" : "#ff9f0a") : Look.raised
                }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Words { text: pane.panel.memoryPercent + "%"; font.pixelSize: Look.type(24); font.weight: Look.heavy }
            Words { visible: pane.m.totalKiB > 0; text: pane.size(pane.m.usedKiB ?? 0) + " / " + pane.size(pane.m.totalKiB ?? 0); color: Look.quiet; font.pixelSize: Look.captionSize }
        }
        PanelButton { Layout.alignment: Qt.AlignTop; Layout.preferredWidth: 29; Layout.preferredHeight: 29; iconOnly: true; symbol: "close"; text: Language.text("Kapat"); onClicked: pane.panel.mode = "" }
    }
    Words { visible: pane.m.swapTotalKiB > 0; text: Language.text("Takas") + "  " + pane.size(pane.m.swapTotalKiB - pane.m.swapFreeKiB) + " / " + pane.size(pane.m.swapTotalKiB); color: Look.quiet; font.pixelSize: Look.captionSize }
    RowLayout {
        Layout.fillWidth: true
        spacing: 7
        Repeater {
            model: [
                { key: "cpuDetail", label: Language.text("İşlemci"), value: pane.panel.cpuPercent, tint: "#32ade6", heat: pane.m.cpuTemp ?? -1 },
                { key: "gpuDetail", label: Language.text("Ekran kartı"), value: pane.m.gpu ?? -1, tint: "#a970ff", heat: pane.m.gpuTemp ?? -1 },
                { key: "batteryDetail", label: pane.m.charging ? Language.text("Şarj oluyor") : pane.m.full ? Language.text("Pil · Dolu") : Language.text("Pil"), value: pane.panel.batteryPercent, tint: "#30d158", heat: -1 }
            ]
            PanelCard {
                id: tile
                required property var modelData
                readonly property int value: modelData.value
                objectName: modelData.key
                visible: value >= 0
                Layout.fillWidth: true
                Layout.preferredWidth: 80
                Layout.preferredHeight: 66
                Words { anchors { left: parent.left; right: heat.left; leftMargin: 11 } y: 9; text: tile.modelData.label; color: Look.soft; font.pixelSize: Look.captionSize }
                Words { id: heat; anchors { right: parent.right; rightMargin: 11 } y: 9; text: tile.modelData.heat >= 0 ? Math.round(tile.modelData.heat) + "°" : ""; color: tile.modelData.heat > 85 ? "#ff453a" : Look.quiet; font.pixelSize: Look.captionSize }
                Words { x: 11; y: 25; text: tile.value + "%"; font.pixelSize: Look.type(16) }
                Rectangle {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 11; rightMargin: 11; bottomMargin: 9 }
                    height: 4; radius: 2; color: Look.chip
                    Rectangle { width: parent.width * Math.min(100, tile.value) / 100; height: 4; radius: 2; color: tile.modelData.tint }
                }
            }
        }
    }
    Words { visible: !pane.panel.hasMetrics; text: Language.text("Sistem verileri henüz hazır değil."); color: Look.quiet }
    Words { visible: pane.detailsRequested; text: Language.text("En çok bellek kullananlar"); color: Look.quiet; font.pixelSize: Look.captionSize; Layout.topMargin: 2 }
    Component.onCompleted: {
        detailsReady = true
        if (detailsRequested) panel.session.refreshMemoryApps?.()
    }
    Timer { interval: 5000; running: pane.detailsRequested; repeat: true; onTriggered: pane.panel.session.refreshMemoryApps?.() }
    ListView {
        id: apps
        objectName: "memoryApps"
        Layout.fillWidth: true; Layout.fillHeight: true
        clip: true
        spacing: Look.unit
        boundsBehavior: Flickable.StopAtBounds
        model: pane.programs
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: RowLayout {
            id: row
            required property var modelData
            width: apps.width - 9; height: 29
            spacing: 10
            AppBadge { Layout.preferredWidth: 22; Layout.preferredHeight: 22; app: row.modelData.name; symbol: "windows"; tone: Look.quiet }
            Words { Layout.fillWidth: true; Layout.minimumWidth: 0; text: row.modelData.name; elide: Text.ElideMiddle }
            Words { text: row.modelData.processes > 1 ? row.modelData.processes + Language.text(" süreç") : ""; color: Look.faint; font.pixelSize: Look.type(10) }
            Words { Layout.preferredWidth: 62; horizontalAlignment: Text.AlignRight; text: pane.size(row.modelData.kib) }
            Rectangle {
                Layout.preferredWidth: 46; Layout.preferredHeight: 4
                radius: 2; color: Look.raised
                Rectangle { width: Math.max(4, parent.width * row.modelData.kib / pane.heaviest); height: 4; radius: 2; color: "#ff9f0a" }
            }
        }
    }
}
