import QtQuick
import "."
import "Language.js" as Language
import "ProfilePalette.js" as ProfilePalette
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs

ColumnLayout {
    id: layouts
    required property var panel
    readonly property var api: panel.layouts
    readonly property var suggestion: api.projectSuggestion ?? ({})
    readonly property var project: api.projectContext ?? ({})
    readonly property bool resumeSupported: typeof api.previewResume === "function"
    readonly property var resumeSuggestion: resumeSupported ? (api.resumeSuggestion ?? ({})) : ({})
    property bool showingResumePreview: false
    property string bindingProfile: ""
    property string previewProfileId: ""
    property var paletteSelection: null
    property bool paletteCancelled: false
    function paletteReviewAllowed() {
        return !paletteCancelled && panel.mode === "profiles" && panel.paletteProfilePreviewAllowed
            && !!ProfilePalette.current(api.profiles, paletteSelection)
    }
    function forgetPaletteReview() { paletteSelection = null; paletteCancelled = false }
    function cancelPaletteReview() {
        if (!paletteSelection) return
        paletteCancelled = true
        showingPreview = false
        previewProfileId = ""
        restoreDetails.close()
    }
    Component.onCompleted: Qt.callLater(function() {
        const selection = panel.pendingPaletteProfilePreview
        panel.pendingPaletteProfilePreview = null
        if (!selection) return
        paletteSelection = selection
        paletteCancelled = false
        if (!paletteReviewAllowed() || api.busy || !previewProfile(selection.id, null, selection)) {
            cancelPaletteReview()
            if (panel.mode === "profiles" && panel.paletteProfilePreviewAllowed) panel.report(Language.text("Profil değişti veya önizlenemiyor."))
        }
    })
    property var previewVersionInfo: null
    property var versionChanges: []
    property string historyProfileId: ""
    readonly property var historyProfile: (api.profiles ?? []).find(row => row.id === historyProfileId)
    property string exportProfileId: ""
    property bool showingPreview: false
    property bool stalePreview: false
    property string mappingProfileId: ""
    property bool showingMappedPreview: false
    property bool mappingRequestPending: false
    function cancelMappingReview() {
        if (!mappingRequestPending && !(showingMappedPreview && showingPreview)) return
        mappingRequestPending = false
        if (showingMappedPreview) {
            showingMappedPreview = false
            showingPreview = false
        }
        api.cancelMappedPreview?.()
    }
    Component.onDestruction: cancelMappingReview()
    property var mappingSelections: ({})
    property var importSummary: ({})
    readonly property bool reportPrivate: panel.safeMode || panel.presentationMode || panel.tools?.clipboardPrivate === true
    readonly property var reportRows: reportPrivate ? [] : Array.from(api.restoreReport ?? [], (entry, row) => ({entry, row}))
    onReportPrivateChanged: if (reportPrivate) {
        cancelMappingReview()
        cancelPaletteReview()
        outputMapper.close()
        restoreDetails.close()
    }
    readonly property var issueRows: reportRows.filter(item =>
        ["unmatched", "missingOutput", "constrained", "notOpened"].includes(item.entry.status))

    function previewProfile(id, version = null, palette = null) {
        paletteSelection = palette
        paletteCancelled = false
        const started = version ? api.previewVersion(id, version.key) : api.preview(id)
        if (started) {
            showingMappedPreview = false
            showingResumePreview = false
            previewProfileId = id
            previewVersionInfo = version
        }
        return started
    }

    function previewResume(id) {
        if (!resumeSupported || panel.safeMode || panel.presentationMode || !id || !api.previewResume(id)) return false
        paletteSelection = null
        paletteCancelled = false
        previewProfileId = id
        previewVersionInfo = null
        showingMappedPreview = false
        showingResumePreview = true
        return true
    }

    function previewBrowser(id) {
        if (panel.presentationMode) return
        browserRestore.token = api.previewBrowser(id)
        browserRestore.rows = []
        browserRestore.selection = ({})
        browserRestore.checking = !!browserRestore.token
        browserRestore.applying = false
        browserRestore.open()
    }

    Dialog {
        id: browserRestore
        anchors.centerIn: Overlay.overlay
        width: Math.min(420, layouts.width)
        height: Math.min(335, layouts.height)
        modal: true
        title: Language.text("Tarayıcı sekmelerini önizle")
        property string token: ""
        property bool checking: false
        property bool applying: false
        property var rows: []
        property var selection: ({})
        onClosed: {
            if (token) layouts.api.cancelBrowserPreview(token)
            token = ""
            rows = []
            selection = ({})
        }
        contentItem: ColumnLayout {
            Label {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                text: browserRestore.checking || browserRestore.applying ? Language.text("Kontrol ediliyor…")
                    : browserRestore.rows.length ? Language.text("Açılacak sekmeleri seç. Açık görünenler atlanır; pencere düzeni uygulanmaz.")
                    : Language.text("Önizlenecek sekme yok veya kontrol başlatılamadı.")
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                enabled: !browserRestore.applying
                model: browserRestore.rows
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: RowLayout {
                    id: tabRow
                    required property var modelData
                    required property int index
                    width: ListView.view.width - 8
                    CheckBox {
                        id: tabChoice
                        objectName: "browserRestoreTab" + tabRow.index
                        Layout.fillWidth: true
                        text: tabRow.modelData.label
                        Accessible.name: text + " · " + tabRow.modelData.browser + " · " + stateLabel.text
                        checked: tabRow.modelData.state === "open" ? false : !!browserRestore.selection[tabRow.index]
                        enabled: tabRow.modelData.state !== "open"
                        contentItem: Text {
                            leftPadding: tabChoice.indicator.width + tabChoice.spacing
                            text: tabChoice.text
                            color: layouts.panel.ink
                            font.pixelSize: Look.captionSize
                            verticalAlignment: Text.AlignVCenter
                            textFormat: Text.PlainText
                            elide: Text.ElideMiddle
                        }
                        onToggled: {
                            const next = Object.assign({}, browserRestore.selection)
                            if (checked) next[tabRow.index] = true
                            else delete next[tabRow.index]
                            browserRestore.selection = next
                        }
                    }
                    Label {
                        id: stateLabel
                        textFormat: Text.PlainText
                        text: tabRow.modelData.browser + " · " + (tabRow.modelData.state === "open" ? Language.text("Açık")
                            : tabRow.modelData.state === "unknown" ? Language.text("Kontrol edilemedi") : Language.text("Açık görünmüyor"))
                        font.pixelSize: Look.type(10)
                    }
                }
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                PanelButton { text: Language.text("Kapat"); onClicked: browserRestore.close() }
                PanelButton {
                    objectName: "browserRestoreApply"
                    text: Language.text("Seçilenleri aç")
                    enabled: !browserRestore.applying && !layouts.panel.presentationMode && Object.keys(browserRestore.selection).length > 0
                    onClicked: {
                        browserRestore.applying = layouts.api.applyBrowserSelection(browserRestore.token,
                            Object.keys(browserRestore.selection).map(key => Number(key)))
                        if (!browserRestore.applying) browserRestore.close()
                    }
                }
            }
        }
    }

    Connections {
        target: layouts.panel
        function onPaletteProfilePreviewAllowedChanged() {
            if (!layouts.panel.paletteProfilePreviewAllowed) layouts.cancelPaletteReview()
        }
        function onPresentationModeChanged() {
            if (layouts.panel.presentationMode) {
                layouts.cancelPaletteReview()
                browserRestore.close()
                if (layouts.showingResumePreview) {
                    layouts.api.cancelResumePreview?.()
                    layouts.showingResumePreview = false
                    layouts.showingPreview = false
                    restoreDetails.close()
                }
            }
        }
    }

    function openHistory(id) {
        historyProfileId = id
        historyDialog.open()
    }

    function revisionLabel(row) {
        return Language.text("%1 pencere · %2 monitör").arg(row.windows).arg(row.monitors)
    }

    Dialog {
        id: historyDialog
        anchors.centerIn: Overlay.overlay
        width: Math.min(410, layouts.width)
        height: Math.min(315, layouts.height)
        modal: true
        title: Language.text("Profil geçmişi")
        standardButtons: Dialog.Close
        contentItem: ColumnLayout {
            Label {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                text: layouts.historyProfile ? Language.text("Güncel kayıt: %1").arg(layouts.revisionLabel(layouts.historyProfile)) : ""
            }
            ListView {
                objectName: "profileHistoryVersions"
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: layouts.historyProfile?.versionDetails ?? []
                clip: true
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: ItemDelegate {
                    required property var modelData
                    required property int index
                    objectName: "profileHistoryVersion" + index
                    width: ListView.view.width - 8
                    text: Qt.locale().toString(new Date(modelData.time), Locale.ShortFormat)
                        + " · " + layouts.revisionLabel(modelData)
                    Accessible.description: Language.text("Uygulamadan önce önizle")
                    enabled: layouts.api.available && !layouts.api.busy
                    onClicked: {
                        if (layouts.previewProfile(layouts.historyProfileId, modelData))
                            historyDialog.close()
                    }
                }
            }
            Label {
                Layout.fillWidth: true
                visible: !!layouts.api.status
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                text: layouts.api.status
            }
        }
    }

    Connections {
        target: layouts.api
        ignoreUnknownSignals: true
        function onBrowserPreviewApplied(token, success) {
            if (token === browserRestore.token) browserRestore.close()
        }
        function onBrowserPreviewReady(token, rows) {
            if (token !== browserRestore.token || !browserRestore.visible || layouts.panel.presentationMode) return
            browserRestore.rows = rows
            browserRestore.checking = false
        }
        function onPreviewReady() {
            if (layouts.reportPrivate) { layouts.cancelPaletteReview(); return }
            if (layouts.paletteSelection && !layouts.paletteReviewAllowed()) {
                layouts.cancelPaletteReview()
                if (layouts.panel.mode === "profiles" && layouts.panel.paletteProfilePreviewAllowed) layouts.panel.report(Language.text("Profil değişti veya önizlenemiyor."))
                return
            }
            layouts.showingResumePreview = false
            layouts.versionChanges = layouts.previewVersionInfo
                ? layouts.api.compareVersion(layouts.previewProfileId, layouts.previewVersionInfo.key) : []
            layouts.stalePreview = false
            layouts.showingPreview = true
            layouts.showingMappedPreview = false
            restoreDetails.open()
        }
        function onResumePreviewReady() {
            if (layouts.panel.presentationMode || !layouts.showingResumePreview
                || layouts.resumeSuggestion.id !== layouts.previewProfileId) return
            layouts.versionChanges = []
            layouts.stalePreview = false
            layouts.showingPreview = true
            layouts.showingMappedPreview = false
            restoreDetails.open()
        }
        function onPreviewInvalidated() {
            if (layouts.reportPrivate) { layouts.cancelPaletteReview(); return }
            if (layouts.paletteSelection && !layouts.paletteReviewAllowed()) { layouts.cancelPaletteReview(); return }
            layouts.stalePreview = true
            layouts.showingPreview = true
            restoreDetails.open()
        }
        function onBusyChanged() {
            if (!layouts.api.busy && layouts.mappingRequestPending) Qt.callLater(function() {
                if (!layouts.api.busy && layouts.mappingRequestPending) layouts.cancelMappingReview()
            })
        }
        function onMappedPreviewReady() {
            if (!layouts.mappingRequestPending || layouts.reportPrivate || layouts.panel.mode !== "profiles") {
                layouts.cancelMappingReview()
                return
            }
            layouts.mappingRequestPending = false
            layouts.paletteSelection = null
            layouts.paletteCancelled = false
            layouts.showingResumePreview = false
            layouts.stalePreview = false
            layouts.showingPreview = true
            layouts.showingMappedPreview = true
            outputMapper.close()
            restoreDetails.open()
        }
    }

    Dialog {
        id: outputMapper
        parent: layouts
        x: Math.max(0, Math.round((layouts.width - width) / 2))
        y: Math.max(0, Math.round((layouts.height - height) / 2))
        width: Math.min(420, layouts.width)
        height: Math.min(320, layouts.height)
        modal: true
        title: Language.text("Kayıtlı monitörleri eşleştir")
        standardButtons: Dialog.Apply | Dialog.Close
        Component.onCompleted: standardButton(Dialog.Apply).objectName = "mappingReviewButton"
        onClosed: if (layouts.mappingRequestPending) layouts.cancelMappingReview()
        readonly property var sources: layouts.mappingProfileId ? layouts.api.savedOutputs(layouts.mappingProfileId) : []
        readonly property var targets: [({ id: "", name: Language.text("Monitör seç") })].concat(layouts.api.windowMenu?.outputs ?? [])
        onApplied: {
            if (layouts.reportPrivate || layouts.api.busy || layouts.mappingRequestPending) return
            const selected = Object.assign({}, layouts.mappingSelections)
            for (const source of sources) {
                if (!(source in selected) && targets.some(target => target.id === source))
                    selected[source] = source
            }
            layouts.mappingRequestPending = layouts.api.previewMappedGeometry(layouts.mappingProfileId, selected)
        }
        contentItem: ColumnLayout {
            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: Language.text("Sadece önizlemede eşleşen açık pencereler taşınır. Uygulama veya tarayıcı açılmaz.")
            }
            Label {
                Layout.fillWidth: true
                visible: layouts.api.status !== ""
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                text: layouts.api.status
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: outputMapper.sources
                spacing: 6
                delegate: RowLayout {
                    required property string modelData
                    width: ListView.view.width
                    Label { Layout.fillWidth: true; textFormat: Text.PlainText; text: modelData }
                    PanelComboBox {
                        Layout.preferredWidth: 150
                        model: outputMapper.targets
                        textRole: "name"
                        valueRole: "id"
                        currentIndex: Math.max(0, outputMapper.targets.findIndex(target =>
                            target.id === (layouts.mappingSelections[modelData] ?? modelData)))
                        onActivated: {
                            const selection = Object.assign({}, layouts.mappingSelections)
                            selection[modelData] = currentValue
                            layouts.mappingSelections = selection
                        }
                    }
                }
            }
        }
    }

    FileDialog {
        id: importDialog
        title: Language.text("Taşınabilir Prisma profilini seç")
        fileMode: FileDialog.OpenFile
        nameFilters: ["JSON (*.json)"]
        onAccepted: {
            layouts.importSummary = layouts.api.previewImport(selectedFile)
            if (layouts.importSummary.token)
                importDetails.open()
        }
    }

    Dialog {
        id: importDetails
        anchors.centerIn: Overlay.overlay
        width: Math.min(400, layouts.width)
        modal: true
        title: Language.text("İçe aktarma önizlemesi")
        standardButtons: Dialog.Apply | Dialog.Cancel
        onApplied: {
            if (layouts.api.confirmImport(layouts.importSummary.token)) {
                layouts.importSummary = ({})
                close()
            }
        }
        onClosed: {
            if (layouts.importSummary.token)
                layouts.api.cancelImport(layouts.importSummary.token)
            layouts.importSummary = ({})
        }
        contentItem: Label {
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            text: (layouts.importSummary.name || "") + "\n"
                  + Language.text("%1 pencere · %2 monitör").arg(layouts.importSummary.windows || 0).arg(layouts.importSummary.monitors || 0)
                  + (Object.keys(layouts.importSummary.appearance || {}).length > 0
                     ? "\n" + Language.text("Sayısal görünüm ayarları profil bilgisi olarak kaydedilir.") : "")
                  + "\n" + Language.text("Profil kaydedilir; pencere düzeni uygulanmaz ve uygulama açılmaz.")
        }
    }

    FileDialog {
        id: exportDialog
        title: Language.text("Profil düzenini ve mevcut görünümü dışa aktar")
        fileMode: FileDialog.SaveFile
        defaultSuffix: "json"
        nameFilters: ["JSON (*.json)"]
        onAccepted: layouts.api.exportProfile(layouts.exportProfileId, selectedFile,
            Object.assign({ preset: layouts.panel.activeProfile }, layouts.panel.glassPreferences ?? {}))
    }
    spacing: 11

    function saveLayout() {
        if (nameField.text.trim() !== "" && (modeField.text.trim() === ""
                ? api.save(nameField.text) : api.saveMode(nameField.text, modeField.text))) {
            nameField.clear()
            modeField.clear()
        }
    }

    SectionHeading {
        Layout.fillWidth: true
        panel: layouts.panel
        title: Language.text("Masaüstü profilleri")
        PanelButton {
            objectName: "resumePreference"
            visible: layouts.resumeSupported && !layouts.panel.safeMode && !layouts.panel.presentationMode
            enabled: layouts.api.available && !layouts.api.busy
            text: Language.text("Son profili hatırla")
            symbol: "history"
            iconOnly: layouts.width < 345
            iconSize: 14
            fontSize: 11
            selected: layouts.api.resumeEnabled === true
            Accessible.checkable: true
            Accessible.checked: selected
            Accessible.description: Language.text("Son uygulanan profili sonraki açılışta öner; kendiliğinden yerleştirme yapma.")
            tipEnabled: true
            tipText: Accessible.description
            Layout.preferredHeight: Look.controlHeight
            onClicked: layouts.api.resumeEnabled = !layouts.api.resumeEnabled
        }
    }

    PanelCard {
        objectName: "resumeSuggestionRow"
        visible: layouts.resumeSupported && !!layouts.resumeSuggestion.id && !layouts.panel.safeMode && !layouts.panel.presentationMode
        Layout.fillWidth: true
        Layout.preferredHeight: 44
        RowLayout {
            anchors { fill: parent; margins: Look.gap }
            spacing: Look.gap
            SymbolIcon {
                Layout.preferredWidth: 16; Layout.preferredHeight: 16
                name: "history"; ink: Look.bright || Look.ink
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 0
                Text {
                    Layout.fillWidth: true
                    text: Language.text("Kaldığın yerden devam et")
                    textFormat: Text.PlainText; elide: Text.ElideRight
                    color: Look.ink
                    font { family: Look.family; pixelSize: Look.captionSize; weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    text: layouts.resumeSuggestion.name ?? ""
                    textFormat: Text.PlainText; elide: Text.ElideRight
                    color: Look.quiet
                    font { family: Look.family; pixelSize: Look.type(10) }
                }
            }
            PanelButton {
                objectName: "resumePreview"
                Layout.preferredHeight: 28
                enabled: layouts.api.available && !layouts.api.busy
                selected: true
                fontSize: 11
                text: Language.text("Önizle")
                Accessible.description: (layouts.resumeSuggestion.name ?? "") + " · " + Language.text("Açık pencereleri önizle; yeni uygulama veya dosya açılmaz.")
                onClicked: layouts.previewResume(layouts.resumeSuggestion.id)
            }
            PanelButton {
                objectName: "resumeDismiss"
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                enabled: !layouts.api.busy
                iconOnly: true
                symbol: "close"
                iconSize: 14
                text: Language.text("Bu açılışta önerme")
                onClicked: layouts.api.dismissResumeSuggestion()
            }
        }
    }

    PanelButton {
        readonly property string suggestedId: layouts.panel.monitorSuggestedProfileId ?? ""
        readonly property var suggestedProfile: (layouts.api.profiles ?? []).find(profile => profile.id === suggestedId)
        objectName: "monitorSuggestedProfile"
        visible: !!suggestedProfile
        enabled: !layouts.api.busy && layouts.api.available
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        text: Language.text("Monitör düzeni") + " · " + (suggestedProfile?.name ?? "")
        symbol: "layouts"
        accent: layouts.panel.accent
        onClicked: {
            layouts.previewProfile(suggestedId)
            layouts.panel.monitorSuggestedProfileId = ""
        }
    }

    PanelButton {
        objectName: "suggestedProjectProfile"
        visible: !!layouts.suggestion.id
        enabled: !layouts.api.busy
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        selected: true
        text: layouts.suggestion.project + " · " + layouts.suggestion.name
        symbol: "layouts"
        accent: layouts.panel.accent
        onClicked: {
            layouts.forgetPaletteReview()
            if (layouts.api.apply(layouts.suggestion.id))
                layouts.showingPreview = false
        }
    }

    PanelButton {
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        visible: (layouts.project.variants ?? []).length > 1
        enabled: !layouts.api.busy
        text: layouts.project.name + " · " + Language.text("Proje modları")
        symbol: "layouts"
        accent: layouts.panel.accent
        onClicked: variantsMenu.open()
        PanelMenu {
            id: variantsMenu
            Instantiator {
                model: layouts.project.variants ?? []
                delegate: PanelMenuItem {
                    required property var modelData
                    text: modelData.mode ? modelData.mode + " · " + modelData.name : modelData.name
                    onTriggered: { layouts.forgetPaletteReview(); layouts.api.apply(modelData.id) }
                }
                onObjectAdded: (index, object) => variantsMenu.insertItem(index, object)
                onObjectRemoved: (index, object) => variantsMenu.removeItem(object)
            }
        }
    }

    FolderDialog {
        id: projectFolder
        title: Language.text("Projeyi profile bağla")
        onAccepted: layouts.api.bindProject(layouts.bindingProfile, selectedFolder.toString())
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Look.gap
        PanelTextField {
            id: nameField
            objectName: "profileName"
            Layout.fillWidth: true
            Layout.preferredWidth: 180
            Layout.preferredHeight: 38
            enabled: layouts.api.available && !layouts.api.busy
            placeholderText: Language.text("Profil adı")
            Accessible.name: placeholderText
            placeholderTextColor: layouts.panel.muted
            color: layouts.panel.ink
            maximumLength: 48
            selectByMouse: true
            leftPadding: Look.inset
            font { family: layouts.panel.typeface; pixelSize: Look.type(13) }
            onAccepted: layouts.saveLayout()
        }
        PanelButton {
            objectName: "saveProfile"
            Layout.preferredHeight: 38
            enabled: layouts.api.available && !layouts.api.busy && nameField.text.trim() !== ""
            text: Language.text("Kaydet")
            glyph: "document-save"
            selected: enabled
            accent: layouts.panel.accent
            onClicked: layouts.saveLayout()
        }
    }

    PanelButton {
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        enabled: !layouts.api.busy
        text: Language.text("Profili JSON’dan içe aktar…")
        glyph: "document-import"
        accent: layouts.panel.accent
        onClicked: importDialog.open()
    }

    PanelTextField {
        id: modeField
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        enabled: layouts.api.available && !layouts.api.busy
        placeholderText: Language.text("Mod etiketi (isteğe bağlı)")
        Accessible.name: placeholderText
        maximumLength: 32
        onAccepted: layouts.saveLayout()
    }

    RowLayout {
        Layout.fillWidth: true
        visible: layouts.api.canUndo || (layouts.api.restoreReport ?? []).length > 0
        PanelButton {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            enabled: layouts.api.canUndo && layouts.api.available && !layouts.api.busy
            text: Language.text("Düzeni geri al")
            glyph: "edit-undo"
            accent: layouts.panel.accent
            onClicked: {
                layouts.showingPreview = false
                layouts.forgetPaletteReview()
                layouts.api.undo()
            }
            ToolTip.visible: hovered
            ToolTip.text: Language.text("Önceden açık pencereleri geri taşır; yeni açılanları kapatmaz.")
        }
        PanelButton {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            enabled: layouts.reportRows.length > 0 && !layouts.reportPrivate && !(layouts.paletteSelection && layouts.paletteCancelled)
            objectName: "restoreReportButton"
            text: layouts.showingPreview ? Language.text("Son önizleme") : Language.text("Pencere raporu")
            glyph: "view-list-details"
            accent: layouts.panel.accent
            onClicked: if (!layouts.reportPrivate && !(layouts.paletteSelection && layouts.paletteCancelled)) restoreDetails.open()
        }
    }

    Dialog {
        id: restoreDetails
        parent: layouts
        x: Math.max(0, Math.round((layouts.width - width) / 2))
        y: Math.max(0, Math.round((layouts.height - height) / 2))
        width: Math.min(420, layouts.width)
        height: Math.min(330, layouts.height)
        modal: true
        palette.window: Look.ground
        palette.windowText: layouts.panel.ink
        palette.base: Look.ground
        palette.text: layouts.panel.ink
        palette.button: "#323644"
        palette.buttonText: layouts.panel.ink
        background: Rectangle {
            radius: Look.outer(12)
            color: Look.ground
            border.color: Qt.alpha(layouts.panel.accent, 0.32)
        }
        title: layouts.showingResumePreview && layouts.showingPreview ? Language.text("Oturuma devam önizlemesi")
               : layouts.showingMappedPreview && layouts.showingPreview ? Language.text("Monitör eşleştirme planı")
               : layouts.showingPreview ? Language.text("Tahmini pencere planı") : Language.text("Pencere raporu")
        readonly property bool canApply: !layouts.reportPrivate && layouts.showingPreview && !layouts.stalePreview
            && (layouts.previewProfileId || layouts.showingMappedPreview)
            && (!(layouts.showingResumePreview || layouts.showingMappedPreview) || layouts.reportRows.some(row => row.entry.status === "move"))
        footer: RowLayout {
            spacing: Look.gap
            Item { Layout.fillWidth: true }
            PanelButton {
                objectName: "restorePreviewApply"
                visible: restoreDetails.canApply
                enabled: visible && !layouts.api.busy
                Layout.preferredHeight: 30
                text: Language.text("Uygula")
                selected: true
                accent: layouts.panel.accent
                onClicked: restoreDetails.applyReview()
            }
            PanelButton {
                objectName: "restorePreviewClose"
                Layout.preferredHeight: 30
                text: Language.text("Kapat")
                onClicked: restoreDetails.close()
            }
        }
        function applyReview() {
            if (!canApply) return
            if (layouts.reportPrivate) { layouts.cancelPaletteReview(); return }
            if (layouts.paletteSelection && !layouts.paletteReviewAllowed()) { layouts.cancelPaletteReview(); return }
            if (layouts.api.busy || (layouts.showingResumePreview && layouts.panel.presentationMode))
                return
            const started = layouts.showingResumePreview ? layouts.api.applyPreviewedResume(layouts.previewProfileId)
                : layouts.showingMappedPreview ? layouts.api.applyMappedGeometry(layouts.mappingProfileId)
                : layouts.api.applyPreviewedProfile(layouts.previewProfileId, layouts.previewVersionInfo?.key ?? "")
            if (started) {
                layouts.showingPreview = false
                layouts.paletteSelection = null
                close()
            } else {
                layouts.stalePreview = true
            }
        }
        onClosed: {
            layouts.cancelMappingReview()
            if (layouts.paletteSelection) {
                layouts.paletteCancelled = true
                layouts.showingPreview = false
                layouts.previewProfileId = ""
            }
            if (layouts.showingResumePreview) {
                if (layouts.showingPreview) layouts.api.cancelResumePreview?.()
                layouts.showingResumePreview = false
                layouts.showingPreview = false
            }
        }
        property bool issuesOnly: false
        property bool showChanges: false
        onOpened: {
            issuesOnly = false
            showChanges = false
        }
        contentItem: ColumnLayout {
            spacing: 6

            Label {
                objectName: "paletteProfileReviewName"
                Layout.fillWidth: true
                visible: layouts.showingPreview && !!layouts.paletteSelection && !layouts.paletteCancelled
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                color: layouts.panel.ink
                text: visible ? Language.text("Seçilen profil: %1").arg(layouts.paletteSelection.label) : ""
            }
            Label {
                Layout.fillWidth: true
                visible: layouts.showingPreview && layouts.showingMappedPreview && !layouts.stalePreview
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                color: layouts.panel.ink
                text: Language.text("Önizleme 1 dakika geçerli. Yalnız eşleşen açık pencereler taşınır.")
            }
            Label {
                objectName: "resumePreviewHint"
                Layout.fillWidth: true
                visible: layouts.showingPreview && layouts.showingResumePreview
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                color: layouts.panel.ink
                text: Language.text("Yalnız kesin eşleşen açık pencereler yerleştirilir. Uygulama, dosya veya sekme açılmaz; sanal masaüstleri değişmez.")
            }
            Label {
                objectName: "restoreVersionComparison"
                Layout.fillWidth: true
                visible: layouts.showingPreview && !layouts.showingMappedPreview && !!layouts.previewVersionInfo
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                color: layouts.panel.ink
                text: !visible || !layouts.historyProfile ? "" :
                    Language.text("Güncel kayıt: %1").arg(layouts.revisionLabel(layouts.historyProfile)) + "\n"
                    + Language.text("Seçili sürüm: %1").arg(layouts.revisionLabel(layouts.previewVersionInfo))
            }
            Label {
                Layout.fillWidth: true
                visible: layouts.showingPreview && (layouts.stalePreview || !!layouts.previewVersionInfo) && !!layouts.api.status
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                color: layouts.panel.muted
                text: layouts.api.status
            }
            PanelButton {
                objectName: "restoreRepreview"
                visible: layouts.stalePreview && (!!layouts.previewProfileId || layouts.showingMappedPreview)
                Layout.fillWidth: true
                enabled: !layouts.api.busy
                text: Language.text("Yeniden önizle")
                accent: layouts.panel.accent
                onClicked: {
                    if (layouts.showingMappedPreview) {
                        restoreDetails.close()
                        layouts.mappingSelections = ({})
                        layouts.api.refreshWindows("")
                        outputMapper.open()
                    } else if (layouts.showingResumePreview) layouts.previewResume(layouts.previewProfileId)
                    else layouts.previewProfile(layouts.previewProfileId, layouts.previewVersionInfo, layouts.paletteSelection)
                }
            }
            RowLayout {
                visible: !layouts.showingPreview
                Layout.fillWidth: true
                PanelButton {
                    objectName: "restoreAllFilter"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredHeight: 32
                    accent: layouts.panel.accent
                    selected: !restoreDetails.issuesOnly
                    text: Language.text("Tümü") + " (" + layouts.reportRows.length + ")"
                    onClicked: restoreDetails.issuesOnly = false
                }
                PanelButton {
                    objectName: "restoreIssuesFilter"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredHeight: 32
                    accent: layouts.panel.accent
                    selected: restoreDetails.issuesOnly
                    text: Language.text("Sorunlar") + " (" + layouts.issueRows.length + ")"
                    onClicked: restoreDetails.issuesOnly = true
                }
            }
            RowLayout {
                visible: layouts.showingPreview && !layouts.stalePreview && !!layouts.previewVersionInfo
                Layout.fillWidth: true
                PanelButton {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredHeight: 29
                    text: Language.text("Uygulama planı")
                    accent: layouts.panel.accent
                    selected: !restoreDetails.showChanges
                    onClicked: restoreDetails.showChanges = false
                }
                PanelButton {
                    objectName: "restoreVersionDiff"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredHeight: 29
                    text: Language.text("Kayıt farkları")
                    accent: layouts.panel.accent
                    selected: restoreDetails.showChanges
                    onClicked: restoreDetails.showChanges = true
                }
            }
            ListView {
                id: changes
                objectName: "restoreVersionChanges"
                visible: restoreDetails.showChanges && !layouts.stalePreview
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: layouts.versionChanges
                clip: true
                spacing: 6
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                header: Label {
                    width: changes.width - 12
                    wrapMode: Text.WordWrap
                    color: layouts.panel.muted
                    text: changes.count > 0 ? Language.text("Seçili eski kayıt → güncel kayıt")
                        : Language.text("Kayıtlar arasında gösterilecek pencere farkı yok.")
                }
                delegate: Label {
                    required property var modelData
                    width: changes.width - 12
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: layouts.panel.ink
                    text: modelData.title + " · " + summary()
                    function summary() {
                        switch (modelData.kind) {
                        case "added": return Language.text("Eklendi: %1").arg(modelData.to)
                        case "removed": return Language.text("Çıkarıldı: %1").arg(modelData.from)
                        case "monitor": return modelData.from + " → " + modelData.to
                        case "geometry": return Language.text("Yerleşimi değişti: %1").arg(modelData.to)
                        default: return Language.text("Kesin eşleşmedi (%1 → %2)").arg(modelData.older).arg(modelData.current)
                        }
                    }
                }
            }
            Label {
                objectName: "restoreReportEmpty"
                visible: (!restoreDetails.showChanges || layouts.stalePreview) && rows.count === 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                wrapMode: Text.WordWrap
                color: layouts.panel.muted
                text: restoreDetails.issuesOnly && layouts.reportRows.length > 0
                    ? Language.text("Pencere yerleşiminde sorun kalmadı.")
                    : Language.text("Gösterilecek pencere yok.")
            }
            ListView {
                id: rows
                objectName: "restoreReportRows"
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: (!restoreDetails.showChanges || layouts.stalePreview) && count > 0
                model: layouts.stalePreview ? [] : !layouts.showingPreview && restoreDetails.issuesOnly ? layouts.issueRows : layouts.reportRows
                clip: true
                spacing: 6
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: RowLayout {
                    id: reportRow
                    required property var modelData
                    readonly property var entry: modelData.entry
                    width: rows.width - 12
                    Label {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        color: layouts.panel.ink
                        wrapMode: Text.Wrap
                        text: [reportRow.entry.title || reportRow.entry.app, reportRow.entry.output].filter(Boolean).join(" · ") + "\n"
                              + Language.text(({ restored: "Yerleştirildi", unmatched: "Eşleşmedi",
                                  missingOutput: "Monitör bağlı değil", constrained: "Tam yerleştirilemedi",
                                  notOpened: "Açılamadı", move: "Yerleştirilecek", launch: "Açılması denenecek",
                                  ignored: "Dokunulmayacak", ready: "Tarayıcı penceresi hazır" })[reportRow.entry.status] || reportRow.entry.status)
                    }
                    PanelButton {
                        visible: !layouts.showingPreview && !layouts.showingMappedPreview && layouts.api.lastReportResume !== true
                            && ["unmatched", "missingOutput"].includes(reportRow.entry.status)
                        enabled: layouts.api.available && !layouts.api.busy
                        text: Language.text("Yeniden önizle")
                        onClicked: {
                            layouts.previewProfileId = ""
                            layouts.previewVersionInfo = null
                            layouts.api.previewReport()
                        }
                    }
                    PanelButton {
                        objectName: "restoreRetry" + reportRow.modelData.row
                        visible: !layouts.showingPreview && reportRow.entry.retryable === true
                        enabled: layouts.api.available && !layouts.api.busy
                        text: Language.text("Yeniden dene")
                        Accessible.description: reportRow.entry.title || reportRow.entry.app || ""
                        onClicked: layouts.api.retryWindow(reportRow.modelData.row)
                    }
                }
            }
        }
    }

    ListView {
        id: savedProfiles
        Layout.fillWidth: true
        Layout.fillHeight: true
        model: layouts.api.profiles
        clip: true
        spacing: 6
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: RowLayout {
            id: row
            required property var modelData
            required property int index
            width: ListView.view.width - 6
            height: 51
            spacing: 5

            ItemDelegate {
                id: applyLayout
                objectName: "applyProfile" + row.index
                Layout.fillWidth: true
                Layout.fillHeight: true
                enabled: layouts.api.available && !layouts.api.busy
                text: row.modelData.name
                Accessible.name: text + Language.text(" düzenini uygula")
                hoverEnabled: true
                onClicked: {
                    layouts.forgetPaletteReview()
                    if (layouts.api.apply(row.modelData.id))
                        layouts.showingPreview = false
                }
                background: PanelCard { hovered: applyLayout.hovered; pressed: applyLayout.down; focused: applyLayout.activeFocus }
                contentItem: RowLayout {
                    spacing: 9
                    Image {
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                        sourceSize: Qt.size(48, 48)
                        source: "image://desktop-icons/symbol/view-grid"
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Text {
                            Layout.fillWidth: true
                            text: applyLayout.text + (row.modelData.mode ? " · " + row.modelData.mode : "")
                            elide: Text.ElideRight
                            color: layouts.panel.ink
                            font { family: layouts.panel.typeface; pixelSize: Look.type(13); weight: Font.DemiBold }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: Language.text("%1 pencere · %2 monitör").arg(row.modelData.windows).arg(row.modelData.monitors)
                                + (row.modelData.content ? " · " + row.modelData.content : "")
                            elide: Text.ElideRight
                            color: layouts.panel.muted
                            font { family: layouts.panel.typeface; pixelSize: Look.captionSize }
                        }
                    }
                    Image {
                        Layout.preferredWidth: 15
                        Layout.preferredHeight: 15
                        sourceSize: Qt.size(48, 48)
                        source: "image://desktop-icons/symbol/go-next"
                    }
                }
            }

            PanelButton {
                objectName: "projectLinksButton" + row.index
                Layout.preferredWidth: 32
                Layout.preferredHeight: 40
                enabled: !layouts.api.busy
                text: Language.text("Proje bağlantıları")
                symbol: "folder"
                iconOnly: true
                accent: layouts.panel.accent
                onClicked: links.open()
                PanelMenu {
                    id: links
                    PanelMenuItem {
                        text: Language.text("Proje klasörünü seç…")
                        onTriggered: {
                            layouts.bindingProfile = row.modelData.id
                            projectFolder.open()
                        }
                    }
                    PanelMenuItem {
                        visible: !!layouts.project.path
                        height: visible ? implicitHeight : 0
                        text: Language.text("Bu projeyi bağla")
                        onTriggered: layouts.api.bindProject(row.modelData.id, layouts.project.path)
                    }
                    PanelMenuItem {
                        text: Language.text("Uygulamadan önce önizle")
                        enabled: layouts.api.available && !layouts.api.busy
                        onTriggered: layouts.previewProfile(row.modelData.id)
                    }
                    PanelMenuItem {
                        text: Language.text("Yalnızca açık pencereleri yerleştir")
                        enabled: layouts.api.available && !layouts.api.busy
                        onTriggered: {
                            layouts.showingPreview = false
                            layouts.forgetPaletteReview()
                            layouts.api.applyGeometry(row.modelData.id)
                        }
                    }
                    PanelMenuItem {
                        objectName: "browserRestoreMenu" + row.index
                        text: Language.text("Tarayıcı sekmelerini önizle")
                        enabled: !layouts.api.busy && !layouts.panel.presentationMode
                        onTriggered: layouts.previewBrowser(row.modelData.id)
                    }
                    PanelMenuItem {
                        text: Language.text("Tek ekrana uyarla")
                        enabled: layouts.api.available && !layouts.api.busy
                        onTriggered: {
                            layouts.showingPreview = false
                            layouts.forgetPaletteReview()
                            layouts.api.applyAdapted(row.modelData.id)
                        }
                    }
                    PanelMenuItem {
                        visible: Object.keys(row.modelData.appearance ?? {}).length > 0
                        height: visible ? implicitHeight : 0
                        text: Language.text("İçe aktarılan görünümü dene")
                        onTriggered: layouts.panel.openAppearanceTrial(row.modelData.appearance)
                    }
                    PanelMenuItem {
                        objectName: "mappingMenu" + row.index
                        text: Language.text("Kayıtlı monitörleri eşleştir…")
                        enabled: layouts.api.available && !layouts.api.busy && !layouts.reportPrivate
                        onTriggered: {
                            layouts.mappingProfileId = row.modelData.id
                            layouts.mappingSelections = ({})
                            layouts.api.refreshWindows("")
                            outputMapper.open()
                        }
                    }
                    PanelMenuItem {
                        text: Language.text("Düzeni JSON olarak dışa aktar…")
                        onTriggered: {
                            layouts.exportProfileId = row.modelData.id
                            exportDialog.open()
                        }
                    }
                    PanelMenuItem {
                        objectName: "profileHistory" + row.index
                        text: Language.text("Profil geçmişi")
                        enabled: (row.modelData.versionDetails ?? []).length > 0
                        onTriggered: layouts.openHistory(row.modelData.id)
                    }
                    Instantiator {
                        model: row.modelData.projects ?? []
                        delegate: PanelMenuItem {
                            required property var modelData
                            text: Language.text("Bağlantıyı kaldır · ") + modelData.split("/").pop()
                            onTriggered: layouts.api.unbindProject(row.modelData.id, modelData)
                        }
                        onObjectAdded: (index, object) => links.insertItem(index + 9, object)
                        onObjectRemoved: (index, object) => links.removeItem(object)
                    }
                }
            }

            PanelButton {
                objectName: "profileHistoryButton" + row.index
                Layout.preferredWidth: 32
                Layout.preferredHeight: 40
                visible: (row.modelData.versionDetails ?? []).length > 0
                enabled: !layouts.api.busy
                text: Language.text("Profil geçmişi")
                iconOnly: true
                symbol: "history"
                accent: layouts.panel.accent
                onClicked: layouts.openHistory(row.modelData.id)
            }
            PanelButton {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 40
                enabled: layouts.api.available && !layouts.api.busy
                text: row.modelData.name + Language.text(" düzenini güncelle")
                glyph: "view-refresh"
                iconOnly: true
                accent: layouts.panel.accent
                onClicked: layouts.api.update(row.modelData.id)
            }
        }
        Text {
            anchors.fill: parent
            anchors.margins: Look.inset
            visible: savedProfiles.count === 0
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: layouts.api.available ? Language.text("Pencerelerini yerleştirip ilk profilini kaydet.") : Language.text("Pencere profilleri için KDE Plasma oturumu gerekli.")
            color: layouts.panel.muted
            font { family: layouts.panel.typeface; pixelSize: Look.bodySize }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: layouts.api.status !== ""
        text: layouts.api.status
        wrapMode: Text.WordWrap
        color: layouts.api.busy ? layouts.panel.accent : layouts.panel.ink
        font { family: layouts.panel.typeface; pixelSize: Look.bodySize }
    }
}
