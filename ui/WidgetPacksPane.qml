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
    readonly property bool duplicate: !!candidate && installed.some(pack => pack.id === candidate.id)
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
                text: Language.text("Yerel işlemci, bellek, pil, disk boş alanı, saat ve odak süresi. Kod veya ağ erişimi yok.")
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
                        Language.text("Saat"), Language.text("Odak"), Language.text("Disk")]
                    enabled: !page.blocked && page.panel.widgetPackState.ok
                    Layout.preferredWidth: 93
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
            Repeater {
                model: page.installed
                RowLayout {
                    id: row
                    required property var modelData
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
