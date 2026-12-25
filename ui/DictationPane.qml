import QtQuick
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// Shown until the language model is there; afterwards speaking needs no page.
ColumnLayout {
    id: page
    required property var panel
    readonly property var source: panel.dictation
    readonly property bool fetching: source?.stage === "fetching"
    spacing: 12
    SectionHeading { panel: page.panel; title: Language.text("Konuşarak yazma"); Layout.fillWidth: true }
    Text {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: !page.source?.available ? Language.text("Konuşma tanıma programı bulunamadı. whisper-cpp paketini kurman gerekiyor.")
            : page.source.ready ? Language.text("Meta+Shift+Boşluk ile başla, konuş, aynı kısayolla bitir. Söylediklerin yazdığın yere gelir. Ses bilgisayarından çıkmaz.")
            : Language.text("Önce Türkçe ve İngilizce bilen dil modeli inmeli. Bir kere iner, sonra internetsiz çalışır.")
        color: "#d5d5d9"
        font { family: page.panel.typeface; pixelSize: 13; weight: Font.Medium }
        lineHeight: 1.25
    }
    GlowBar { Layout.fillWidth: true; visible: page.fetching; tone: page.panel.accent; progress: (page.source?.fetched ?? 0) / 100 }
    PanelButton {
        objectName: "dictationFetch"
        Layout.fillWidth: true
        Layout.preferredHeight: 42
        visible: page.source?.available === true
        text: page.fetching ? Language.text("İptal et") + " · %" + page.source.fetched
            : page.source?.ready ? Language.text("Konuşmaya başla") : Language.text("Modeli indir (%1 MB)").arg(page.source?.modelSize ?? 0)
        symbol: page.fetching ? "close" : page.source?.ready ? "microphone" : "download"
        selected: !page.fetching
        onClicked: page.fetching ? page.source.cancel() : page.source.ready ? page.panel.dictate() : page.source.fetch()
    }
    Item { Layout.fillHeight: true }
}
