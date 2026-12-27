import QtQuick
import QtQuick.Layouts
import "."
import "Language.js" as Language

ColumnLayout {
    id: page
    required property var panel
    readonly property var plan: panel.appearanceIntentPlan
    readonly property bool today: plan?.kind === "today"
    readonly property bool dockClock: plan?.kind === "dock-clock"
    readonly property bool gameLight: plan?.kind === "game-light"
    readonly property bool focusQuiet: plan?.kind === "focus-quiet"
    readonly property bool contextualToggle: gameLight || focusQuiet
    readonly property var groupNames: ({apps:"Uygulamalar",status:"Bilgiler",tray:"Bildirim alanı",clock:"Saat"})
    objectName: "appearanceIntentPane"
    spacing: Look.gap
    Text {
        Layout.fillWidth: true
        text: Language.text(page.dockClock ? "Genel dock yerleşimi" : page.today ? "Bugün yerleşimi" : page.focusQuiet ? "Ayar önerisi" : "Görünüm önerisi") + (page.plan ? " · " + Language.text(page.plan.intent) : "")
        color: page.panel.ink
        elide: Text.ElideRight
        font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
    }
    Text {
        objectName: "appearanceIntentStatus"
        Layout.fillWidth: true
        text: !page.plan ? "" : page.today && !page.plan.applied && page.plan.beforeSide === page.plan.side && page.panel.organizerTodaySide === page.plan.side
            ? Language.text("Bugün zaten bu konumda.")
            : page.plan.applied && page.panel.appearanceIntentCanUndo ? Language.text(page.dockClock ? "Genel dock yerleşimi uygulandı" : page.today ? "Bugün yerleşimi uygulandı" : page.focusQuiet ? "Sessiz odak uygulandı" : "Görünüm uygulandı")
            : page.plan.contextInvalidated ? Language.text("Bağlam değişti; bu öneri artık geçerli değil.")
            : page.panel.appearanceIntentCanApply ? Language.text(page.plan.contextRule ? "Bağlam önerisi · Uygulama sana ait" : page.plan.external ? (page.dockClock ? "Ajan önizlemesi · Yalnızca genel sıra · Uygulama sana ait" : "Ajan yalnızca önizleme istedi · Uygulama sana ait") : page.dockClock ? "Yalnızca genel sıra · Ekrana özel sıralar değişmez" : page.today
                ? (page.plan.side === "off" ? "Yerel yerleşim · Pano açılmaz" : "Pano açılmaz · 640 px ve üstünde görünür")
                : "Yerel eşleştirme · Yalnızca önizleme")
              : Language.text(page.today || page.dockClock ? "Yerleşim değişti; yeniden önizle" : "Görünüm değişti; yeniden önizle")
        color: page.panel.muted
        wrapMode: Text.WordWrap
        font { family: page.panel.typeface; pixelSize: Look.captionSize }
    }
    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Look.gap
        visible: !page.today && !page.dockClock && !page.contextualToggle
        Repeater {
            model: page.plan && !page.today && !page.dockClock && !page.contextualToggle ? [{ theme: page.plan.currentSpecimen, label: "Mevcut görünüm", prefix: "intentCurrent" },
                { theme: page.plan.candidate, label: "Önerilen tema", prefix: "intentCandidate" }] : []
            delegate: ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 4
                Text {
                    Layout.fillWidth: true
                    text: Language.text(modelData.label)
                    color: page.panel.muted
                    elide: Text.ElideRight
                    font { family: page.panel.typeface; pixelSize: Look.captionSize }
                }
                ThemePreview {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 75
                    theme: modelData.theme
                    previewPrefix: modelData.prefix
                    chosen: modelData.prefix === "intentCandidate"
                    selectionColor: page.panel.accent
                }
            }
        }
    }
    ColumnLayout {
        visible: page.contextualToggle
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Look.gap
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Look.gap
            Repeater {
                model: page.contextualToggle ? [{ enabled: page.plan.beforeEnabled, label: "Mevcut ayar", name: page.gameLight ? "intentGameEffectsBefore" : "intentFocusQuietBefore" },
                    { enabled: page.plan.afterEnabled, label: "Önerilen ayar", name: page.gameLight ? "intentGameEffectsAfter" : "intentFocusQuietAfter" }] : []
                delegate: PanelCard {
                    id: effectsCard
                    required property var modelData
                    objectName: modelData.name
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    accent: page.panel.accent
                    lit: modelData.enabled
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: Look.inset
                        spacing: Look.unit
                        Text {
                            Layout.fillWidth: true
                            text: Language.text(effectsCard.modelData.label)
                            color: Look.quiet
                            elide: Text.ElideRight
                            font { family: page.panel.typeface; pixelSize: Look.captionSize }
                        }
                        RowLayout {
                            spacing: Look.gap
                            SymbolIcon { Layout.preferredWidth: 16; Layout.preferredHeight: 16; name: page.gameLight ? "gamepad" : "timer"; ink: page.panel.accent }
                            Text {
                                text: Language.text(effectsCard.modelData.enabled ? "Açık" : "Kapalı")
                                color: Look.ink
                                font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: Language.text(page.focusQuiet
                                ? (effectsCard.modelData.enabled ? "Mevcut sessiz odak filtreleri etkin oturumlarda uygulanır." : "Sessiz odak filtreleri devreye girmez.")
                                : (effectsCard.modelData.enabled ? "Oyun sırasında gölge, ışıma ve bulanıklık kapanır." : "Oyun sırasında tema efektleri kullanılabilir."))
                            color: Look.quiet
                            wrapMode: Text.WordWrap
                            font { family: page.panel.typeface; pixelSize: Look.captionSize }
                        }
                        Item { Layout.fillHeight: true }
                    }
                }
            }
        }
        Text {
            visible: page.focusQuiet
            Layout.fillWidth: true
            text: Language.text(page.plan?.approvals === true ? "Mevcut tercihin: Sessiz odakta onaylar gösterilir." : "Mevcut tercihin: Sessiz odakta onaylar gösterilmez.")
            color: page.plan?.approvals === true ? page.panel.muted : page.panel.accent
            wrapMode: Text.WordWrap
            font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
        }
        Text {
            Layout.fillWidth: true
            text: Language.text(page.focusQuiet
                ? "Mevcut filtreler ve sessiz saatler korunur. Tercih sonraki odak oturumları için de geçerli; sistemin sessiz modu değişmez."
                : "Bu tercih gelecekteki oyunlarda da geçerli. Tema, genel hafif görünüm ve sistem ayarları değişmez.")
            color: page.panel.muted
            wrapMode: Text.WordWrap
            font { family: page.panel.typeface; pixelSize: Look.captionSize }
        }
    }
    RowLayout {
        visible: page.today
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Look.gap
        Repeater {
            model: page.today ? [{ side: page.plan.beforeSide, label: "Mevcut yerleşim", name: "intentTodayBefore" },
                { side: page.plan.side, label: "Önerilen yerleşim", name: "intentTodayAfter" }] : []
            delegate: ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Look.unit
                Text {
                    Layout.fillWidth: true
                    text: Language.text(modelData.label)
                    color: page.panel.muted
                    elide: Text.ElideRight
                    font { family: page.panel.typeface; pixelSize: Look.captionSize }
                }
                TodayPlacementPreview {
                    objectName: modelData.name
                    side: modelData.side
                    chosen: modelData.name === "intentTodayAfter"
                    selectionColor: page.panel.accent
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 90
                }
            }
        }
    }
    ColumnLayout {
        visible: page.dockClock
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Look.unit
        Repeater {
            model: page.dockClock ? [{label:"Mevcut yerleşim", order:page.plan.beforeOrder, name:"intentDockBefore"},
                {label:"Önerilen yerleşim", order:page.plan.afterOrder, name:"intentDockAfter"}] : []
            delegate: ColumnLayout {
                required property var modelData
                id: orderPreview
                objectName: modelData.name
                property var order: modelData.order
                Layout.fillWidth: true
                spacing: 3
                Text {
                    Layout.fillWidth: true
                    text: Language.text(modelData.label)
                    color: page.panel.muted
                    font { family: page.panel.typeface; pixelSize: Look.captionSize }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Repeater {
                        model: orderPreview.order
                        delegate: PanelCard {
                            id: groupChip
                            required property string modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            accent: page.panel.accent
                            lit: modelData === "clock"
                            Text {
                                anchors.fill: parent; anchors.margins: 3
                                text: Language.text(page.groupNames[groupChip.modelData])
                                color: Look.ink
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium }
                            }
                        }
                    }
                }
            }
        }
        Text {
            Layout.fillWidth: true
            text: Language.text("Genel sırayı kullanan ekranlar değişir. Ekrana özel sıra ve diğer dock ayarları korunur.")
            color: page.panel.muted
            wrapMode: Text.WordWrap
            font { family: page.panel.typeface; pixelSize: Look.captionSize }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        PanelButton {
            objectName: "appearanceIntentCancel"
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            text: page.plan?.applied ? Language.text("Kapat") : Language.text("Vazgeç")
            onClicked: page.panel.mode = ""
        }
        PanelButton {
            objectName: "appearanceIntentApply"
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            visible: !page.plan?.applied
            enabled: page.panel.appearanceIntentCanApply
            selected: true
            text: Language.text("Uygula")
            onClicked: page.panel.confirmAppearanceIntent()
        }
        PanelButton {
            objectName: "appearanceIntentUndo"
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            visible: page.plan?.applied === true
            enabled: page.panel.appearanceIntentCanUndo
            text: Language.text(page.contextualToggle ? "Önceki ayara dön" : page.today || page.dockClock ? "Önceki yerleşime dön" : "Önceki görünüme dön")
            symbol: "undo"
            onClicked: page.panel.undoAppearanceIntent()
        }
    }
}
