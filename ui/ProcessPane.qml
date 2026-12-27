pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."
import "Language.js" as Language

ColumnLayout {
    id: pane
    objectName: "processMiniPane"
    required property var panel
    readonly property var source: panel.processMonitor
    readonly property bool supported: source?.supported === true
    readonly property bool blocked: panel.presentationMode || panel.safeMode || panel.mirror
                                    || panel.tools?.clipboardPrivate === true || source?.blocked === true
    readonly property bool requested: supported && !blocked && visible && panel.mode === "processes"
    property bool ready: false
    property bool subscribed: false
    readonly property bool cpuSupported: source?.cpuSupported !== false
    property string sorting: cpuSupported ? "cpu" : "ram"
    onCpuSupportedChanged: if (!cpuSupported && sorting === "cpu") sorting = "ram"
    // Keep the name and PID usable when the popover is narrower or text enlarged.
    readonly property bool compact: width < Math.max(300, Look.type(290))
    readonly property var rows: {
        if (!requested) return []
        const needle = search.text.trim().toLocaleLowerCase()
        const result = Array.from(source?.rows ?? []).filter(row => !needle
            || String(row.name ?? "").toLocaleLowerCase().includes(needle) || String(row.pid).includes(needle))
        return result.sort((a, b) => {
            if (sorting === "name") return String(a.name).localeCompare(String(b.name)) || a.pid - b.pid
            if (sorting === "ram") return (b.ramBytes ?? -1) - (a.ramBytes ?? -1) || a.pid - b.pid
            return (b.cpu ?? -1) - (a.cpu ?? -1) || (b.ramBytes ?? -1) - (a.ramBytes ?? -1) || a.pid - b.pid
        })
    }
    spacing: Look.gap
    function follow() {
        if (requested && !subscribed) { source.watch(true); subscribed = true }
        else if (!requested && subscribed) { source.watch(false); subscribed = false; search.clear() }
    }
    onRequestedChanged: if (ready) follow()
    Component.onCompleted: { ready = true; follow() }
    Component.onDestruction: if (subscribed) source?.watch(false)

    component Label: Text {
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Look.ink
        font { family: Look.family; pixelSize: Look.bodySize; weight: Font.Medium }
    }
    component Small: Label { color: Look.quiet; font.pixelSize: Look.captionSize }

    SectionHeading {
        panel: pane.panel
        title: Language.text("Süreç listesi")
        Layout.fillWidth: true
    }
    Small {
        Layout.fillWidth: true
        text: Language.text("Salt okunur · yalnız kendi süreçlerin")
    }
    PanelTextField {
        id: search
        objectName: "processSearch"
        enabled: pane.requested
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        placeholderText: Language.text("Süreç adı veya PID")
        maximumLength: 64
    }
    SegmentRow {
        visible: pane.requested
        Layout.fillWidth: true
        chosen: pane.sorting
        options: (pane.cpuSupported ? [{ value: "cpu", name: "processSortCPU", label: "CPU" }] : [])
            .concat([{ value: "ram", name: "processSortRAM", label: "RAM" },
                     { value: "name", name: "processSortName", label: Language.text("Ad") }])
        onPicked: value => pane.sorting = value
    }
    RowLayout {
        visible: pane.requested && !pane.compact
        Layout.fillWidth: true
        spacing: Look.unit
        Small { Layout.fillWidth: true; text: Language.text("Süreç · PID") }
        Small { Layout.preferredWidth: 70; horizontalAlignment: Text.AlignRight; text: "CPU %" }
        Small { Layout.preferredWidth: 89; horizontalAlignment: Text.AlignRight; text: "RAM · RSS" }
    }
    ListView {
        id: list
        objectName: "processMiniList"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: Look.unit
        model: pane.rows
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: PanelCard {
            id: row
            required property var modelData
            width: Math.max(0, list.width - 7)
            height: pane.compact ? Math.max(54, Look.type(50)) : 44
            GridLayout {
                anchors.fill: parent
                anchors.leftMargin: Look.gap; anchors.rightMargin: Look.gap
                anchors.topMargin: Look.unit; anchors.bottomMargin: Look.unit
                rowSpacing: 1; columnSpacing: Look.unit
                columns: pane.compact ? 2 : 4
                rows: 2
                SymbolIcon {
                    visible: !pane.compact
                    Layout.row: 0; Layout.column: 0; Layout.rowSpan: 2
                    name: "terminal"; ink: Look.quiet
                    Layout.preferredWidth: 17; Layout.preferredHeight: 17
                }
                Label {
                    Layout.row: 0; Layout.column: pane.compact ? 0 : 1
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    text: row.modelData.name || Language.text("Süreç")
                }
                Small {
                    Layout.row: pane.compact ? 0 : 1; Layout.column: 1
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    horizontalAlignment: pane.compact ? Text.AlignRight : Text.AlignLeft
                    text: "PID " + row.modelData.pid
                }
                Label {
                    Layout.row: pane.compact ? 1 : 0; Layout.column: pane.compact ? 0 : 2
                    Layout.rowSpan: pane.compact ? 1 : 2
                    Layout.fillWidth: pane.compact
                    Layout.preferredWidth: pane.compact ? -1 : 70
                    horizontalAlignment: pane.compact ? Text.AlignLeft : Text.AlignRight
                    text: (pane.compact ? "CPU " : "") + (row.modelData.cpu >= 0 ? Language.locale().toString(row.modelData.cpu, "f", 1) + " %" : "–")
                    color: row.modelData.cpu >= 0 ? Look.ink : Look.quiet
                }
                Label {
                    Layout.row: pane.compact ? 1 : 0; Layout.column: pane.compact ? 1 : 3
                    Layout.rowSpan: pane.compact ? 1 : 2
                    Layout.fillWidth: pane.compact
                    Layout.preferredWidth: pane.compact ? -1 : 89
                    horizontalAlignment: Text.AlignRight
                    text: (pane.compact ? "RAM " : "") + (row.modelData.ramBytes >= 0 ? Language.locale().formattedDataSize(row.modelData.ramBytes, 1) : "–")
                    color: row.modelData.ramBytes >= 0 ? Look.ink : Look.quiet
                }
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: "terminal"
            title: pane.blocked ? Language.text("Özel modda süreçler gizli")
                : !pane.supported ? Language.text("Süreç listesi bu ortamda desteklenmiyor")
                : pane.source?.busy ? Language.text("Ölçülüyor…")
                : !pane.source?.sampleAvailable ? Language.text("Süreç verileri okunamadı")
                : search.text ? Language.text("Eşleşen süreç yok") : Language.text("Okunabilir kullanıcı süreci yok")
            hint: !pane.supported ? Language.text("Süreç okuma desteklenen, yetkileri yükseltilmemiş masaüstü oturumlarında kullanılabilir.")
                : pane.blocked ? Language.text("Özel veya sunum modundan çık.") : ""
        }
    }
    Small {
        Layout.fillWidth: true
        visible: pane.requested
        wrapMode: Text.WordWrap; elide: Text.ElideNone
        text: pane.source?.partial ? Language.text("Sınırlı örnek · tüm süreçler görünmeyebilir") : Language.text("%1 süreç · 2 saniyede bir").arg(pane.source?.rows?.length ?? 0)
    }
    Small {
        Layout.fillWidth: true
        visible: pane.requested
        wrapMode: Text.WordWrap; elide: Text.ElideNone
        text: pane.cpuSupported ? Language.text("CPU: tüm çekirdeklerin payı · RAM: yerleşik bellek")
            : Language.text("CPU ölçümü kullanılamıyor · RAM: yerleşik bellek")
    }
}
