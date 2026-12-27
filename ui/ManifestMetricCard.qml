pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "WidgetPacks.js" as WidgetPacks

// The exact same structural surface serves the sample preview and the installed
// local metric. The manifest cannot select any executable or data provider.
PanelWidgetSurface {
    id: card
    required property var pack
    property bool sample: false
    readonly property bool ready: panel.widgetPacksBlocked === false && WidgetPacks.valid(pack)
    readonly property var reading: {
        if (!ready) return null
        if (sample) return WidgetPacks.sampleReading(pack)
        if (WidgetPacks.networkMetric(metric)) {
            // The existing explicit dock speed opt-in also governs these
            // local cards; no sample, live read or added polling can bypass it.
            if (panel.todayNetworkOptIn !== true || typeof panel.todayNetworkNow !== "function") return null
            return WidgetPacks.networkReading(pack, panel.metrics, panel.todayNetworkNow(), true)
        }
        if (metric === "homeDiskFree") return WidgetPacks.widgetReading(pack, panel.homeVolume)
        if (metric === "clock") return WidgetPacks.widgetReading(pack, panel.clock)
        if (metric === "focus") return WidgetPacks.widgetReading(pack, {
            active: panel.timerRunning === true || panel.focusSessionStarted === true || panel.timerFinished === true,
            seconds: panel.remainingSeconds, minutes: panel.timerMinutes
        })
        return WidgetPacks.widgetReading(pack, panel.metrics?.[metric])
    }
    readonly property string metric: ready ? pack.metric : ""
    readonly property string label: ({cpu:Language.text("İşlemci"),memory:Language.text("Bellek"),battery:Language.text("Pil"),
        clock:Language.text("Saat"),focus:Language.text("Odak süresi (kalan)"),homeDiskFree:Language.text("Disk boş alanı"),
        networkDown:Language.text("İndirme hızı"),networkUp:Language.text("Yükleme hızı")})[metric] ?? ""
    readonly property bool bar: ready && pack.style === "bar"
    readonly property string displayed: reading?.bytesPerSecond !== undefined
        ? Language.text("%1/sn").arg(reading.bytesPerSecond < 1024 ? reading.bytesPerSecond + " B"
            : Language.locale().formattedDataSize(reading.bytesPerSecond, 1, Locale.DataSizeIecFormat))
        : reading?.text ?? "—"
    readonly property real progress: reading?.progress ?? 0
    objectName: sample ? "widgetPackPreviewCard" : ready ? "widgetPackCard-" + pack.id : ""
    visible: ready
    implicitHeight: 62
    radius: Look.controlRadius
    Accessible.name: label + " · " + displayed + (sample ? " · " + Language.text("Örnek değer") : "")
    Accessible.description: metric === "homeDiskFree" ? Language.text("Ev dizininin bulunduğu disk")
        + (sample || !reading ? "" : " · " + Language.text("Son alınan ölçüm; zamanı bilinmiyor")) : ""

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 9
        spacing: 2
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            SymbolIcon {
                name: WidgetPacks.symbol(card.metric)
                ink: card.panel.accent
                Layout.preferredWidth: 13
                Layout.preferredHeight: 13
            }
            Text {
                Layout.fillWidth: true
                text: card.label
                textFormat: Text.PlainText
                color: Look.soft
                elide: Text.ElideRight
                font { family: card.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Text {
                objectName: card.sample ? "widgetPackPreviewValue" : card.ready ? "widgetPackValue-" + card.pack.id : ""
                text: card.displayed
                textFormat: Text.PlainText
                color: card.panel.ink
                font { family: card.panel.typeface; pixelSize: card.bar || WidgetPacks.networkMetric(card.metric) ? Look.type(16) : Look.type(21); weight: Look.heavy; features: ({"tnum":1}) }
            }
            Item { Layout.fillWidth: true }
            Text {
                visible: card.sample || (card.metric === "homeDiskFree" && !!card.reading)
                text: Language.text(card.sample ? "Örnek değer" : "Son ölçüm")
                color: Look.quiet
                font.pixelSize: Look.type(10)
                elide: Text.ElideRight
                Layout.maximumWidth: Math.max(0, card.width - 58)
            }
        }
        Rectangle {
            visible: card.bar
            Layout.fillWidth: true
            Layout.preferredHeight: 3
            color: Look.chip
            radius: 1.5
            Rectangle {
                anchors.left: parent.left
                height: parent.height
                width: parent.width * card.progress / 100
                color: card.panel.accent
                radius: 1.5
            }
        }
    }
}
