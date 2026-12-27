import QtQuick
import QtQuick.Layouts
import "."
import "Language.js" as Language

ColumnLayout {
    id: page
    required property var panel
    readonly property var plan: panel.appearanceIntentPlan
    objectName: "appearanceIntentPane"
    spacing: Look.gap
    Text {
        Layout.fillWidth: true
        text: Language.text("Görünüm önerisi") + (page.plan ? " · " + Language.text(page.plan.intent) : "")
        color: page.panel.ink
        elide: Text.ElideRight
        font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
    }
    Text {
        objectName: "appearanceIntentStatus"
        Layout.fillWidth: true
        text: !page.plan ? "" : page.plan.applied && page.panel.appearanceIntentCanUndo ? Language.text("Görünüm uygulandı")
            : page.panel.appearanceIntentCanApply ? Language.text(page.plan.external ? "Ajan yalnızca önizleme istedi · Uygulama sana ait" : "Yerel eşleştirme · Yalnızca önizleme")
              : Language.text("Görünüm değişti; yeniden önizle")
        color: page.panel.muted
        wrapMode: Text.WordWrap
        font { family: page.panel.typeface; pixelSize: Look.captionSize }
    }
    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Look.gap
        Repeater {
            model: page.plan ? [{ theme: page.plan.currentSpecimen, label: "Mevcut görünüm", prefix: "intentCurrent" },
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
            text: Language.text("Önceki görünüme dön")
            symbol: "undo"
            onClicked: page.panel.undoAppearanceIntent()
        }
    }
}
