pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Language.js" as Language

ColumnLayout {
    id: page
    required property var panel
    readonly property var options: [{ name: Language.text("Aktif projenin profili"), id: "" }]
        .concat(panel.layouts?.profiles ?? [])
    readonly property int selectedProfileIndex: options.findIndex(row => row.id === panel.monitorSuggestionProfile)
    spacing: 8

    SectionHeading {
        panel: page.panel
        title: Language.text("Ekran kuralları")
        Layout.fillWidth: true
        PanelButton {
            text: Language.text("Görünüm")
            symbol: "appearance"
            accent: page.panel.accent
            onClicked: page.panel.toggle("appearance")
        }
    }

    CompactCheckBox {
        objectName: "monitorSuggestionToggle"
        text: Language.text("Ek ekran takılınca düzen öner")
        checked: page.panel.suggestOnSecondMonitor
        onToggled: page.panel.suggestOnSecondMonitor = checked
    }
    PanelComboBox {
        id: targetPicker
        objectName: "monitorSuggestionProfile"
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
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: page.panel.suggestOnSecondMonitor && page.selectedProfileIndex < 0
            ? Language.text("Seçili profil artık yok; yeni bir profil seç.")
            : Language.text("Öneri profil menüsünde görünür; pencereler kendiliğinden taşınmaz.")
        color: page.panel.muted
    }
    Rectangle { Layout.fillWidth: true; height: 1; color: "#30ffffff" }
    CompactCheckBox {
        objectName: "monitorAdaptToggle"
        text: Language.text("Tek ekrana dönünce aktif düzeni uyarla")
        checked: page.panel.adaptOnDisconnect
        onToggled: page.panel.adaptOnDisconnect = checked
    }
    Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: Language.text("Yalnızca aynı açık pencereler ve yeterli sanal masaüstü varsa çalışır. Uygulama başlatmaz.")
        color: page.panel.muted
    }
    Item { Layout.fillHeight: true }
}
