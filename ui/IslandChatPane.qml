pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    palette.window: Look.ground
    palette.base: "#0e0e10"
    palette.button: "#303035"
    palette.text: "#efedf1"
    palette.buttonText: "#efedf1"
    palette.windowText: "#efedf1"
    palette.placeholderText: "#acaab1"
    palette.highlight: "#595664"
    palette.highlightedText: "#ffffff"

    readonly property var api: typeof prizmaChat !== "undefined" ? prizmaChat : null
    property bool configuring: !api?.model
    spacing: 6
    RowLayout {
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            text: page.configuring ? Language.text("Sohbet ayarları") : Language.text("AI sohbeti")
            color: page.panel.ink
            font { pixelSize: Look.type(19); weight: Font.DemiBold }
        }
        PanelButton {
            text: Language.text("Yeni sohbet"); iconOnly: true; symbol: "plus"
            enabled: !!page.api && !page.api.busy && page.api.messages.length > 0
            onClicked: page.api.clear()
        }
        PanelButton {
            text: page.configuring ? Language.text("Sohbete dön") : Language.text("Sohbet ayarları")
            iconOnly: true; symbol: page.configuring ? "back" : "appearance"
            enabled: !!page.api && !page.api.busy
            onClicked: page.configuring = !page.configuring
        }
    }
    ColumnLayout {
        visible: page.configuring
        Layout.fillWidth: true
        PanelComboBox {
            id: provider
            Layout.fillWidth: true
            model: ["Ollama", "OpenAI"]
            currentIndex: page.api?.provider === "OpenAI" ? 1 : 0
        }
        PanelTextField {
            id: modelField; Layout.fillWidth: true
            text: page.api?.model ?? ""
            placeholderText: provider.currentIndex === 0 ? Language.text("Ollama’da kurulu modelin adı") : Language.text("OpenAI model adı")
        }
        PanelTextField {
            id: key; visible: provider.currentIndex === 1; Layout.fillWidth: true
            echoMode: TextInput.Password
            placeholderText: page.api?.hasKey ? Language.text("API anahtarı hazır") : Language.text("OpenAI API anahtarı")
        }
        Text {
            Layout.fillWidth: true; color: page.panel.muted; wrapMode: Text.WordWrap; font.pixelSize: Look.captionSize
            text: provider.currentIndex === 0 ? Language.text("Bu bilgisayardaki Ollama sunucusuna bağlanır.")
                : Language.text("Gönderdiğin mesajlar OpenAI API’ye iletilir. Girilen anahtar bu oturumda bellekte tutulur.")
        }
        PanelButton {
            text: Language.text("Ayarları uygula"); symbol: "check"
            enabled: !!page.api && modelField.text.trim() !== "" && (provider.currentIndex === 0 || key.text.trim() !== "" || page.api.hasKey)
            onClicked: {
                page.api.configure(provider.currentText, modelField.text, key.text)
                key.clear()
                page.configuring = false
            }
        }
    }
    ListView {
        id: list
        Layout.fillWidth: true; Layout.fillHeight: true; clip: true; spacing: 5
        visible: !page.configuring
        model: page.api?.messages ?? []
        onCountChanged: Qt.callLater(positionViewAtEnd)
        ScrollBar.vertical: ScrollBar {}
        delegate: Rectangle {
            id: bubble
            required property var modelData
            width: list.width - 10
            height: body.implicitHeight + 16
            radius: Look.corner(9)
            color: modelData.role === "user" ? Qt.alpha(page.panel.accent, 0.14) : "#13ffffff"
            TextEdit {
                persistentSelection: true
                EditorMenu {}
                id: body
                x: 8; y: 8; width: parent.width - 16
                readOnly: true; selectByMouse: true
                textFormat: TextEdit.PlainText; wrapMode: TextEdit.Wrap
                text: bubble.modelData.content; color: page.panel.ink; font.pixelSize: Look.type(13)
            }
        }
    }
    Text {
        visible: !page.configuring; Layout.fillWidth: true
        text: page.api?.status || (page.api?.busy ? Language.text("Yanıt bekleniyor…") : [page.api?.provider, page.api?.model].filter(Boolean).join(" · "))
        textFormat: Text.PlainText; wrapMode: Text.WordWrap; color: page.panel.muted; font.pixelSize: Look.captionSize
    }
    RowLayout {
        visible: !page.configuring; Layout.fillWidth: true
        PanelTextField {
            id: draft; Layout.fillWidth: true; placeholderText: Language.text("Mesaj yaz…")
            onAccepted: if (page.api?.send(text)) clear()
        }
        PanelButton {
            text: page.api?.busy ? Language.text("İptal") : Language.text("Gönder"); symbol: page.api?.busy ? "close" : "play"
            enabled: !!page.api && (page.api.busy || draft.text.trim() !== "")
            onClicked: {
                if (page.api.busy) page.api.cancel()
                else if (page.api.send(draft.text)) draft.clear()
            }
        }
    }
    Item { visible: page.configuring; Layout.fillHeight: true }
}
