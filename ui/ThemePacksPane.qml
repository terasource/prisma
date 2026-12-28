pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "ThemePacks.js" as ThemePacks
import "ThemeCatalog.js" as ThemeCatalog

PanelCard {
    id: packs
    objectName: "themePacksPane"
    required property var panel
    readonly property var fileApi: typeof prizmaThemePackFiles === "undefined" ? null : prizmaThemePackFiles
    readonly property bool filePickerAllowed: visible && !catalogBlocked && !!fileApi && panel.mode === "appearance"
    property var activeFilePicker: null
    function closeFilePicker() {
        const dialog = activeFilePicker
        activeFilePicker = null
        if (dialog) { dialog.close(); dialog.destroy() }
    }
    function openFilePicker(direction, themeId) {
        if (!filePickerAllowed || activeFilePicker || !["import", "export"].includes(direction)) return
        if (direction === "import" && catalogSelected) return
        let json = ""
        if (direction === "export") {
            const pack = panel.communityPacks.find(row => row.theme.id === themeId)
            if (!ThemePacks.valid(pack)) return
            json = JSON.stringify(pack, null, 2)
        }
        const dialog = filePickerComponent.createObject(packs, {
            direction, targetApi: fileApi, targetJson: direction === "export" ? json : "",
            targetStore: direction === "export" ? panel.themePackStore : ""
        })
        if (!dialog) return
        activeFilePicker = dialog
        dialog.open()
    }
    function acceptFilePicker(dialog, url) {
        // A queued dialog result belongs only to its own still-active review.
        if (!dialog || dialog !== activeFilePicker || !filePickerAllowed || dialog.targetApi !== fileApi
                || dialog.direction === "import" && catalogSelected
                || dialog.direction === "export" && dialog.targetStore !== panel.themePackStore) return
        const target = dialog.targetApi, direction = dialog.direction, json = dialog.targetJson
        closeFilePicker()
        if (!url || String(url) === "") return
        if (direction === "import") {
            const data = target.read(url)
            if (!filePickerAllowed || target !== fileApi) return
            if (data) code.text = data
            else result.text = Language.text("Tema dosyası okunamadı")
        } else {
            result.text = target.write(url, json) ? Language.text("Tema dosyası kaydedildi") : Language.text("Tema dosyası kaydedilemedi")
        }
    }
    onFilePickerAllowedChanged: if (!filePickerAllowed) closeFilePicker()
    onFileApiChanged: closeFilePicker()
    onCatalogSelectedChanged: if (catalogSelected && activeFilePicker?.direction === "import") closeFilePicker()
    Connections {
        target: packs.panel
        function onModeChanged() { if (packs.panel.mode !== "appearance") packs.closeFilePicker() }
        function onThemePackStoreChanged() {
            if (packs.activeFilePicker?.direction === "export"
                    && packs.activeFilePicker.targetStore !== packs.panel.themePackStore) packs.closeFilePicker()
        }
    }
    signal catalogPreviewSelected(Item anchor)
    property string catalogCode: ""
    property bool inspectCatalogCode: false
    readonly property bool catalogSelected: catalogCode !== "" || remoteSelectionId !== ""
    readonly property string candidateCode: remoteSelectionId !== "" ? (remoteMatches ? remoteIndex.packCode : "")
        : catalogCode !== "" ? catalogCode : code.text.trim()
    readonly property var preview: !catalogBlocked && candidateCode.length <= ThemePacks.maxCode ? ThemePacks.parse(candidateCode) : null
    readonly property bool catalogBlocked: panel.themePacksBlocked
    property bool catalogOpen: false
    readonly property var remoteIndex: typeof prizmaRemoteThemeCatalog === "undefined" ? null : prizmaRemoteThemeCatalog
    readonly property string remoteState: remoteIndex?.state ?? "disabled"
    readonly property string remoteGeneration: remoteIndex?.generation ?? ""
    readonly property string remotePackState: remoteIndex?.packState ?? "idle"
    readonly property var remoteEntries: catalogOpen && !catalogBlocked && remoteState === "ready"
        ? Array.from(remoteIndex?.entries ?? []).map(row => ({id: row.id, name: row.name, generation: remoteGeneration})) : []
    property int remotePage: 0
    property string remoteSelectionId: ""
    property string remoteSelectionName: ""
    property string remoteSelectionGeneration: ""
    readonly property var remoteValidated: !catalogBlocked && catalogOpen && remoteState === "ready"
        && remoteSelectionId !== "" && remoteSelectionGeneration === remoteGeneration
        && remotePackState === "ready" && remoteIndex?.packId === remoteSelectionId
        ? ThemePacks.parse(remoteIndex.packCode) : null
    readonly property bool remoteMatches: !!remoteValidated && remoteValidated.theme.id === remoteSelectionId
        && remoteValidated.theme.name === remoteSelectionName
    onRemoteMatchesChanged: if (remoteMatches) revealComparison()
    onRemoteGenerationChanged: {
        remotePage = 0
        if (remoteSelectionId && remoteSelectionGeneration !== remoteGeneration) clearRemoteSelection()
    }
    onCatalogOpenChanged: if (!catalogOpen) { clearRemoteSelection(); remoteIndex?.clear() }
    onVisibleChanged: if (!visible) {
        closeFilePicker()
        if (catalogOpen) catalogOpen = false
    }
    Component.onDestruction: {
        closeFilePicker()
        if (catalogOpen) remoteIndex?.clear()
    }
    function clearRemoteSelection() {
        if (remoteSelectionId !== "") inspectCatalogCode = false
        remoteSelectionId = ""
        remoteSelectionName = ""
        remoteSelectionGeneration = ""
        remoteIndex?.discardPack?.()
    }
    function chooseRemote(row) {
        if (catalogBlocked || !catalogOpen || remoteState !== "ready" || remotePackState === "checking"
            || !row.generation || row.generation !== remoteGeneration
            || !remoteEntries.some(entry => entry.id === row.id && entry.name === row.name)) return
        clearCatalogSelection()
        remoteSelectionId = row.id
        remoteSelectionName = row.name
        remoteSelectionGeneration = row.generation
        result.text = ""
        remoteIndex.fetch(row.id, row.generation)
    }
    function currentRemoteCode() {
        if (catalogBlocked || !catalogOpen || remoteSelectionId === "" || remoteIndex?.state !== "ready"
            || remoteIndex?.generation !== remoteSelectionGeneration || remoteIndex?.packState !== "ready"
            || remoteIndex?.packId !== remoteSelectionId) return ""
        const pack = ThemePacks.parse(remoteIndex.packCode)
        return pack && pack.theme.id === remoteSelectionId && pack.theme.name === remoteSelectionName ? remoteIndex.packCode : ""
    }
    function revealComparison() {
        Qt.callLater(() => {
            if (!packs.catalogBlocked && packs.catalogSelected && !!packs.preview) {
                catalogSummary.forceActiveFocus(Qt.TabFocusReason)
                packs.catalogPreviewSelected(importStrip)
            }
        })
    }
    readonly property var catalog: catalogOpen && !catalogBlocked ? ThemeCatalog.checked(ThemeCatalog.manifest, ThemePacks.valid) : []
    onCatalogBlockedChanged: if (catalogBlocked) { catalogOpen = false; clearCatalogSelection() }
    function clearCatalogSelection() {
        catalogCode = ""
        inspectCatalogCode = false
        clearRemoteSelection()
    }
    function chooseExample(pack) {
        if (catalogBlocked || !catalogOpen || !catalog.some(row => row.theme.id === pack.theme.id)) return
        const chosen = catalog.find(row => row.theme.id === pack.theme.id)
        const encoded = ThemePacks.encode(chosen)
        if (!encoded) return
        // Enter the existing compare/validate flow. No install or apply here.
        clearCatalogSelection()
        catalogCode = encoded
        inspectCatalogCode = false
        result.text = ""
        catalogOpen = false
        revealComparison()
    }
    readonly property bool duplicate: !!preview && panel.availableThemes.some(theme => theme.id === preview.theme.id)
    Layout.preferredHeight: contents.implicitHeight + 2 * Look.inset
    Component {
        id: filePickerComponent
        FileDialog {
            id: dialog
            required property string direction
            required property var targetApi
            required property string targetJson
            required property string targetStore
            objectName: direction === "import" ? "themeImportFileDialog" : "themeExportFileDialog"
            title: Language.text(direction === "import" ? "Tema dosyasını seç" : "Tema dosyasını kaydet")
            fileMode: direction === "import" ? FileDialog.OpenFile : FileDialog.SaveFile
            defaultSuffix: direction === "export" ? "prizmatheme" : ""
            nameFilters: direction === "import" ? ["Prisma (*.prizmatheme *.json)"] : ["Prisma (*.prizmatheme)", "JSON (*.json)"]
            onAccepted: packs.acceptFilePicker(dialog, selectedFile)
            onRejected: if (packs.activeFilePicker === dialog) packs.closeFilePicker()
        }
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
        PanelButton {
            objectName: "themeCatalogToggle"
            visible: !packs.catalogBlocked
            Layout.fillWidth: true
            Layout.preferredHeight: Look.controlHeight
            selected: packs.catalogOpen
            text: Language.text("Yerel örnek katalog")
            symbol: "grid"
            onClicked: packs.catalogOpen = !packs.catalogOpen
        }
        Text {
            visible: packs.catalogOpen && !packs.catalogBlocked
            Layout.fillWidth: true
            text: Language.text("Paketler bu uygulamaya dahildir; indirme veya yayımlama yok.")
            wrapMode: Text.WordWrap
            color: Look.quiet
            font { family: Look.family; pixelSize: Look.captionSize }
        }
        GridLayout {
            objectName: "themeCatalogGrid"
            Layout.fillWidth: true
            visible: packs.catalogOpen && !packs.catalogBlocked
            columns: width >= 270 ? 3 : width >= 176 ? 2 : 1
            rowSpacing: Look.gap
            columnSpacing: Look.gap
            Repeater {
                model: packs.catalog
                delegate: Button {
                    id: tile
                    required property var modelData
                    readonly property bool installed: packs.panel.availableThemes.some(theme => theme.id === modelData.theme.id)
                    objectName: "themeCatalog-" + modelData.theme.id
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: Look.unit * 24
                    enabled: !packs.catalogBlocked
                    padding: 4
                    hoverEnabled: true
                    Accessible.name: modelData.theme.name + " · " + (tile.installed ? Language.text("Yüklendi · önizle") : Language.text("Önizle"))
                    onClicked: packs.chooseExample(modelData)
                    background: PanelCard { radius: Look.controlRadius; hovered: tile.hovered; focused: tile.visualFocus }
                    contentItem: ColumnLayout {
                        spacing: 3
                        ThemePreview {
                            theme: tile.modelData.theme
                            previewPrefix: "catalogExample"
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumWidth: 0
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: tile.installed ? Language.text("Yüklendi · önizle") : Language.text("Önizle")
                            color: Look.quiet
                            font { family: Look.family; pixelSize: Look.type(10) }
                        }
                    }
                }
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            visible: packs.catalogOpen && !packs.catalogBlocked
            spacing: 4
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: Language.text("Uzak katalog")
                    color: Look.ink; elide: Text.ElideRight
                    font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
                }
                PanelButton {
                    objectName: "remoteThemeIndexCheck"
                    visible: packs.remoteState !== "disabled" && packs.catalogOpen && !packs.catalogBlocked
                    enabled: visible && packs.remoteState !== "checking"
                    text: packs.remoteState === "checking" ? Language.text("Bakılıyor…") : Language.text("Listeyi kontrol et")
                    Layout.preferredHeight: Look.controlHeight
                    onClicked: if (packs.catalogOpen && !packs.catalogBlocked && packs.remoteState !== "checking") {
                        packs.clearRemoteSelection()
                        packs.remoteIndex?.check()
                    }
                }
            }
            Text {
                objectName: "remoteThemeIndexStatus"
                Layout.fillWidth: true
                text: packs.remoteState === "disabled" ? Language.text("Uzak kaynak henüz yapılandırılmamış.")
                    : packs.remoteState === "ready" ? Language.text("%1 tema listelendi · içerik doğrulanmadı.").arg(packs.remoteEntries.length)
                    : packs.remoteState === "checking" ? Language.text("Katalog bilgisi alınıyor…")
                    : packs.remoteState === "error" ? (({
                        timeout: Language.text("Katalog isteği zaman aşımına uğradı."),
                        redirect: Language.text("Katalog yönlendirmesi reddedildi."),
                        metadata: Language.text("Geçersiz veya çok büyük katalog bilgisi."),
                        tls: Language.text("Güvenli katalog bağlantısı kurulamadı."),
                        http: Language.text("Sunucu geçerli katalog yanıtı vermedi.")
                    })[packs.remoteIndex?.errorKind] ?? Language.text("Katalog kaynağına ulaşılamadı."))
                    : Language.text("Yalnızca isteğinle · %1").arg(packs.remoteIndex?.sourceHost ?? "")
                textFormat: Text.PlainText; wrapMode: Text.Wrap
                color: Look.quiet
                font { family: Look.family; pixelSize: Look.captionSize }
            }
            Repeater {
                model: packs.remoteEntries.slice(packs.remotePage * 6, packs.remotePage * 6 + 6)
                RowLayout {
                    id: remoteRow
                    required property var modelData
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 1
                        Text {
                            objectName: "remoteThemeName-" + remoteRow.modelData.id
                            Layout.fillWidth: true
                            text: remoteRow.modelData.name
                            textFormat: Text.PlainText; elide: Text.ElideRight
                            color: Look.ink
                            font { family: Look.family; pixelSize: Look.bodySize }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: remoteRow.modelData.id
                            textFormat: Text.PlainText; elide: Text.ElideRight
                            color: Look.quiet
                            font { family: Look.family; pixelSize: Look.captionSize }
                        }
                    }
                    PanelButton {
                        objectName: "remoteThemeFetch-" + remoteRow.modelData.id
                        enabled: !!remoteRow.modelData.generation && packs.remotePackState !== "checking"
                            && !(packs.remoteMatches && packs.remoteSelectionId === remoteRow.modelData.id)
                        text: Language.text("İndir ve önizle")
                        Accessible.name: text + " · " + remoteRow.modelData.name + " · " + remoteRow.modelData.id
                        Layout.preferredHeight: Look.controlHeight
                        onClicked: packs.chooseRemote(remoteRow.modelData)
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: packs.remoteEntries.length > 6
                PanelButton {
                    objectName: "remoteThemePrevious"
                    text: Language.text("Önceki")
                    enabled: packs.remotePage > 0
                    onClicked: --packs.remotePage
                }
                Text {
                    Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter
                    text: (packs.remotePage + 1) + " / " + Math.ceil(packs.remoteEntries.length / 6)
                    color: Look.quiet
                    font { family: Look.family; pixelSize: Look.captionSize }
                }
                PanelButton {
                    objectName: "remoteThemeNext"
                    text: Language.text("Sonraki")
                    enabled: (packs.remotePage + 1) * 6 < packs.remoteEntries.length
                    onClicked: ++packs.remotePage
                }
            }
            Text {
                visible: packs.remoteState !== "disabled"
                Layout.fillWidth: true
                text: Language.text("Yalnız seçilen paket indirilir; ekleme ayrıca onaylanır.")
                textFormat: Text.PlainText; wrapMode: Text.WordWrap
                color: Look.quiet
                font { family: Look.family; pixelSize: Look.captionSize }
            }
            Text {
                objectName: "remoteThemePackStatus"
                visible: packs.remoteSelectionId !== ""
                Layout.fillWidth: true
                text: packs.remotePackState === "checking" ? Language.text("Seçilen paket indiriliyor…")
                    : packs.remoteMatches ? Language.text("Paket özeti doğrulandı · eklemeden önce incele.")
                    : packs.remotePackState === "ready" ? Language.text("Paket tema doğrulamasından geçemedi.")
                    : packs.remotePackState === "error" ? (({
                        hash: Language.text("Paket özeti eşleşmedi."),
                        metadata: Language.text("Geçersiz veya çok büyük tema paketi."),
                        redirect: Language.text("Paket yönlendirmesi reddedildi."),
                        timeout: Language.text("Paket isteği zaman aşımına uğradı.")
                    })[packs.remoteIndex?.packError] ?? Language.text("Tema paketi alınamadı.")) : ""
                textFormat: Text.PlainText; wrapMode: Text.Wrap
                color: Look.quiet
                font { family: Look.family; pixelSize: Look.captionSize }
            }
        }
        RowLayout {
            id: importStrip
            Layout.fillWidth: true
            spacing: Look.gap
            Text {
                id: catalogSummary
                objectName: "communityCatalogSelection"
                visible: packs.catalogSelected && !packs.catalogBlocked
                activeFocusOnTab: visible
                Accessible.role: Accessible.StaticText
                Accessible.focusable: visible
                Accessible.name: text + (packs.preview ? " · " + packs.preview.author + " · " + packs.preview.license : "")
                // Deliberately no activation handler. Keep activation keys
                // inert here rather than forwarding them to another control.
                Keys.onSpacePressed: event => event.accepted = true
                Keys.onReturnPressed: event => event.accepted = true
                Keys.onEnterPressed: event => event.accepted = true
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -2
                    color: "transparent"
                    radius: Look.controlRadius
                    border.width: catalogSummary.activeFocus ? 1 : 0
                    border.color: packs.panel.accent
                }
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight; textFormat: Text.PlainText
                text: (packs.remoteSelectionId ? (packs.remoteMatches ? Language.text("Özeti doğrulandı") : Language.text("Uzak tema")) : Language.text("Yerel örnek"))
                    + " · " + (packs.preview?.theme.name ?? packs.remoteSelectionName)
                color: Look.ink
                font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
            }
            PanelTextField {
                id: code
                visible: !packs.catalogSelected
                objectName: "communityThemeCode"
                Layout.fillWidth: true
                Layout.minimumWidth: 32
                Layout.preferredHeight: Look.controlHeight
                maximumLength: ThemePacks.maxCode + 1
                placeholderText: Language.text("Tema eklentisi kodunu yapıştır")
                Accessible.name: placeholderText
                onTextChanged: result.text = ""
            }
            PanelButton {
                objectName: "themePackImportFile"
                visible: !!packs.fileApi && !packs.catalogSelected
                enabled: packs.filePickerAllowed && !packs.activeFilePicker
                text: Language.text("Tema dosyasını seç"); iconOnly: true; symbol: "folder"
                Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
                onClicked: packs.openFilePicker("import", "")
            }
            PanelButton {
                objectName: "communityThemeInstall"
                Layout.preferredHeight: Look.controlHeight
                text: Language.text("Ekle")
                symbol: "plus"
                enabled: !packs.catalogBlocked && !!packs.preview && !packs.duplicate && packs.panel.communityPacks.length < ThemePacks.maximum
                onClicked: {
                    if (packs.catalogBlocked) return
                    const candidate = packs.remoteSelectionId ? packs.currentRemoteCode() : packs.candidateCode
                    if (candidate && packs.panel.installThemePack(candidate)) {
                        if (packs.catalogSelected) packs.clearCatalogSelection()
                        else code.clear()
                        result.text = Language.text("Tema eklendi; galeriden seçebilirsin")
                        code.forceActiveFocus(Qt.TabFocusReason)
                    }
                }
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
        Text {
            objectName: "themePackPreflight"
            visible: !!packs.preview
            Layout.fillWidth: true
            text: Language.text("Paket erişimi: yalnızca görünüm. Kişisel veri, kod veya harici istek yok.")
            textFormat: Text.PlainText; wrapMode: Text.WordWrap
            color: Look.quiet
            font { family: Look.family; pixelSize: Look.captionSize }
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
        RowLayout {
            visible: packs.catalogSelected && !packs.catalogBlocked
            Layout.fillWidth: true
            spacing: Look.gap
            PanelButton {
                objectName: "communityThemeManual"
                Layout.fillWidth: true
                text: Language.text("Elle içe aktar")
                onClicked: { packs.clearCatalogSelection(); result.text = ""; code.forceActiveFocus() }
            }
            PanelButton {
                objectName: "communityThemeInspect"
                Layout.fillWidth: true
                text: packs.inspectCatalogCode ? Language.text("Kodu gizle") : Language.text("Kodu göster")
                selected: packs.inspectCatalogCode
                onClicked: packs.inspectCatalogCode = !packs.inspectCatalogCode
            }
            PanelButton {
                objectName: "communityThemeCopy"
                Layout.preferredWidth: Look.controlHeight
                iconOnly: true; symbol: "copy"
                text: Language.text("Tema paketini kopyala")
                enabled: !!packs.panel.clips && !packs.catalogBlocked && !!packs.preview
                onClicked: {
                    const candidate = packs.remoteSelectionId ? packs.currentRemoteCode() : packs.candidateCode
                    if (!packs.catalogBlocked && candidate) packs.panel.clips.copy(candidate)
                }
            }
        }
        ScrollView {
            visible: packs.catalogSelected && packs.inspectCatalogCode && !packs.catalogBlocked
            Layout.fillWidth: true
            Layout.preferredHeight: 96
            clip: true
            TextArea {
                objectName: "communityThemeManifest"
                text: packs.candidateCode
                readOnly: true; selectByMouse: true
                textFormat: TextEdit.PlainText; wrapMode: TextEdit.Wrap
                color: Look.ink; background: null
                font { family: Look.family; pixelSize: Look.captionSize }
                padding: Look.gap
            }
        }
        Text {
            visible: packs.candidateCode !== "" && (!packs.preview || packs.duplicate || packs.panel.communityPacks.length >= ThemePacks.maximum)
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
            onProduced: value => { packs.clearCatalogSelection(); code.text = value; code.forceActiveFocus() }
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
                    objectName: "copy-" + row.modelData.theme.id
                    text: Language.text("Tema paketini kopyala"); iconOnly: true; symbol: "copy"
                    Accessible.name: text + " · " + row.modelData.theme.name
                    enabled: !!packs.panel.clips && !packs.panel.presentationMode
                    Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
                    onClicked: packs.panel.clips.copy(ThemePacks.encode(row.modelData))
                }
                PanelButton {
                    objectName: "themePackExport-" + row.modelData.theme.id
                    visible: !!packs.fileApi
                    enabled: packs.filePickerAllowed && !packs.activeFilePicker
                    text: Language.text("Tema dosyasını kaydet"); iconOnly: true; symbol: "download"
                    Accessible.name: text + " · " + row.modelData.theme.name
                    Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
                    onClicked: packs.openFilePicker("export", row.modelData.theme.id)
                }
                PanelButton {
                    objectName: "remove-" + row.modelData.theme.id
                    text: Language.text("Tema paketini kaldır"); iconOnly: true; symbol: "trash"
                    Accessible.name: text + " · " + row.modelData.theme.name
                    Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
                    enabled: !packs.catalogBlocked
                    onClicked: packs.panel.removeThemePack(row.modelData.theme.id)
                }
            }
        }
    }
}
