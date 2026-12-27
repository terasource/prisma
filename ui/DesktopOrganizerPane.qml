pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "DesktopOrganizer.js" as Organizer
import "DesktopGrouping.js" as Grouping

ColumnLayout {
    id: pane
    objectName: "desktopOrganizerPane"
    required property var panel
    readonly property bool available: panel.organizerAvailable
    // No private reference is parsed, rendered or made actionable in a blocked view.
    readonly property var modelState: available ? Organizer.parse(panel.organizerStore) : null
    readonly property var groups: modelState?.groups ?? []
    readonly property var group: groups.find(entry => entry.id === selectedId) ?? groups[0] ?? null
    readonly property var items: group?.items ?? []
    property string selectedId: ""
    property string editMode: "" // create, rename, app, move
    property string editTarget: ""
    property string removeTarget: ""
    property string feedback: ""
    property var catalogRows: []
    property var smartPlan: null
    property var smartSelection: []
    property var smartUndo: null
    property var moveDraft: null
    property string moveTargetId: ""
    readonly property bool moveFresh: available && panel.mode === "organizer" && visible && editMode === "move"
        && !!moveDraft && panel.organizerStore === moveDraft.before && group?.id === moveDraft.source
    readonly property var moveOptions: moveFresh
        ? Organizer.moveTargets(modelState, moveDraft.source, moveDraft.kind, moveDraft.ref) : []
    readonly property var moveItemPreview: moveFresh ? liveItem(moveDraft.kind, moveDraft.ref) : null
    readonly property var moveReview: moveFresh && moveTargetId
        ? Organizer.previewMove(modelState, moveDraft.source, moveTargetId, moveDraft.kind, moveDraft.ref) : null
    onVisibleChanged: if (!visible && editMode === "move") clearEditor()
    Connections {
        target: pane.panel
        function onModeChanged() {
            if (pane.editMode === "move" && pane.panel.mode !== "organizer") pane.clearEditor()
        }
        function onOrganizerStoreChanged() {
            if (pane.editMode === "move" && pane.moveDraft && pane.panel.organizerStore !== pane.moveDraft.before) {
                pane.clearEditor()
                pane.feedback = Language.text("Düzen değişti; yeniden önizle.")
            }
        }
    }
    readonly property var folderListing: panel.organizerFolderListing
    property string folderRequest: ""
    property string folderReview: ""
    property int folderSkipped: 0
    property bool folderTruncated: false
    readonly property var appRows: available && editMode === "app"
        ? Organizer.appChoices(catalogRows, appSearch.text).slice(0, 80) : []
    spacing: Look.gap

    function clearEditor(keepFolder = false) {
        if (!keepFolder) {
            if (folderRequest || folderReview) folderListing?.cancel()
            folderRequest = ""
            folderReview = ""
            folderSkipped = 0
            folderTruncated = false
        }
        editMode = ""
        editTarget = ""
        removeTarget = ""
        catalogRows = []
        smartPlan = null
        smartSelection = []
        moveDraft = null
        moveTargetId = ""
        nameInput?.clear()
        appSearch?.clear()
    }
    Component.onDestruction: if (folderRequest || folderReview) folderListing?.cancel()
    onAvailableChanged: if (!available) {
        if (filePicker) { filePicker.target = ""; filePicker.close() }
        if (folderPicker) { folderPicker.target = ""; folderPicker.close() }
        if (smartFiles) smartFiles.close()
        if (smartFolder) smartFolder.close()
        smartUndo = null
        clearEditor()
        selectedId = ""
        feedback = ""
    }
    function store(next) {
        if (!available || !modelState) return false
        const encoded = Organizer.encode(next)
        if (encoded === null) {
            feedback = Language.text("Eklenemedi · sınır, tekrar veya geçersiz değer")
            return false
        }
        if (smartUndo && encoded !== smartUndo.after) smartUndo = null
        panel.organizerStore = encoded
        feedback = ""
        return true
    }
    function groupLabel(aliases, fallback) {
        return groups.find(entry => aliases.some(alias => entry.name.toLocaleLowerCase() === alias.toLocaleLowerCase()))?.name ?? fallback
    }
    function scanFolder(url) {
        if (!available || !folderListing || !Organizer.localReference("folder", String(url))) return false
        clearEditor()
        const token = folderListing.request(url)
        if (!token) {
            feedback = Language.text("Klasör okunamadı veya önceki istek sürüyor.")
            return false
        }
        folderRequest = token
        feedback = ""
        return true
    }
    Connections {
        target: pane.folderListing
        ignoreUnknownSignals: true
        function onCompleted(token, result) {
            if (!pane.available || token !== pane.folderRequest) return
            pane.folderRequest = ""
            if (result.status !== "ok" || !(result.items?.length > 0)) {
                pane.folderListing.cancel()
                pane.feedback = Language.text(result.status === "folder-limit"
                    ? "Klasörde 512 öğeden fazla var; daha küçük bir klasör seç."
                    : result.status === "ok" ? "Gruplanabilecek başvuru bulunamadı."
                    : "Klasör okunamadı veya artık erişilemiyor.")
                return
            }
            if (!pane.prepareSmart(result.items, token)) {
                pane.folderListing.cancel()
                pane.folderReview = ""
                return
            }
            pane.folderSkipped = result.skipped ?? 0
            pane.folderTruncated = result.truncated === true
        }
    }
    function startSmart(selection) { return prepareSmart(selection, "") }
    function prepareSmart(selection, reviewToken) {
        if (!available || !modelState || !selection || typeof selection.length !== "number" || selection.length > Organizer.maxTotal) return false
        const input = Array.from(selection)
        clearEditor(!!reviewToken)
        folderReview = reviewToken
        const labels = {
            work: groupLabel(["Work", "İş"], Language.text("İş")),
            apps: groupLabel(["Apps", "Uygulamalar"], Language.text("Uygulamalar")),
            projects: groupLabel(["Projects", "Projeler"], Language.text("Projeler"))
        }
        const catalogue = input.some(item=>item.kind === "app") ? currentCatalog() : []
        smartPlan = Grouping.propose(modelState, input, catalogue, labels)
        if (!smartPlan) { feedback = Language.text("Geçersiz gruplama önerisi"); return false }
        // Directory previews can contain many entries. Require the user to pick
        // the matching references instead of preselecting beyond group capacity.
        smartSelection = reviewToken ? [] : smartPlan.rows.map((row,index)=>row.status === "ready" ? index : -1).filter(index=>index >= 0)
        return true
    }
    function toggleSmart(index) {
        if (!available || smartPlan?.rows[index]?.status !== "ready") return
        smartSelection = smartSelection.includes(index) ? smartSelection.filter(value=>value !== index) : smartSelection.concat([index])
    }
    function applySmart() {
        if (!available || !smartPlan || !smartSelection.length) return false
        if (folderReview && !folderListing?.verify(folderReview,
                smartSelection.map(index => ({kind: smartPlan.rows[index]?.item.kind, ref: smartPlan.rows[index]?.item.ref})))) {
            clearEditor()
            feedback = Language.text("Klasör içeriği değişti; yeniden önizle.")
            return false
        }
        const catalogue = smartPlan.rows.some(row=>row.item.kind === "app") ? currentCatalog() : []
        const result = Grouping.apply(modelState, smartPlan, smartSelection, catalogue)
        if (!result.state) {
            feedback = Language.text(result.error === "stale" ? "Düzen değişti; yeniden önizle." : "Grup kapasitesi veya seçim uygun değil.")
            return false
        }
        const before = panel.organizerStore
        if (!store(result.state)) return false
        smartUndo = { before, after: panel.organizerStore }
        clearEditor()
        feedback = Language.text("Başvurular gruplandı; dosyalar aynı yerde.")
        return true
    }
    function undoSmart() {
        if (!available || !smartUndo || panel.organizerStore !== smartUndo.after || !Organizer.parse(smartUndo.before)) return false
        panel.organizerStore = smartUndo.before
        smartUndo = null
        clearEditor()
        feedback = Language.text("Gruplama geri alındı.")
        return true
    }
    function choose(id) {
        if (!available || !groups.some(entry => entry.id === id)) return
        clearEditor()
        selectedId = id
        feedback = ""
    }
    function editName(mode) {
        if (!available || !modelState || (mode === "rename" && !group)) return
        clearEditor()
        editMode = mode
        editTarget = mode === "rename" ? group.id : ""
        nameInput.text = mode === "rename" ? group.name : ""
        nameInput.forceActiveFocus()
        nameInput.selectAll()
    }
    function saveName() {
        if (!available || !modelState || !["create", "rename"].includes(editMode)) return
        const created = editMode === "create"
        const next = created ? Organizer.createGroup(modelState, nameInput.text) : Organizer.renameGroup(modelState, editTarget, nameInput.text)
        if (store(next)) {
            if (created) selectedId = next.groups[next.groups.length - 1].id
            clearEditor()
        }
    }
    function currentCatalog() {
        return available ? panel.organizerCatalog() : []
    }
    function chooseApp() {
        if (!available || !group) return
        clearEditor()
        editTarget = group.id
        catalogRows = currentCatalog() // app catalogue only; never inspect desktop files
        editMode = "app"
        appSearch.forceActiveFocus()
    }
    function addApp(reference) {
        if (!available || editMode !== "app" || !editTarget) return false
        // Do not trust an old selection or a persisted application ID.
        const next = Organizer.addApp(modelState, editTarget, reference, currentCatalog())
        if (!store(next)) return false
        clearEditor()
        return true
    }
    function addReference(kind, ref, target) {
        if (!available || !target) return false
        return store(Organizer.addLocal(modelState, target, kind, ref))
    }
    function liveItem(kind, ref) {
        return available ? items.find(item => item.kind === kind && item.ref === ref) ?? null : null
    }
    function openItem(kind, ref) {
        if (!group || !liveItem(kind, ref)) return
        if (!panel.openOrganizerReference(group.id, kind, ref))
            feedback = Language.text("Başvuru artık erişilemiyor")
    }
    function removeItem(kind, ref) {
        if (liveItem(kind, ref) && group) store(Organizer.removeItem(modelState, group.id, kind, ref))
    }
    function beginReferenceMove(kind, ref) {
        if (!available || panel.mode !== "organizer" || !visible || !group || !liveItem(kind, ref)) return false
        const source = group.id
        clearEditor()
        moveDraft = {before:panel.organizerStore, source, kind, ref}
        editMode = "move"
        feedback = ""
        moveTarget.forceActiveFocus()
        return true
    }
    function chooseMoveTarget(id) {
        if (!moveFresh || !moveOptions.some(row => row.id === id)) return false
        moveTargetId = id
        return true
    }
    function applyReferenceMove() {
        if (!moveFresh || !moveReview || panel.organizerStore !== moveDraft.before) return false
        const target = moveReview.target
        const next = Organizer.applyMove(Organizer.parse(panel.organizerStore), moveReview)
        if (!next) {
            clearEditor()
            feedback = Language.text("Düzen değişti; yeniden önizle.")
            return false
        }
        // Clear the review before the single store assignment; its change
        // signal must not mistake this explicit commit for an external edit.
        clearEditor()
        if (!store(next)) return false
        selectedId = target
        feedback = Language.text("Başvuru taşındı; dosyalar aynı yerde.")
        return true
    }
    FileDialog {
        id: filePicker
        title: Language.text("Dosya seç")
        fileMode: FileDialog.OpenFile
        property string target: ""
        onAccepted: { pane.addReference("file", String(selectedFile), target); target = "" }
        onRejected: target = ""
    }
    FolderDialog {
        id: folderPicker
        title: Language.text("Klasör seç")
        property string target: ""
        onAccepted: { pane.addReference("folder", String(selectedFolder), target); target = "" }
        onRejected: target = ""
    }

    FileDialog {
        id: smartFiles
        title: Language.text("Gruplamak için dosyaları seç")
        fileMode: FileDialog.OpenFiles
        onAccepted: if (pane.available) pane.startSmart(Array.from(selectedFiles, ref=>({kind:"file",ref:String(ref)})))
    }
    FolderDialog {
        id: smartFolder
        title: Language.text("Gruplamak için klasör seç")
        onAccepted: if (pane.available) {
            if (pane.folderListing) pane.scanFolder(selectedFolder)
            else pane.startSmart([{kind:"folder",ref:String(selectedFolder)}])
        }
    }

    component Caption: Text {
        color: Look.quiet
        font { family: Look.family; pixelSize: Look.captionSize }
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }
    component Action: PanelButton {
        Layout.preferredHeight: Look.controlHeight
        accent: pane.panel.accent
        iconSize: 15
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Look.gap
        SymbolIcon {
            name: "grid"; ink: pane.panel.accent
            Layout.preferredWidth: 22; Layout.preferredHeight: 22
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Text {
                Layout.fillWidth: true
                text: Language.text("Masa grupları")
                color: Look.ink
                elide: Text.ElideRight
                font { family: Look.family; pixelSize: Look.headingSize; weight: Font.DemiBold }
            }
            Caption {
                Layout.fillWidth: true
                text: Language.text("Yalnızca başvurular · dosyalar taşınmaz")
            }
        }
        Action {
            objectName: "organizerBoardOpen"
            iconOnly: true; symbol: "windows"; text: Language.text("Masa panosunu aç")
            Layout.preferredWidth: Look.controlHeight
            enabled: pane.available && !!pane.modelState
            onClicked: pane.panel.openOrganizerBoard()
        }
        Action {
            objectName: "organizerBack"
            iconOnly: true; symbol: "back"; text: Language.text("Dosya rafı")
            Layout.preferredWidth: Look.controlHeight
            onClicked: pane.panel.toggle("tools", true)
        }
    }

    ColumnLayout {
        visible: pane.available && !!pane.modelState
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Look.gap
        RowLayout {
            visible: pane.editMode !== "move" && !pane.smartPlan && !pane.folderRequest
            Layout.fillWidth: true
            spacing: Look.unit
            Action { objectName:"organizerSmartFiles"; Layout.fillWidth:true; Layout.minimumWidth:0; text:Language.text("Dosyaları ayır"); symbol:"grid"; onClicked:{ pane.clearEditor(); smartFiles.open() } }
            Action { objectName:"organizerSmartFolder"; Layout.fillWidth:true; Layout.minimumWidth:0
                text:Language.text(pane.folderListing ? "Klasörü tara" : "Klasörü öner")
                symbol:"folder"; onClicked:{ pane.clearEditor(); smartFolder.open() } }
            Action { Layout.fillWidth:true; Layout.minimumWidth:0; text:Language.text("Favorileri grupla"); symbol:"apps"; onClicked:pane.startSmart(Organizer.appChoices(Array.from(desktop.favorites?.() ?? [])).slice(0,Organizer.maxTotal).map(row=>({kind:"app",ref:row.id}))) }
            Action { objectName:"organizerSmartUndo"; visible:!!pane.smartUndo; iconOnly:true; symbol:"history"; text:Language.text("Gruplamayı geri al"); Layout.preferredWidth:Look.controlHeight; onClicked:pane.undoSmart() }
        }
        RowLayout {
            visible: pane.editMode !== "move" && !pane.smartPlan && !pane.folderRequest
            Layout.fillWidth: true
            spacing: Look.unit
            PanelComboBox {
                id: groupChoice
                objectName: "organizerGroup"
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                enabled: pane.groups.length > 0
                Accessible.name: Language.text("Grup seç")
                model: pane.groups.map(entry => entry.name + " · " + entry.items.length)
                function syncIndex() { currentIndex = pane.groups.findIndex(entry => entry.id === pane.group?.id) }
                onModelChanged: Qt.callLater(syncIndex)
                Component.onCompleted: syncIndex()
                Connections { target: pane; function onGroupChanged() { groupChoice.syncIndex() } }
                onActivated: index => pane.choose(pane.groups[index]?.id ?? "")
            }
            Action {
                objectName: "organizerNew"
                iconOnly: true; symbol: "plus"; text: Language.text("Yeni grup")
                enabled: pane.groups.length < Organizer.maxGroups
                Layout.preferredWidth: Look.controlHeight
                onClicked: pane.editName("create")
            }
            Action {
                objectName: "organizerRename"
                iconOnly: true; symbol: "note"; text: Language.text("Grubu yeniden adlandır")
                enabled: !!pane.group
                Layout.preferredWidth: Look.controlHeight
                onClicked: pane.editName("rename")
            }
            Action {
                objectName: "organizerRemoveGroup"
                iconOnly: true; symbol: "trash"; text: Language.text("Grubu kaldır")
                enabled: !!pane.group
                Layout.preferredWidth: Look.controlHeight
                onClicked: { pane.clearEditor(); pane.removeTarget = pane.group.id }
            }
        }
        RowLayout {
            visible: pane.editMode === "create" || pane.editMode === "rename"
            Layout.fillWidth: true
            spacing: Look.unit
            PanelTextField {
                id: nameInput
                objectName: "organizerName"
                Layout.fillWidth: true
                maximumLength: Organizer.maxName
                placeholderText: Language.text("Grup adı")
                Accessible.name: placeholderText
                onAccepted: if (nameSave.enabled) pane.saveName()
            }
            Action {
                id: nameSave
                objectName: "organizerNameSave"
                text: Language.text("Kaydet")
                enabled: !!Organizer.groupName(nameInput.text)
                onClicked: pane.saveName()
            }
            Action {
                iconOnly: true; symbol: "close"; text: Language.text("Vazgeç")
                Layout.preferredWidth: Look.controlHeight
                onClicked: pane.clearEditor()
            }
        }
        Rectangle {
            visible: pane.removeTarget !== ""
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            radius: Look.controlRadius
            color: Look.raised
            RowLayout {
                anchors.fill: parent
                anchors.margins: Look.gap
                spacing: Look.unit
                Text {
                    Layout.fillWidth: true
                    text: Language.text("Yalnızca grup kaldırılır. Dosyalar silinmez.")
                    color: Look.ink
                    font { family: Look.family; pixelSize: Look.captionSize }
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }
                Action {
                    objectName: "organizerConfirmRemove"
                    text: Language.text("Kaldır")
                    onClicked: if (pane.store(Organizer.removeGroup(pane.modelState, pane.removeTarget))) {
                        pane.selectedId = ""
                        pane.clearEditor()
                    }
                }
                Action {
                    iconOnly: true; symbol: "close"; text: Language.text("Vazgeç")
                    Layout.preferredWidth: Look.controlHeight
                    onClicked: pane.clearEditor()
                }
            }
        }
        RowLayout {
            visible: !!pane.group && pane.editMode !== "app" && pane.editMode !== "move" && !pane.smartPlan && !pane.folderRequest
            Layout.fillWidth: true
            spacing: Look.unit
            Action {
                objectName: "organizerApps"
                Layout.fillWidth: true; Layout.minimumWidth: 0
                text: Language.text("Uygulama"); symbol: "apps"
                enabled: pane.items.length < Organizer.maxItems
                onClicked: pane.chooseApp()
            }
            Action {
                objectName: "organizerFile"
                Layout.fillWidth: true; Layout.minimumWidth: 0
                text: Language.text("Dosya"); symbol: "note"
                enabled: pane.items.length < Organizer.maxItems
                onClicked: { pane.clearEditor(); filePicker.target = pane.group.id; filePicker.open() }
            }
            Action {
                objectName: "organizerFolder"
                Layout.fillWidth: true; Layout.minimumWidth: 0
                text: Language.text("Klasör"); symbol: "folder"
                enabled: pane.items.length < Organizer.maxItems
                onClicked: { pane.clearEditor(); folderPicker.target = pane.group.id; folderPicker.open() }
            }
        }
        RowLayout {
            visible: pane.editMode === "app"
            Layout.fillWidth: true
            spacing: Look.unit
            PanelTextField {
                id: appSearch
                objectName: "organizerAppSearch"
                Layout.fillWidth: true
                placeholderText: Language.text("Uygulama ara")
                Accessible.name: placeholderText
                maximumLength: Organizer.maxName
            }
            Action {
                iconOnly: true; symbol: "close"; text: Language.text("Vazgeç")
                Layout.preferredWidth: Look.controlHeight
                onClicked: pane.clearEditor()
            }
        }

        ListView {
            id: refs
            objectName: "organizerItems"
            visible: pane.editMode !== "app" && pane.editMode !== "move" && !pane.smartPlan && !pane.folderRequest
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 56
            model: visible ? pane.items : []
            spacing: Look.unit
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Rectangle {
                id: card
                required property var modelData
                required property int index
                width: refs.width
                height: 48
                radius: Look.controlRadius
                color: open.hovered ? Look.raised : Look.card
                border.color: Look.hairline
                border.width: 1
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: Look.unit
                    spacing: Look.unit
                    Action {
                        id: open
                        objectName: "organizerOpen-" + card.index
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumWidth: 0
                        text: card.modelData.label
                        plain: true
                        Accessible.name: Language.text("Aç") + ": " + text
                        contentItem: RowLayout {
                            spacing: Look.gap
                            Item {
                                Layout.preferredWidth: 29; Layout.preferredHeight: 29
                                AppIcon {
                                    anchors.fill: parent
                                    visible: card.modelData.kind === "app"
                                    name: card.modelData.label
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    visible: card.modelData.kind !== "app"
                                    radius: Look.smallRadius
                                    color: Look.chip
                                    SymbolIcon {
                                        anchors.centerIn: parent
                                        width: 16; height: 16
                                        name: card.modelData.kind === "folder" ? "folder" : "note"
                                        ink: pane.panel.accent
                                    }
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: card.modelData.label
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    color: Look.ink
                                    font { family: Look.family; pixelSize: Look.bodySize; weight: Font.Medium }
                                }
                                Caption {
                                    Layout.fillWidth: true
                                    text: Language.text(card.modelData.kind === "app" ? "Uygulama" : card.modelData.kind === "folder" ? "Klasör" : "Dosya")
                                }
                            }
                        }
                        onClicked: pane.openItem(card.modelData.kind, card.modelData.ref)
                    }
                    Action {
                        objectName: "organizerMove-" + card.index
                        Layout.preferredWidth: Look.controlHeight
                        iconOnly: true; symbol: "forward"
                        text: Language.text("Başvuruyu gruba taşı")
                        Accessible.name: text + ": " + card.modelData.label
                        enabled: pane.groups.length > 1
                        onClicked: pane.beginReferenceMove(card.modelData.kind, card.modelData.ref)
                    }
                    Action {
                        objectName: "organizerRemove-" + card.index
                        Layout.preferredWidth: Look.controlHeight
                        iconOnly: true; symbol: "close"
                        text: Language.text("Başvuruyu kaldır")
                        Accessible.name: text + ": " + card.modelData.label
                        onClicked: pane.removeItem(card.modelData.kind, card.modelData.ref)
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                width: Math.max(0, parent.width - 20)
                visible: refs.count === 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: Language.text(pane.group ? "Bu grup boş. Bir başvuru ekle." : "İlk grubunu oluştur.")
                color: Look.quiet
                font { family: Look.family; pixelSize: Look.bodySize }
            }
        }
        ColumnLayout {
            visible: pane.editMode === "move"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Look.gap
            Caption {
                Layout.fillWidth: true
                text: Language.text("Başvuru taşıma önizlemesi")
            }
            PanelCard {
                Layout.fillWidth: true
                Layout.preferredHeight: 64
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: Look.gap
                    spacing: Look.gap
                    SymbolIcon {
                        name: pane.moveItemPreview?.kind === "app" ? "apps" : pane.moveItemPreview?.kind === "folder" ? "folder" : "note"
                        ink: pane.panel.accent
                        Layout.preferredWidth: 22; Layout.preferredHeight: 22
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Text {
                            Layout.fillWidth: true
                            text: pane.moveItemPreview?.label ?? ""
                            textFormat: Text.PlainText; elide: Text.ElideRight
                            color: Look.ink
                            font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
                        }
                        Caption {
                            Layout.fillWidth: true
                            text: Language.text("Kaynak grup: %1").arg(pane.moveFresh ? pane.group.name : "")
                        }
                    }
                }
            }
            PanelComboBox {
                id: moveTarget
                objectName: "organizerMoveTarget"
                Layout.fillWidth: true
                enabled: pane.moveFresh && pane.moveOptions.length > 0
                Accessible.name: Language.text("Hedef grup seç")
                model: pane.moveOptions.map(row => row.name + " · " + row.count + "/" + Organizer.maxItems)
                currentIndex: pane.moveOptions.findIndex(row => row.id === pane.moveTargetId)
                displayText: currentIndex < 0 ? Language.text("Hedef grup seç") : currentText
                onActivated: index => pane.chooseMoveTarget(pane.moveOptions[index]?.id ?? "")
            }
            Text {
                Layout.fillWidth: true
                text: pane.moveOptions.length ? Language.text("Yalnızca grup başvurusu değişir; dosyalar taşınmaz.")
                    : Language.text("Uygun hedef yok · grup dolu veya başvuru zaten var.")
                textFormat: Text.PlainText; wrapMode: Text.WordWrap
                color: Look.quiet
                font { family: Look.family; pixelSize: Look.captionSize }
            }
            Item { Layout.fillHeight: true }
            RowLayout {
                Layout.fillWidth: true
                Action {
                    objectName: "organizerMoveCancel"
                    text: Language.text("Vazgeç")
                    symbol: "back"
                    onClicked: pane.clearEditor()
                }
                Item { Layout.fillWidth: true }
                Action {
                    objectName: "organizerMoveApply"
                    text: Language.text("Başvuruyu taşı")
                    symbol: "forward"
                    enabled: pane.moveFresh && !!pane.moveReview
                    selected: enabled
                    onClicked: pane.applyReferenceMove()
                }
            }
        }
        ListView {
            id: apps
            visible: pane.editMode === "app"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 56
            model: visible ? pane.appRows : []
            clip: true
            spacing: Look.unit
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: PanelButton {
                id: pick
                required property var modelData
                objectName: "organizerApp-" + modelData.id
                width: apps.width
                height: Look.controlHeight + 4
                text: modelData.name
                symbol: "plus"
                quiet: false
                enabled: !pane.items.some(item => item.kind === "app" && item.ref === modelData.id)
                onClicked: pane.addApp(modelData.id)
            }
            Text {
                anchors.centerIn: parent
                visible: apps.count === 0
                text: Language.text("Uygulama bulunamadı")
                color: Look.quiet
                font.pixelSize: Look.bodySize
            }
        }
        ColumnLayout {
            objectName: "organizerFolderScanning"
            visible: !!pane.folderRequest
            Layout.fillWidth: true; Layout.fillHeight: true
            Caption {
                Layout.fillWidth: true
                text: Language.text("Seçili klasör okunuyor · yalnızca doğrudan öğeler")
            }
            BusyIndicator { Layout.alignment: Qt.AlignHCenter; running: !!pane.folderRequest }
            Action { Layout.alignment: Qt.AlignHCenter; text: Language.text("Vazgeç"); symbol: "close"; onClicked: pane.clearEditor() }
        }
        ColumnLayout {
            visible: !!pane.smartPlan
            Layout.fillWidth: true; Layout.fillHeight: true; spacing: Look.gap
            Caption { Layout.fillWidth: true; text: Language.text("Gruplama önizlemesi · dosyalar taşınmaz") }
            Caption {
                Layout.fillWidth: true; visible: !!pane.folderReview
                text: Language.text("Eklenecek öğeleri seç · en çok 120 başvuru")
            }
            Caption {
                Layout.fillWidth: true; visible: pane.folderSkipped > 0 || pane.folderTruncated
                text: Language.text("%1 uygun olmayan öğe atlandı").arg(pane.folderSkipped)
                    + (pane.folderTruncated ? " · " + Language.text("İlk 120 öğe gösteriliyor") : "")
            }
            ListView {
                id: smartRows
                objectName: "organizerSmartRows"
                Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumHeight: 60
                model: pane.smartPlan?.rows ?? []
                clip: true; spacing: Look.unit
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: PanelButton {
                    id: suggestion
                    required property int index
                    required property var modelData
                    objectName:"organizerSmartRow-" + index
                    width: smartRows.width; height: 48
                    selected: pane.smartSelection.includes(index)
                    enabled: modelData.status === "ready"
                    text: modelData.item.label
                    Accessible.name: modelData.item.label + " · " + modelData.name
                    contentItem: RowLayout {
                        spacing: Look.gap
                        SymbolIcon { name: suggestion.selected ? "check" : suggestion.modelData.status === "ready" ? "dot" : "close"; ink: suggestion.selected ? suggestion.face : Look.quiet; Layout.preferredWidth:16; Layout.preferredHeight:16 }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 1
                            Text { objectName:"organizerSmartTitle-" + suggestion.index; Layout.fillWidth:true; elide:Text.ElideRight; textFormat:Text.PlainText; text:suggestion.modelData.item.label; color:suggestion.face; font {family:Look.family;pixelSize:Look.bodySize;weight:Font.Medium} }
                            Caption { objectName:"organizerSmartDetail-" + suggestion.index; Layout.fillWidth:true; color:suggestion.selected ? suggestion.face : Look.quiet; text:suggestion.modelData.status === "ready" ? ("→ " + suggestion.modelData.name) : Language.text(suggestion.modelData.status === "unmatched" ? "Eşleşen kural yok" : "Zaten gruplandı veya tekrar") }
                        }
                    }
                    onClicked:pane.toggleSmart(index)
                }
            }
            Caption { Layout.fillWidth:true; visible:(pane.smartPlan?.invalid ?? 0)>0; text:Language.text("%1 geçersiz başvuru atlandı").arg(pane.smartPlan?.invalid ?? 0) }
            RowLayout {
                Layout.fillWidth:true; spacing:Look.gap
                Action { objectName:"organizerSmartApply"; Layout.fillWidth:true; text:Language.text("Seçileni grupla") + " · " + pane.smartSelection.length; symbol:"check"; enabled:pane.smartSelection.length>0; onClicked:pane.applySmart() }
                Action { objectName:"organizerSmartCancel"; text:Language.text("Vazgeç"); symbol:"close"; onClicked:pane.clearEditor() }
            }
        }
        Caption {
            Layout.fillWidth: true
            text: pane.feedback || (pane.editMode === "app"
                ? Language.text("Katalogdan seç · en çok 80 sonuç")
                : pane.items.length + "/" + Organizer.maxItems + " · " + pane.groups.length + "/" + Organizer.maxGroups)
        }
    }
    Text {
        visible: !pane.available || !pane.modelState
        Layout.fillWidth: true
        Layout.fillHeight: true
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.WordWrap
        text: Language.text(!pane.available ? "Masa grupları bu modda kapalı"
            : "Grup verisi okunamadı; değiştirilmedi.")
        color: Look.quiet
        font { family: Look.family; pixelSize: Look.bodySize }
    }
}
