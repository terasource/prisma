pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "DesktopOrganizer.js" as Organizer

ColumnLayout {
    id: pane
    objectName: "desktopOrganizerPane"
    required property var panel
    readonly property bool available: !!panel.tools && !panel.safeMode && !panel.presentationMode
        && panel.tools.clipboardPrivate === false && panel.tools.presentationMode === false
    // No private reference is parsed, rendered or made actionable in a blocked view.
    readonly property var modelState: available ? Organizer.parse(panel.organizerStore) : null
    readonly property var groups: modelState?.groups ?? []
    readonly property var group: groups.find(entry => entry.id === selectedId) ?? groups[0] ?? null
    readonly property var items: group?.items ?? []
    property string selectedId: ""
    property string editMode: "" // create, rename, app
    property string editTarget: ""
    property string removeTarget: ""
    property string feedback: ""
    property var catalogRows: []
    readonly property var appRows: available && editMode === "app"
        ? Organizer.appChoices(catalogRows, appSearch.text).slice(0, 80) : []
    spacing: Look.gap

    function clearEditor() {
        editMode = ""
        editTarget = ""
        removeTarget = ""
        catalogRows = []
        nameInput?.clear()
        appSearch?.clear()
    }
    onAvailableChanged: if (!available) {
        if (filePicker) { filePicker.target = ""; filePicker.close() }
        if (folderPicker) { folderPicker.target = ""; folderPicker.close() }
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
        panel.organizerStore = encoded
        feedback = ""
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
        if (!available) return []
        const favorites = Array.from(desktop.favorites?.() ?? [])
        const installed = typeof desktop.allApps === "function" ? Array.from(desktop.allApps()) : []
        return favorites.concat(installed)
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
        const item = liveItem(kind, ref)
        if (!item) return
        if (kind === "app") {
            const app = Organizer.resolveApp(item, currentCatalog())
            if (app) panel.launch(app.id)
            else feedback = Language.text("Uygulama artık katalogda yok")
        } else if (!panel.tools.openLocalFile(item.ref)) {
            feedback = Language.text("Başvuru artık erişilemiyor")
        }
    }
    function removeItem(kind, ref) {
        if (liveItem(kind, ref) && group) store(Organizer.removeItem(modelState, group.id, kind, ref))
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
            visible: !!pane.group && pane.editMode !== "app"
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
            visible: pane.editMode !== "app"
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
