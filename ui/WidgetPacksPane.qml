pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "WidgetPacks.js" as WidgetPacks

ColumnLayout {
    id: page
    required property var panel
    readonly property bool blocked: panel.widgetPacksBlocked !== false
    readonly property var installed: blocked ? [] : panel.installedWidgetPacks
    readonly property var candidate: blocked ? null : WidgetPacks.parse(code.text)
    readonly property var review: WidgetPacks.preflight(candidate)
    readonly property bool duplicate: !!candidate && installed.some(pack => pack.id === candidate.id)
    // Preview samples never reorder installed cards; the user explicitly
    // moves an installed row after clearing or installing a candidate.
    readonly property bool orderAllowed: !blocked && !candidate && panel.widgetPackState.ok
        && !panel.pendingAppearanceTrial && panel.mode === "widgetPacks"
    function moveInstalled(id, delta, expectedStore) {
        if (!orderAllowed || !panel.moveWidgetPack(id, delta, expectedStore)) return
        const updatedStore = panel.widgetPackStore
        Qt.callLater(() => {
            if (!page.visible || !page.orderAllowed || page.panel.widgetPackStore !== updatedStore) return
            for (let i = 0; i < installedRows.count; ++i) {
                const moved = installedRows.itemAt(i)
                if (moved?.modelData.id === id) {
                    moved.focusMove(delta)
                    break
                }
            }
        })
    }
    spacing: Look.gap
    objectName: "widgetPacksPane"
    onBlockedChanged: if (blocked) { code.clear(); result.text = "" }

    SectionHeading { panel: page.panel; title: Language.text("Widget paketleri"); Layout.fillWidth: true }
    ScrollView {
        id: scroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ColumnLayout {
            width: scroll.availableWidth
            spacing: Look.gap
            Text {
                Layout.fillWidth: true
                text: Language.text("Yerel metrikler, saat, odak süresi ve izinli ağ hızı. Kod veya ağ isteği yok.")
                color: Look.quiet
                wrapMode: Text.WordWrap
                font { family: page.panel.typeface; pixelSize: Look.captionSize }
            }
            Text {
                Layout.fillWidth: true
                visible: !page.blocked && !page.panel.widgetPackState.ok
                text: Language.text("Widget kayıtları geçersiz; değiştirilmedi.")
                color: "#ffad9d"
                wrapMode: Text.WordWrap
                font.pixelSize: Look.captionSize
            }
            RowLayout {
                Layout.fillWidth: true
                PanelTextField {
                    id: code
                    objectName: "widgetPackCode"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 32
                    Layout.preferredHeight: Look.controlHeight
                    maximumLength: WidgetPacks.maxCode + 1
                    enabled: !page.blocked && page.panel.widgetPackState.ok
                    placeholderText: Language.text("Widget manifestini yapıştır")
                    Accessible.name: placeholderText
                    onTextChanged: result.text = ""
                }
                PanelComboBox {
                    id: exampleType
                    objectName: "widgetPackExampleType"
                    Accessible.name: Language.text("Örnek widget türü")
                    model: [Language.text("İşlemci"), Language.text("Bellek"), Language.text("Pil"),
                        Language.text("Saat"), Language.text("Odak"), Language.text("Disk"),
                        Language.text("İndirme"), Language.text("Yükleme")]
                    enabled: !page.blocked && page.panel.widgetPackState.ok
                    Layout.preferredWidth: 116
                    Layout.preferredHeight: Look.controlHeight
                }
                PanelButton {
                    objectName: "widgetPackExample"
                    text: Language.text("Örnek")
                    enabled: !page.blocked && page.panel.widgetPackState.ok
                    Layout.preferredHeight: Look.controlHeight
                    onClicked: { code.text = WidgetPacks.examples[exampleType.currentIndex] ?? WidgetPacks.example; code.forceActiveFocus() }
                }
            }
            Loader {
                active: !!page.candidate
                visible: active
                Layout.fillWidth: true
                Layout.preferredHeight: item?.implicitHeight ?? 0
                sourceComponent: ManifestMetricCard {
                    panel: page.panel
                    pack: page.candidate
                    sample: true
                }
            }
            Text {
                objectName: "widgetPackPreflight"
                Layout.fillWidth: true
                visible: !!page.review
                text: page.review ? Language.text("Paket erişimi: %1. Kod, dosya veya harici istek yok.").arg(Language.text(({
                    cpuPercent:"Mevcut toplam işlemci yüzdesi", memoryPercent:"Mevcut toplam bellek yüzdesi",
                    batteryPercent:"Mevcut pil yüzdesi", localClock:"Yerel saat",
                    countdownRemaining:"Odak sayacının kalan süresi", homeAvailablePercent:"Ev diski boş alan yüzdesi",
                    downloadRate:"Mevcut toplam indirme hızı", uploadRate:"Mevcut toplam yükleme hızı"
                })[page.review.reading])) : ""
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                color: Look.quiet
                font.pixelSize: Look.captionSize
            }
            Text {
                Layout.fillWidth: true
                visible: page.review?.requiresExistingNetworkOptIn === true
                text: Language.text("Canlı hız için alt bardaki internet hızı açık olmalı.")
                color: Look.quiet
                font.pixelSize: Look.captionSize
                wrapMode: Text.WordWrap
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: code.text.trim() === "" ? Language.text("En fazla 3 kompakt widget")
                        : !page.candidate ? Language.text("Geçersiz widget manifesti")
                        : page.duplicate ? Language.text("Bu widget zaten yüklü")
                        : page.installed.length >= WidgetPacks.maximum ? Language.text("Widget kapasitesi dolu")
                        : Language.text("Örnek önizleme · canlı ölçüm değil")
                    color: Look.quiet
                    font.pixelSize: Look.captionSize
                }
                PanelButton {
                    objectName: "widgetPackInstall"
                    Layout.preferredHeight: Look.controlHeight
                    text: Language.text("Ekle")
                    symbol: "plus"
                    enabled: !page.blocked && page.panel.widgetPackState.ok && !!page.candidate && !page.duplicate
                        && page.installed.length < WidgetPacks.maximum
                    onClicked: {
                        if (page.panel.installWidgetPack(code.text)) {
                            code.clear()
                            result.text = Language.text("Widget genel görünüme eklendi.")
                        }
                    }
                }
            }
            Text {
                id: result
                Layout.fillWidth: true
                visible: text !== ""
                textFormat: Text.PlainText
                color: Look.quiet
                wrapMode: Text.WordWrap
                font.pixelSize: Look.captionSize
            }
            Text {
                Layout.fillWidth: true
                text: Language.text("Yüklü widget paketleri") + " · " + page.installed.length + "/" + WidgetPacks.maximum
                color: page.panel.ink
                font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
            }
            Text {
                Layout.fillWidth: true
                visible: page.installed.length > 1
                text: Language.text(page.candidate ? "Örnek önizlemesini temizle veya ekle" : "Genel görünüm sırası · ↑ ↓")
                color: Look.quiet
                font.pixelSize: Look.captionSize
            }
            Repeater {
                id: installedRows
                model: page.installed
                RowLayout {
                    id: row
                    required property var modelData
                    required property int index
                    property string storeSnapshot: ""
                    Component.onCompleted: storeSnapshot = page.panel.widgetPackStore
                    function focusMove(delta) {
                        const preferred = delta < 0 ? up : down
                        const alternate = delta < 0 ? down : up
                        if (preferred.enabled) preferred.forceActiveFocus(Qt.TabFocusReason)
                        else if (alternate.enabled) alternate.forceActiveFocus(Qt.TabFocusReason)
                    }
                    Layout.fillWidth: true
                    spacing: Look.gap
                    SymbolIcon { name: WidgetPacks.symbol(row.modelData.metric); ink: page.panel.accent; Layout.preferredWidth: 16; Layout.preferredHeight: 16 }
                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.id.slice("community.widget.".length)
                        textFormat: Text.PlainText; elide: Text.ElideRight
                        color: page.panel.ink
                        font { family: page.panel.typeface; pixelSize: Look.bodySize }
                    }
                    PanelButton {
                        id: up
                        objectName: "widgetPackUp-" + row.modelData.id
                        text: Language.text("Yukarı taşı: %1").arg(row.modelData.id.slice("community.widget.".length))
                        iconOnly: true; symbol: "up"; iconSize: 14
                        Accessible.name: text
                        focusPolicy: Qt.StrongFocus
                        enabled: page.orderAllowed && row.index > 0 && row.storeSnapshot === page.panel.widgetPackStore
                        Layout.preferredWidth: 28; Layout.preferredHeight: 28
                        onClicked: page.moveInstalled(row.modelData.id, -1, row.storeSnapshot)
                    }
                    PanelButton {
                        id: down
                        objectName: "widgetPackDown-" + row.modelData.id
                        text: Language.text("Aşağı taşı: %1").arg(row.modelData.id.slice("community.widget.".length))
                        iconOnly: true; symbol: "down"; iconSize: 14
                        Accessible.name: text
                        focusPolicy: Qt.StrongFocus
                        enabled: page.orderAllowed && row.index < page.installed.length - 1 && row.storeSnapshot === page.panel.widgetPackStore
                        Layout.preferredWidth: 28; Layout.preferredHeight: 28
                        onClicked: page.moveInstalled(row.modelData.id, 1, row.storeSnapshot)
                    }
                    PanelButton {
                        objectName: "widgetPackCopy-" + row.modelData.id
                        text: Language.text("Widget manifestini kopyala"); iconOnly: true; symbol: "copy"
                        Accessible.name: text + " · " + row.modelData.id.slice("community.widget.".length)
                        enabled: !page.blocked && !!page.panel.clips
                        Layout.preferredWidth: 30; Layout.preferredHeight: 28
                        onClicked: {
                            const manifest = page.panel.exportWidgetPack(row.modelData.id)
                            if (manifest) page.panel.clips.copy(manifest)
                        }
                    }
                    PanelButton {
                        objectName: "widgetPackRemove-" + row.modelData.id
                        text: Language.text("Widget paketini kaldır"); iconOnly: true; symbol: "trash"
                        Accessible.name: text + " · " + row.modelData.id.slice("community.widget.".length)
                        enabled: !page.blocked
                        Layout.preferredWidth: 30; Layout.preferredHeight: 28
                        onClicked: page.panel.removeWidgetPack(row.modelData.id)
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }
    }
    PanelButton {
        objectName: "widgetPackBack"
        Layout.fillWidth: true
        text: Language.text("Genel görünüme dön")
        enabled: !page.blocked
        onClicked: page.panel.toggle("overview", true)
    }
}
