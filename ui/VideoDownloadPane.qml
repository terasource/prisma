pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import "."
import "Language.js" as Language

ColumnLayout {
    id: video
    required property var panel
    required property var source
    spacing: Look.gap

    PanelCard {
        Layout.fillWidth: true
        Layout.preferredHeight: form.implicitHeight + 24
        radius: Look.corner(12)
        ColumnLayout {
            id: form
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                SymbolIcon { Layout.preferredWidth: 20; Layout.preferredHeight: 20; name: "download"; ink: video.panel.accent }
                Text {
                    Layout.fillWidth: true
                    text: Language.text("Video indir")
                    font { family: Look.family; pixelSize: Look.headingSize; weight: Font.DemiBold }
                    color: Look.ink
                }
                Text {
                    text: "MP4 · WebM"
                    font { family: Look.family; pixelSize: Look.captionSize }
                    color: Look.quiet
                }
            }
            Text {
                Layout.fillWidth: true
                text: Language.text("Doğrudan video dosyası bağlantısı kullan. Paylaşım sayfaları desteklenmez.")
                wrapMode: Text.WordWrap
                color: Look.quiet
                font { family: Look.family; pixelSize: Look.captionSize }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Look.gap
                PanelTextField {
                    id: link
                    objectName: "videoDownloadUrl"
                    Layout.fillWidth: true
                    maximumLength: 4096
                    placeholderText: "https://…/video.mp4"
                    Accessible.name: Language.text("Video bağlantısı")
                    inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                    enabled: video.source.available && !video.source.busy
                    accent: video.panel.accent
                    onTextChanged: consent.checked = false
                }
                PanelButton {
                    objectName: "videoDownloadPaste"
                    text: Language.text("Yapıştır")
                    symbol: "clipboard"
                    iconSize: 13
                    enabled: link.enabled
                    accent: video.panel.accent
                    onClicked: {
                        // Explicit user gesture only. No clipboard watcher or polling.
                        if (!link.enabled) return
                        link.selectAll()
                        link.paste()
                        consent.checked = false
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                SymbolIcon { Layout.preferredWidth: 13; Layout.preferredHeight: 13; name: "folder"; ink: Look.quiet }
                Text {
                    Layout.fillWidth: true
                    text: Language.text("Hedef: İndirilenler · En fazla 512 MB")
                    color: Look.quiet
                    font { family: Look.family; pixelSize: Look.captionSize }
                    wrapMode: Text.WordWrap
                }
            }
            CompactCheckBox {
                id: consent
                objectName: "videoDownloadConsent"
                Layout.fillWidth: true
                text: Language.text("İndirme hakkım var")
                hint: Language.text("Korunan müzik içermiyor.")
                enabled: video.source.available && !video.source.busy && link.text.trim().length > 0
            }
            PanelButton {
                objectName: "videoDownloadStart"
                Layout.fillWidth: true
                text: Language.text("İndir")
                symbol: "download"
                selected: enabled
                accent: video.panel.accent
                enabled: video.source.available && !video.source.busy && consent.checked && link.text.trim().length > 0
                onClicked: {
                    if (video.source.start(link.text, consent.checked)) link.clear()
                    consent.checked = false
                }
            }
        }
    }

    PanelCard {
        Layout.fillWidth: true
        Layout.preferredHeight: outcome.implicitHeight + 24
        radius: Look.corner(12)
        visible: video.source.busy || video.source.status !== ""
        ColumnLayout {
            id: outcome
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: Language.text(video.source.status)
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    font { family: Look.family; pixelSize: Look.bodySize }
                    color: Look.ink
                }
                Text {
                    visible: video.source.busy
                    text: Math.floor(video.source.progress * 100) + "%"
                    color: video.panel.accent
                    font { family: Look.family; pixelSize: Look.captionSize; weight: Font.DemiBold }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 5
                radius: 3
                color: Look.card
                visible: video.source.busy || video.source.progress === 1
                Rectangle {
                    width: parent.width * Math.min(1, Math.max(0, video.source.progress))
                    height: parent.height
                    radius: parent.radius
                    color: video.panel.accent
                }
            }
            PanelButton {
                objectName: "videoDownloadCancel"
                Layout.fillWidth: true
                visible: video.source.busy
                text: Language.text("İptal")
                onClicked: video.source.cancel()
            }
        }
    }
    Item { Layout.fillHeight: true }
}
