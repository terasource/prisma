pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "ThemePacks.js" as ThemePacks

// A small authoring form that hands the result back to the same untrusted pack
// preview used for imported files. No implicit installation or license choice.
ColumnLayout {
    id: editor
    required property var panel
    signal produced(string code)
    property bool expanded: false
    readonly property var candidate: expanded ? ThemePacks.draft(Look.theme, {
        slug:slug.text.trim(), name:themeName.text.trim(), about:about.text.trim(), author:author.text.trim(), license:license.text.trim()
    }, {
        ground: String(Look.ground), bright: String(panel.accent), card: String(Look.slab), raised: String(Look.raised),
        chip: String(Look.chip), pressed: String(Look.pressed), quiet: String(Look.quiet), soft: String(Look.soft),
        faint: String(Look.faint), edge: String(Qt.color(Look.edge(""))),
        settings: {pace:Look.get("pace"),dockOpacity:Look.get("dockOpacity")},
        icons: {tab:panel.tabIconStyle}, glass:Object.assign({}, panel.glassPreferences)
    }) : null
    spacing: Look.gap
    PanelButton {
        objectName: "communityThemeCreate"
        Layout.fillWidth: true
        Layout.preferredHeight: Look.controlHeight
        text: editor.expanded ? Language.text("Paket düzenleyicisini kapat") : Language.text("Mevcut görünümden paket oluştur")
        symbol: editor.expanded ? "close" : "plus"
        onClicked: { editor.expanded = !editor.expanded; if (editor.expanded) themeName.forceActiveFocus() }
    }
    ColumnLayout {
        visible: editor.expanded
        Layout.fillWidth: true
        spacing: Look.gap
        component Field: PanelTextField {
            Layout.fillWidth: true; Layout.minimumWidth: 36; Layout.preferredHeight: Look.controlHeight
            Accessible.name: placeholderText
        }
        RowLayout {
            Layout.fillWidth: true; spacing: Look.gap
            Field { id:themeName; objectName:"communityDraftName"; maximumLength:32; placeholderText:Language.text("Tema adı") }
            Field { id:slug; objectName:"communityDraftSlug"; maximumLength:48; placeholderText:Language.text("Kimlik (örn. kutup-gecesi)") }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: Look.gap
            Field { id:author; objectName:"communityDraftAuthor"; maximumLength:48; placeholderText:Language.text("Yazar") }
            Field { id:license; objectName:"communityDraftLicense"; maximumLength:40; placeholderText:Language.text("Lisans (SPDX kodu)") }
        }
        Field { id:about; objectName:"communityDraftAbout"; maximumLength:140; placeholderText:Language.text("Kısa açıklama") }
        Text {
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: Language.text("Yayınlamadan önce kendi lisansını seç. Paket yalnızca renkleri, görsel biçimi ve tema ayarlarını taşır.")
            color: Look.quiet; font { family: Look.family; pixelSize: Look.captionSize }
        }
        Text {
            visible: themeName.text !== "" && slug.text !== "" && author.text !== "" && license.text !== "" && about.text !== "" && !editor.candidate
            Layout.fillWidth: true; wrapMode: Text.WordWrap
            text: Language.text("Görünüm veya paket alanları geçersiz. Kontrastı, kimliği ve cam ayarlarını kontrol et.")
            color: Look.quiet; font { family: Look.family; pixelSize: Look.captionSize }
        }
        PanelButton {
            objectName: "communityDraftPreview"
            Layout.fillWidth: true; Layout.preferredHeight: Look.controlHeight
            text: Language.text("Paketi önizle")
            enabled: !!editor.candidate
            onClicked: { editor.produced(ThemePacks.encode(editor.candidate)); editor.expanded = false }
        }
    }
}
