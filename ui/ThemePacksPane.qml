pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "ThemePacks.js" as ThemePacks

PanelCard {
    id: packs
    required property var panel
    readonly property var fileApi: typeof prizmaThemePackFiles === "undefined" ? null : prizmaThemePackFiles
    property string exportJson: ""
    readonly property var preview: ThemePacks.parse(code.text.trim())
    readonly property bool duplicate: !!preview && panel.availableThemes.some(theme => theme.id === preview.theme.id)
    Layout.preferredHeight: contents.implicitHeight + 2 * Look.inset
    FileDialog {
        id: importFile
        title: Language.text("Tema dosyasını seç")
        fileMode: FileDialog.OpenFile
        nameFilters: ["Prizma (*.prizmatheme *.json)"]
        onAccepted: {
            const data = packs.fileApi?.read(selectedFile) ?? ""
            if (data) code.text = data
            else result.text = Language.text("Tema dosyası okunamadı")
        }
    }
    FileDialog {
        id: exportFile
        title: Language.text("Tema dosyasını kaydet")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "prizmatheme"
        nameFilters: ["Prizma (*.prizmatheme)", "JSON (*.json)"]
        onAccepted: {
            result.text = packs.fileApi?.write(selectedFile, packs.exportJson) ? Language.text("Tema dosyası kaydedildi") : Language.text("Tema dosyası kaydedilemedi")
            packs.exportJson = ""
        }
        onRejected: packs.exportJson = ""
    }
    ColumnLayout {
        id: contents
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Look.inset }
        spacing: Look.gap
        Text {
            Layout.fillWidth: true
            text: Language.text("Topluluk temaları") + " · " + packs.panel.communityPacks.length + "/" + ThemePacks.maximum
            color: Look.ink
            font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
        }
        Text { Layout.fillWidth: true; text: Language.text("Yalnızca görünüm verileri; kod çalıştırılmaz."); color: Look.quiet; wrapMode: Text.WordWrap; font { family: Look.family; pixelSize: Look.captionSize } }
        RowLayout {
            Layout.fillWidth: true
            spacing: Look.gap
            PanelTextField {
                id: code
                objectName: "communityThemeCode"
                Layout.fillWidth: true
                Layout.minimumWidth: 32
                Layout.preferredHeight: Look.controlHeight
                maximumLength: ThemePacks.maxCode
                placeholderText: Language.text("Tema eklentisi kodunu yapıştır")
                Accessible.name: placeholderText
                onTextChanged: result.text = ""
            }
            PanelButton {
                visible: !!packs.fileApi
                enabled: !packs.panel.presentationMode
                text: Language.text("Tema dosyasını seç"); iconOnly: true; symbol: "folder"
                Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
                onClicked: importFile.open()
            }
            PanelButton {
                objectName: "communityThemeInstall"
                Layout.preferredHeight: Look.controlHeight
                text: Language.text("Ekle")
                symbol: "plus"
                enabled: !!packs.preview && !packs.duplicate && packs.panel.communityPacks.length < ThemePacks.maximum
                onClicked: if (packs.panel.installThemePack(code.text.trim())) { code.clear(); result.text = Language.text("Tema eklendi; galeriden seçebilirsin") }
            }
        }
        Rectangle {
            visible: !!packs.preview
            Layout.fillWidth: true
            Layout.preferredHeight: 64
            color: packs.preview?.theme.ground ?? Look.card
            radius: Look.controlRadius
            border.color: packs.preview?.theme.edge ?? "transparent"
            RowLayout {
                anchors { fill: parent; margins: Look.gap }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: Look.unit
                    Text { Layout.fillWidth: true; elide: Text.ElideRight; textFormat: Text.PlainText; text: packs.preview?.theme.name ?? ""; color: packs.preview?.theme.bright ?? Look.ink; font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold } }
                    Text { Layout.fillWidth: true; elide: Text.ElideRight; textFormat: Text.PlainText; text: packs.preview ? packs.preview.author + " · " + packs.preview.license : ""; color: packs.preview?.theme.soft ?? Look.soft; font { family: Look.family; pixelSize: Look.captionSize } }
                    Text { Layout.fillWidth: true; elide: Text.ElideRight; textFormat: Text.PlainText; text: packs.preview?.theme.about ?? ""; color: packs.preview?.theme.quiet ?? Look.quiet; font { family: Look.family; pixelSize: Look.captionSize } }
                }
            }
        }
        // Reuse the same static structural miniature as the gallery, only
        // while there is a valid candidate. No change to the active theme.
        Loader {
            active: !!packs.preview
            visible: active
            Layout.fillWidth: true
            Layout.preferredHeight: item?.implicitHeight ?? 0
            sourceComponent: ColumnLayout {
                spacing: Look.unit
                RowLayout {
                    Layout.fillWidth: true; spacing: Look.gap
                    Text { Layout.fillWidth: true; text: Language.text("Mevcut temel tema"); color: Look.quiet; elide: Text.ElideRight; font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium } }
                    Text { Layout.fillWidth: true; text: Language.text("Yeni tema"); color: Look.quiet; elide: Text.ElideRight; font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium } }
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: Look.gap
                    ThemePreview {
                        objectName: "communityThemeCompareCurrent"
                        previewPrefix: "themeImportCurrent"
                        theme: Look.theme
                        Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 1; Layout.preferredHeight: Look.unit * 21
                    }
                    ThemePreview {
                        objectName: "communityThemeCompareCandidate"
                        previewPrefix: "themeImportCandidate"
                        theme: packs.preview?.theme ?? Look.theme
                        Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.preferredWidth: 1; Layout.preferredHeight: Look.unit * 21
                    }
                }
                Text {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap
                    text: Language.text("Örnek yapı · kişisel ayarlar değişmez."); color: Look.quiet
                    font { family: Look.family; pixelSize: Look.captionSize }
                }
            }
        }
        Text {
            visible: code.text.trim() !== "" && (!packs.preview || packs.duplicate || packs.panel.communityPacks.length >= ThemePacks.maximum)
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: !packs.preview ? Language.text("Geçersiz veya okunabilirlik şartlarını karşılamayan tema") : packs.duplicate ? Language.text("Bu tema zaten yüklü") : Language.text("Tema kapasitesi dolu")
            color: Look.quiet
            font { family: Look.family; pixelSize: Look.captionSize }
        }
        Text { id: result; visible: text !== ""; Layout.fillWidth: true; wrapMode: Text.WordWrap; color: Look.quiet; font { family: Look.family; pixelSize: Look.captionSize } }
        ThemePackDraftPane {
            panel: packs.panel
            Layout.fillWidth: true
            onProduced: value => { code.text = value; code.forceActiveFocus() }
        }
        Repeater {
            model: packs.panel.communityPacks
            RowLayout {
                id: row
                required property var modelData
                Layout.fillWidth: true
                spacing: Look.gap
                Rectangle { width: 12; height: width; radius: width/2; color: row.modelData.theme.bright }
                Text { Layout.fillWidth: true; elide: Text.ElideRight; textFormat: Text.PlainText; text: row.modelData.theme.name; color: Look.ink; font { family: Look.family; pixelSize: Look.bodySize } }
                PanelButton {
                    text: Language.text("Tema paketini kopyala"); iconOnly: true; symbol: "copy"
                    enabled: !!packs.panel.clips && !packs.panel.presentationMode
                    Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
                    onClicked: packs.panel.clips.copy(ThemePacks.encode(row.modelData))
                }
                PanelButton {
                    visible: !!packs.fileApi
                    enabled: !packs.panel.presentationMode
                    text: Language.text("Tema dosyasını kaydet"); iconOnly: true; symbol: "download"
                    Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
                    onClicked: { packs.exportJson = JSON.stringify(row.modelData, null, 2); exportFile.open() }
                }
                PanelButton {
                    objectName: "remove-" + row.modelData.theme.id
                    text: Language.text("Tema paketini kaldır"); iconOnly: true; symbol: "trash"
                    Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
                    onClicked: packs.panel.removeThemePack(row.modelData.theme.id)
                }
            }
        }
    }
}
