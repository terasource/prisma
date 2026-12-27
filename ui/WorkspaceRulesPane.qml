pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."
import "Language.js" as Language

ColumnLayout {
    id: page
    required property var panel
    readonly property var options: [{ name: Language.text("Aktif projenin profili"), id: "" }]
        .concat(panel.layouts?.profiles ?? [])
    readonly property int selectedProfileIndex: options.findIndex(row => row.id === panel.monitorSuggestionProfile)
    readonly property var proposal: panel.contextProposal ?? null
    readonly property bool contextBlocked: panel.safeMode === true || panel.presentationMode === true
        || panel.tools?.clipboardPrivate === true || panel.tools?.presentationMode === true
    spacing: Look.gap

    SectionHeading {
        panel: page.panel
        title: Language.text("Bağlam kuralları")
        Layout.fillWidth: true
        PanelButton {
            text: Language.text("Görünüm")
            symbol: "appearance"
            accent: page.panel.accent
            onClicked: page.panel.toggle("appearance")
        }
    }

    ScrollView {
        id: scroll
        Layout.fillHeight: true
        Layout.fillWidth: true
        contentWidth: availableWidth
        contentHeight: body.implicitHeight
        clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical.policy: ScrollBar.AlwaysOn
        ColumnLayout {
            id: body
            width: scroll.availableWidth
            spacing: Look.gap

            PanelCard {
                id: suggestion
                objectName: "contextSuggestionCard"
                visible: !!page.proposal && !page.contextBlocked
                Layout.fillWidth: true
                implicitHeight: reviewContent.implicitHeight + 2 * Look.inset
                stain: "plum"
                ColumnLayout {
                    id: reviewContent
                    anchors.fill: parent; anchors.margins: Look.inset
                    spacing: Look.unit
                    RowLayout {
                        Layout.fillWidth: true; spacing: Look.gap
                        SymbolIcon {
                            Layout.preferredWidth: 18; Layout.preferredHeight: 18
                            name: page.proposal?.icon ?? "spark"; ink: page.panel.accent
                        }
                        Label {
                            objectName: "contextSuggestionTitle"
                            Layout.fillWidth: true
                            text: Language.text(page.proposal?.title ?? "")
                            font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
                            color: Look.ink; textFormat: Text.PlainText; elide: Text.ElideRight
                        }
                        PanelButton {
                            objectName: "contextSuggestionDismiss"
                            iconOnly: true; symbol: "close"; iconSize: 13
                            text: Language.text("Bu öneriyi kapat")
                            Layout.preferredWidth: 28; Layout.preferredHeight: 26
                            onClicked: if (page.proposal) page.panel.dismissContextSuggestion(page.proposal.rule)
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        text: Language.text(page.proposal?.detail ?? "")
                        wrapMode: Text.WordWrap; color: Look.quiet; textFormat: Text.PlainText
                        font.pixelSize: Look.captionSize
                    }
                    PanelButton {
                        objectName: "contextSuggestionReview"
                        Layout.fillWidth: true; Layout.preferredHeight: 28
                        text: Language.text("İncele · Ayar değiştirilmez")
                        selected: true; accent: page.panel.accent
                        enabled: !!page.proposal && !page.contextBlocked
                        onClicked: if (page.proposal) page.panel.reviewContextSuggestion(page.proposal.rule)
                    }
                }
            }

            Label {
                visible: !page.panel.nativeShell
                text: Language.text("Ekran düzeni")
                color: Look.ink
                font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
            }
            CompactCheckBox {
                objectName: "monitorSuggestionToggle"
                visible: !page.panel.nativeShell
                text: Language.text("Ek ekran takılınca düzen öner")
                checked: page.panel.suggestOnSecondMonitor
                onToggled: page.panel.suggestOnSecondMonitor = checked
            }
            PanelComboBox {
                id: targetPicker
                objectName: "monitorSuggestionProfile"
                visible: !page.panel.nativeShell
                Layout.fillWidth: true
                Accessible.name: Language.text("Önerilecek düzen profili")
                enabled: page.panel.suggestOnSecondMonitor
                model: page.options
                textRole: "name"
                valueRole: "id"
                currentIndex: page.selectedProfileIndex
                displayText: currentIndex < 0 ? Language.text("Önerilecek düzen profili") : currentText
                onActivated: index => page.panel.monitorSuggestionProfile = page.options[index]?.id ?? ""
            }
            Label {
                visible: !page.panel.nativeShell
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: page.panel.suggestOnSecondMonitor && page.selectedProfileIndex < 0
                    ? Language.text("Seçili profil artık yok; yeni bir profil seç.")
                    : Language.text("Öneri profil menüsünde görünür; pencereler kendiliğinden taşınmaz.")
                color: page.panel.muted
                font.pixelSize: Look.captionSize
            }
            CompactCheckBox {
                objectName: "monitorAdaptToggle"
                visible: !page.panel.nativeShell
                text: Language.text("Tek ekrana dönünce aktif düzeni uyarla")
                checked: page.panel.adaptOnDisconnect
                onToggled: page.panel.adaptOnDisconnect = checked
            }
            Label {
                visible: !page.panel.nativeShell
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: Language.text("Yalnızca aynı açık pencereler ve yeterli sanal masaüstü varsa çalışır. Uygulama başlatmaz.")
                color: page.panel.muted
                font.pixelSize: Look.captionSize
            }
            Rectangle { visible: !page.panel.nativeShell; Layout.fillWidth: true; height: 1; color: Look.hairline }
            RowLayout {
                Layout.fillWidth: true
                Label {
                    Layout.fillWidth: true
                    text: Language.text("Yalnızca bağlam önerileri")
                    color: Look.ink
                    font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
                }
                Label {
                    visible: page.contextBlocked
                    text: Language.text("Gizlilik açık")
                    color: Look.quiet; font.pixelSize: Look.captionSize
                }
            }
            CompactCheckBox {
                objectName: "contextBatteryToggle"
                enabled: !page.contextBlocked
                text: Language.text("Pil %20 veya altına düştüğünde")
                checked: page.panel.suggestContextBattery
                onToggled: page.panel.suggestContextBattery = checked
            }
            Label {
                visible: page.panel.batteryPercent < 0 || !["discharging","charging","plugged","full"].includes(page.panel.metrics?.batteryState)
                Layout.fillWidth: true; text: Language.text("Pil durumu bilinmiyor; öneri gösterilmez.")
                wrapMode: Text.WordWrap; color: Look.quiet; font.pixelSize: Look.captionSize
            }
            CompactCheckBox {
                objectName: "contextFocusToggle"
                enabled: !page.contextBlocked
                text: Language.text("Odaktayken sessiz mod kapalıysa")
                checked: page.panel.suggestContextFocus
                onToggled: page.panel.suggestContextFocus = checked
            }
            CompactCheckBox {
                objectName: "contextGameToggle"
                enabled: !page.contextBlocked && (!!page.panel.game || checked)
                text: Language.text("Algılanan oyun · Hafif görünüm kapalıysa")
                checked: page.panel.suggestContextGame
                onToggled: page.panel.suggestContextGame = checked
            }
            Label {
                visible: !page.panel.game
                Layout.fillWidth: true; text: Language.text("Oyun algılama bu platformda kullanılamıyor.")
                wrapMode: Text.WordWrap; color: Look.quiet; font.pixelSize: Look.captionSize
            }
            CompactCheckBox {
                objectName: "contextLateToggle"
                enabled: !page.contextBlocked
                text: Language.text("22:00–06:00 · Açık tema kullanılıyorsa")
                checked: page.panel.suggestContextLate
                onToggled: page.panel.suggestContextLate = checked
            }
            Label {
                Layout.fillWidth: true
                text: Language.text("Tek bir öneri gösterilir. İnceleme ilgili sayfayı veya ayar karşılaştırmasını açar; ayarlar kendiliğinden değişmez.")
                wrapMode: Text.WordWrap; color: Look.quiet; font.pixelSize: Look.captionSize
            }
        }
    }
}
