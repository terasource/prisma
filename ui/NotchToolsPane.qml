import QtQuick
import "."
import "Language.js" as Language
import QtCore
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

ColumnLayout {
    id: pane

    required property var tools
    property var panel: null
    Settings { id: quick; category: "capture"; property var apps: [] }
    property int editingSlot: -1
    property int filterIndex: 0
    property int currentTab: 0
    property bool useProjectShelf: false
    readonly property bool compactEmptyShelf: panel?.cloneEmptyShelf === true && panel?.mode === "tools" && currentTab === 0
    readonly property string projectShelfPath: panel?.layouts?.projectContext?.path ?? ""
    readonly property string activeShelfPath: useProjectShelf ? projectShelfPath : ""
    property int shelfRevision: 0
    readonly property bool shelfPickerAllowed: !!tools && visible && currentTab === 0
        && !tools.presentationMode && !panel?.safeMode
        && (!panel || ["tools", "clipboardSettings"].includes(panel.mode))
    property var activeShelfPicker: null
    function closeShelfPicker() {
        const dialog = activeShelfPicker
        activeShelfPicker = null
        if (dialog) { dialog.close(); dialog.destroy() }
    }
    function openShelfPicker() {
        if (!shelfPickerAllowed || activeShelfPicker) return
        const dialog = shelfPickerComponent.createObject(pane, {targetProject: activeShelfPath, targetTools: tools})
        if (!dialog) return
        activeShelfPicker = dialog
        dialog.open()
    }
    function acceptShelfPicker(dialog, urls) {
        // A delayed response only belongs to its own live review. Do not
        // revive it after privacy, a changed project/scope or a new picker.
        if (!dialog || dialog !== activeShelfPicker || !shelfPickerAllowed
                || dialog.targetProject !== activeShelfPath || dialog.targetTools !== tools) return
        const project = dialog.targetProject
        const target = dialog.targetTools
        // Copy the selection before closing/destroying its dialog.
        const selected = Array.from(urls ?? [])
        closeShelfPicker()
        if (!selected.length) return
        if (project) target.addProjectShelfFiles(project, selected)
        else target.addShelfFiles(selected)
    }
    onShelfPickerAllowedChanged: if (!shelfPickerAllowed) closeShelfPicker()
    onToolsChanged: closeShelfPicker()
    onActiveShelfPathChanged: { closeShelfPicker(); shelfSearch.clear() }
    onProjectShelfPathChanged: {
        closeShelfPicker()
        shelfValue.clear()
        if (!projectShelfPath) useProjectShelf = false
    }
    Connections {
        target: pane.tools
        function onShelfChanged() { pane.shelfRevision++ }
        function onClipboardPrivacyChanged() {
            if (!pane.tools.stashAvailable) { imagePicker.close(); shotMenu.close() }
            if (pane.tools.presentationMode) {
                shelfValue.clear()
                shelfSearch.clear()
            }
        }
    }
    readonly property color ink: panel ? panel.ink : "#f4f4fd"
    readonly property color muted: panel ? panel.muted : "#b0b2c5"
    readonly property color accent: panel ? panel.accent : "#afbdfb"
    readonly property string typeface: panel ? panel.typeface : Look.family
    signal hideRequested()

    objectName: "notchToolsPane"
    implicitWidth: 430
    implicitHeight: 344
    spacing: 10

    Component {
        id: shelfPickerComponent
        FileDialog {
            id: dialog
            objectName: "shelfFilePicker"
            title: Language.text("Rafa dosya ekle")
            fileMode: FileDialog.OpenFiles
            required property string targetProject
            required property var targetTools
            onAccepted: pane.acceptShelfPicker(dialog, selectedFiles)
            onRejected: if (pane.activeShelfPicker === dialog) pane.closeShelfPicker()
        }
    }

    FileDialog {
        id: imagePicker
        title: Language.text("Görüntü seç")
        fileMode: FileDialog.OpenFile
        nameFilters: ["Images (*.png *.jpg *.jpeg *.webp *.bmp)"]
        onAccepted: {
            if (pane.panel?.shots?.preview(selectedFile)) pane.hideRequested()
        }
    }

    PanelMenu {
        id: shotMenu
        PanelMenuItem {
            text: Language.text("Görüntü seç ve önizle")
            onTriggered: imagePicker.open()
        }
        PanelMenuItem {
            objectName: "shotNativeCapture"
            visible: !!pane.panel?.nativeShell
            enabled: !!pane.panel?.shots?.nativeCaptureAvailable && !pane.panel.shots.capturePending && !pane.panel.shots.blocked
            text: enabled ? Language.text("Bu ekranın görüntüsünü al") : Language.text("Sistem ekran görüntüsü aracını kullan")
            onTriggered: {
                const shots = pane.panel.shots
                pane.hideRequested()
                shots.captureCurrentScreen()
            }
        }
        PanelMenuItem {
            visible: !!pane.panel?.shots?.hasTemporaryCaptures
            text: Language.text("Geçici görüntüleri temizle")
            onTriggered: pane.panel.shots.clearTemporaryCaptures()
        }
    }

    component ToolText: Text {
        color: pane.ink
        font.family: pane.typeface
        font.pixelSize: Look.bodySize
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    component TabButton: PanelButton {
        Layout.fillWidth: true
        Layout.preferredHeight: 34
        family: pane.typeface
        accent: pane.accent
        iconSize: 16
    }

    component ToolButton: PanelButton {
        family: pane.typeface
        accent: pane.accent
        iconSize: 16
        Layout.preferredHeight: 34
    }

    component ToolRow: Rectangle {
        id: row

        property string title
        property string subtitle
        property string glyph
        property url preview
        property bool available: true
        property bool shareable: false
        signal shareRequested()
        property alias actionArea: primary
        property alias removeText: remove.text
        signal activated()
        signal removed()

        color: primary.hovered ? Look.raised : Look.card
        border.width: primary.visualFocus || remove.visualFocus ? 1.5 : 0
        border.color: pane.accent
        radius: Look.corner(15)
        implicitHeight: 46

        ToolButton {
            id: primary
            enabled: row.available
            anchors {
                fill: parent
                rightMargin: row.shareable ? 70 : 37
            }
            text: row.title
            background: null
            contentItem: RowLayout {
                spacing: Look.gap
                Item {
                    Layout.leftMargin: 9
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 28
                    Image {
                        anchors.centerIn: parent
                        width: 19
                        height: 19
                        source: row.preview.toString() === ""
                            ? "image://desktop-icons/symbol/" + row.glyph : row.preview
                        fillMode: Image.PreserveAspectFit
                        sourceSize: Qt.size(48, 48)
                        opacity: row.available ? 1 : 0.45
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    ToolText {
                        Layout.fillWidth: true
                        text: row.title
                        font.weight: Font.DemiBold
                        color: row.available ? pane.ink : pane.muted
                    }
                    ToolText {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: row.subtitle
                        color: pane.muted
                        font.pixelSize: Look.type(10)
                        elide: Text.ElideMiddle
                    }
                }
            }
            onClicked: row.activated()
        }

        ToolButton {
            anchors.right: remove.left
            anchors.verticalCenter: parent.verticalCenter
            visible: row.shareable
            width: 31
            height: 29
            iconOnly: true
            text: Language.text("Telefona gönder")
            glyph: "document-share"
            onClicked: row.shareRequested()
        }

        ToolButton {
            id: remove
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 29
            height: 29
            text: Language.text("Kaldır")
            glyph: "edit-delete"
            iconOnly: true
            onClicked: row.removed()
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Text {
            Layout.fillWidth: true
            text: pane.currentTab === 1 ? Language.text("Kayıtlı parçalar") : Language.text("Dosya rafı")
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            color: "#f5f5f7"
            font { family: pane.typeface; pixelSize: Look.type(15); weight: Font.DemiBold }
        }
        PanelButton {
            visible: pane.panel?.mode === "clipboardSettings"
            iconOnly: true; symbol: "back"; text: Language.text("Pano geçmişi")
            Layout.preferredWidth: 30; Layout.preferredHeight: 28
            onClicked: pane.panel.toggle("clipboard", true)
        }
        PanelButton {
            objectName: "shotPreview"
            visible: !!pane.panel?.shots && !pane.panel.shots.blocked
            iconOnly: true; symbol: "camera"; text: Language.text("Ekran görüntüsü araçları")
            Layout.preferredWidth: 30; Layout.preferredHeight: 28
            onClicked: shotMenu.popup()
        }
        PanelButton {
            objectName: "shelfTemporary"
            visible: !!pane.panel && pane.tools?.stashAvailable === true && !pane.panel.safeMode
            iconOnly: true; symbol: "timer"; text: Language.text("Geçici raf")
            hasIndicator: (pane.tools?.stashEntries?.length ?? 0) > 0
            Layout.preferredWidth: 30; Layout.preferredHeight: 28
            onClicked: pane.panel.toggle("stash", true)
        }
        PanelButton {
            objectName: "openDesktopOrganizer"
            visible: !!pane.panel && !!pane.tools && !pane.panel.safeMode && !pane.panel.presentationMode
                && pane.tools.clipboardPrivate === false && pane.tools.presentationMode === false
            iconOnly: true; symbol: "grid"; text: Language.text("Masa grupları")
            Layout.preferredWidth: 30; Layout.preferredHeight: 28
            onClicked: pane.panel.toggle("organizer", true)
        }
        PanelButton {
            objectName: "openFileSuggestions"
            visible: !!pane.panel && !pane.panel.fileSuggestionsBlocked
            iconOnly: true; symbol: "folder"; text: Language.text("Yeni dosya önerileri")
            hasIndicator: (pane.panel.fileSuggestionRows?.length ?? 0) > 0
            Layout.preferredWidth: 30; Layout.preferredHeight: 28
            onClicked: pane.panel.toggle("fileSuggestions", true)
        }
        PanelButton {
            objectName: "openMiniExplorer"
            visible: !!pane.panel && pane.panel.miniExplorerAvailable
            iconOnly: true; symbol: "search"; text: Language.text("Mini dosya gezgini")
            Layout.preferredWidth: 30; Layout.preferredHeight: 28
            onClicked: pane.panel.toggle("miniExplorer", true)
        }
        PanelButton {
            objectName: "shelfSnippets"
            iconOnly: pane.width < 375
            symbol: pane.width < 375 ? (pane.currentTab === 1 ? "folder" : "clipboard") : ""
            Layout.preferredWidth: pane.width < 375 ? 28 : implicitWidth
            Layout.preferredHeight: 28
            fontSize: 11
            text: pane.currentTab === 1 ? Language.text("Dosya rafı") : Language.text("Kayıtlı parçalar")
            onClicked: {
                if (pane.compactEmptyShelf) pane.panel.toggle("clipboardSettings", true)
                else pane.currentTab = pane.currentTab === 1 ? 0 : 1
            }
        }
        PanelButton {
            objectName: "compactShelfPhone"
            visible: pane.compactEmptyShelf && pane.tools?.phoneAvailable === true
            iconOnly: true; symbol: "phone"; text: Language.text("Bağlı telefonlar")
            Layout.preferredWidth: 28; Layout.preferredHeight: 28
            onClicked: pane.panel.openStudio(3)
        }
        PanelButton {
            objectName: "shelfFileAdd"
            visible: pane.shelfPickerAllowed
            enabled: visible && !pane.activeShelfPicker
            iconOnly: pane.width < 375
            Layout.preferredWidth: pane.width < 375 ? 28 : implicitWidth
            Layout.preferredHeight: 28
            fontSize: 11
            text: Language.text("Dosya ekle")
            symbol: "plus"
            iconSize: 12
            selected: true
            onClicked: pane.openShelfPicker()
        }
    }

    StackLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        currentIndex: pane.currentTab

        ColumnLayout {
            spacing: 7

            RowLayout {
                Layout.fillWidth: true
                visible: !pane.tools?.presentationMode && !pane.compactEmptyShelf
                ToolButton {
                    text: Language.text("Genel raf")
                    onClicked: pane.useProjectShelf = false
                }
                ToolButton {
                    objectName: "projectShelfTab"
                    text: pane.useProjectShelf ? Language.text("Proje rafı açık") : Language.text("Proje rafı")
                    enabled: !!pane.projectShelfPath
                    onClicked: pane.useProjectShelf = true
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: !!pane.activeShelfPath && !pane.tools?.presentationMode
                PanelComboBox {
                    id: shelfKind
                    model: [Language.text("Bağlantı"), Language.text("Not"), Language.text("Komut metni")]
                }
                PanelTextField {
                    id: shelfValue
                    Layout.fillWidth: true
                    placeholderText: shelfKind.currentIndex === 2 ? Language.text("Yalnızca kopyalanır; çalıştırılmaz") : Language.text("Proje rafına ekle")
                    onAccepted: if (shelfAdd.enabled) shelfAdd.clicked()
                }
                ToolButton {
                    id: shelfAdd
                    text: Language.text("Ekle")
                    enabled: !!pane.tools && !pane.tools.presentationMode && !!pane.activeShelfPath && !!shelfValue.text.trim()
                    onClicked: {
                        if (pane.tools.addProjectShelfItem(pane.activeShelfPath, ["link", "note", "command"][shelfKind.currentIndex], shelfValue.text))
                            shelfValue.clear()
                    }
                }
            }
            Rectangle {
                visible: !pane.tools?.presentationMode
                Layout.fillWidth: true
                Layout.preferredHeight: 78
                color: "transparent"
                DashedBox { anchors.fill: parent; lit: shelfDrop.containsDrag }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: Look.gap
                    anchors.leftMargin: 18
                    spacing: 16
                    SymbolIcon { Layout.preferredWidth: 28; Layout.preferredHeight: 28; name: "download"; ink: shelfDrop.containsDrag ? "#32ade6" : Look.quiet }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 5
                        ToolText {
                            Layout.fillWidth: true
                            text: Language.text("Dosyaları buraya bırak")
                            font.weight: Font.DemiBold
                        }
                        ToolText {
                            Layout.fillWidth: true
                            text: Language.text("Dosya ve klasörleri konumlarıyla sakla.")
                            color: pane.muted
                            font.pixelSize: Look.captionSize
                        }
                    }
                }

                DropArea {
                    id: shelfDrop
                    anchors.fill: parent
                    enabled: pane.currentTab === 0 && !!pane.tools && !pane.tools.presentationMode
                    onEntered: drag => { drag.accepted = drag.hasUrls }
                    onDropped: drop => {
                        const count = !drop.hasUrls || !pane.tools || pane.tools.presentationMode ? 0
                            : pane.activeShelfPath ? pane.tools.addProjectShelfFiles(pane.activeShelfPath, drop.urls)
                                                  : pane.tools.addShelfFiles(drop.urls)
                        if (count > 0)
                            drop.accept(Qt.CopyAction)
                    }
                }
            }

            PanelTextField {
                id: shelfSearch
                objectName: "projectShelfSearch"
                visible: !!pane.activeShelfPath && !pane.tools?.presentationMode
                enabled: visible
                Layout.fillWidth: true
                Layout.preferredHeight: 31
                maximumLength: 120
                placeholderText: Language.text("Proje rafında ara")
                Accessible.name: placeholderText
            }

            Item {
                visible: !pane.compactEmptyShelf
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: shelfList
                    objectName: "projectShelfEntries"
                    anchors.fill: parent
                    clip: true
                    spacing: 5
                    model: {
                        const revision = pane.shelfRevision
                        if (!pane.tools || pane.tools.presentationMode) return []
                        if (!pane.activeShelfPath) return pane.tools.shelfEntries
                        const entries = pane.tools.projectShelf(pane.activeShelfPath)
                        const query = shelfSearch.text.trim().toLocaleLowerCase()
                        return query ? Array.from(entries).filter(row =>
                            [row.name, row.path].some(value => String(value ?? "").toLocaleLowerCase().includes(query))) : entries
                    }
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    delegate: ToolRow {
                        id: shelfRow
                        required property var modelData

                        width: shelfList.width - (shelfList.contentHeight > shelfList.height ? 10 : 0)
                        title: modelData.name
                        subtitle: modelData.kind === "command" ? Language.text("Komut metni · Kopyala")
                                  : modelData.kind === "note" ? Language.text("Not · Kopyala")
                                  : modelData.exists ? modelData.path : Language.text("Konum bulunamadı · ") + modelData.path
                        available: modelData.exists
                        glyph: modelData.directory ? "folder" : "document-open"
                        removeText: Language.text("Raftan kaldır")
                        shareable: !pane.activeShelfPath && pane.tools.shareAvailable && available && !modelData.directory
                        onShareRequested: pane.tools.shareShelfFile(modelData.url)
                        onActivated: pane.activeShelfPath ? pane.tools.useProjectShelfItem(pane.activeShelfPath, modelData.id) : pane.tools.openLocalFile(modelData.url)
                        onRemoved: pane.activeShelfPath ? pane.tools.removeProjectShelfItem(pane.activeShelfPath, modelData.id) : pane.tools.removeShelfEntry(modelData.url)

                        Drag.active: fileDrag.active
                        Drag.dragType: Drag.Automatic
                        Drag.supportedActions: Qt.CopyAction
                        Drag.mimeData: ({ "text/uri-list": String(modelData.url) + "\r\n" })

                        DragHandler {
                            id: fileDrag
                            parent: shelfRow.actionArea
                            enabled: shelfRow.available && !pane.activeShelfPath
                            target: null
                        }
                    }
                }
                EmptyState {
                    anchors.centerIn: parent
                    visible: shelfList.count === 0
                    symbol: "folder"
                    title: pane.tools?.presentationMode ? Language.text("Sunum modunda raf gizli.")
                        : shelfSearch.text.trim() ? Language.text("Eşleşen sonuç yok.") : Language.text("Raf boş.")
                }
            }

            ToolButton {
                Layout.alignment: Qt.AlignRight
                visible: !!pane.tools && pane.tools.phoneAvailable && !pane.compactEmptyShelf
                glyph: "kdeconnect"
                text: Language.text("Bağlı telefonlar")
                onClicked: pane.panel.openStudio(3)
            }
        }

        ColumnLayout {
            spacing: 7

            RowLayout {
                Layout.fillWidth: true
                ToolText {
                    Layout.fillWidth: true
                    text: Language.text("Pano geçmişi")
                    font.weight: Font.DemiBold
                }
                PanelSwitch {
                    Accessible.name: Language.text("Pano geçmişi")
                    checked: !!pane.tools && pane.tools.clipboardEnabled
                    enabled: !!pane.tools && !pane.tools.clipboardPrivate && !pane.tools.presentationMode
                    onToggled: pane.tools.setClipboardEnabled(checked)
                }
            }

            ToolText {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: pane.muted
                font.pixelSize: Look.captionSize
                text: pane.tools && pane.tools.wayland
                    ? Language.text("Geçmiş bu oturumda tutulur. Wayland’da pano erişimi pencere odağına bağlıdır. Gerekirse panoyu elle oku.")
                    : Language.text("Metinler, bağlantılar ve görseller bu oturumda tutulur.")
            }

            RowLayout {
                Layout.fillWidth: true
                ToolText { Layout.fillWidth: true; text: Language.text("Özel pano") }
                PanelSwitch {
                    Accessible.name: Language.text("Özel pano")
                    checked: pane.tools?.clipboardPrivate ?? false
                    onToggled: pane.tools?.setClipboardPrivate(checked)
                }
            }
            RowLayout {
                Layout.fillWidth: true
                ToolText { Layout.fillWidth: true; text: Language.text("Sunum modu") }
                PanelSwitch {
                    Accessible.name: Language.text("Sunum modu")
                    checked: pane.tools?.presentationMode ?? false
                    onToggled: pane.tools?.setPresentationMode(checked)
                }
            }
            ToolText {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                visible: !!pane.tools && (pane.tools.clipboardPrivate || pane.tools.presentationMode)
                text: Language.text("Prisma geçmişi temizlendi ve yeni kopyalar kaydedilmiyor. Sistem panosu değişmez.")
            }
            RowLayout {
                Layout.fillWidth: true
                visible: !pane.tools?.presentationMode
                ToolText { Layout.fillWidth: true; text: Language.text("Geçmiş süresi (dk)") }
                SpinBox {
                    from: 1
                    to: 1440
                    value: pane.tools?.clipboardRetentionMinutes ?? 15
                    editable: true
                    onValueModified: pane.tools?.setClipboardRetentionMinutes(value)
                }
            }
            PanelComboBox {
                Layout.fillWidth: true
                visible: !pane.tools?.presentationMode
                model: [Language.text("Tümü"), Language.text("Bağlantılar"), Language.text("Görseller"), Language.text("Metinler"),
                    Language.text("Kaydedilen parçalar"), Language.text("Dosya"), Language.text("Renk"), Language.text("Sabit")]
                onActivated: pane.filterIndex = currentIndex
            }
            RowLayout {
                visible: pane.filterIndex === 4 && !pane.tools?.presentationMode
                PanelTextField { id: snippet; Layout.fillWidth: true; placeholderText: Language.text("Yeniden kullanmak için metin gir") }
                ToolButton { text: Language.text("Ekle"); onClicked: if (pane.tools.saveSnippet(snippet.text)) snippet.clear() }
            }
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: clipboardList
                    anchors.fill: parent
                    clip: true
                    spacing: 5
                    model: pane.tools?.presentationMode ? [] : pane.filterIndex === 4 ? (pane.tools?.snippets ?? []) : (pane.tools?.clipboardEntries ?? []).filter(e => !pane.filterIndex || (pane.filterIndex === 3 ? ["text","code"].includes(e.kind)
                        : pane.filterIndex === 7 ? e.kept === true : e.kind === ["", "link", "image", "text", "", "path", "color"][pane.filterIndex]))
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    delegate: ToolRow {
                        required property var modelData

                        width: clipboardList.width - (clipboardList.contentHeight > clipboardList.height ? 10 : 0)
                        title: modelData.title
                        subtitle: Language.text(({image: "Görsel", link: "Bağlantı", path: "Dosya", color: "Renk", code: "Kod"})[modelData.kind] ?? "Metin")
                        preview: modelData.thumbnail ?? ""
                        glyph: modelData.kind === "link" ? "insert-link" : "edit-paste"
                        removeText: Language.text("Geçmişten kaldır")
                        onActivated: modelData.kind === "snippet" ? pane.tools.copySnippet(modelData.id) : pane.tools.restoreClipboard(modelData.id)
                        onRemoved: modelData.kind === "snippet" ? pane.tools.removeSnippet(modelData.id) : pane.tools.removeClipboardEntry(modelData.id)
                    }
                }
                EmptyState {
                    anchors.centerIn: parent
                    visible: clipboardList.count === 0
                    symbol: "history"
                    title: pane.tools && pane.tools.clipboardEnabled ? Language.text("Pano geçmişi boş.") : Language.text("Geçmiş kapalı.")
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                ToolButton {
                    enabled: !!pane.tools && pane.tools.clipboardEnabled && !pane.tools.clipboardPrivate && !pane.tools.presentationMode
                    glyph: "edit-paste"
                    text: Language.text("Panoyu oku")
                    onClicked: pane.tools.collectClipboard()
                }
                ToolButton {
                    enabled: clipboardList.count > 0
                    glyph: "edit-clear-history"
                    text: Language.text("Geçmişi temizle")
                    onClicked: pane.tools.clearClipboard()
                }
            }
        }

        ColumnLayout {
            spacing: 7

            ToolText {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: pane.muted
                text: !pane.tools || !pane.tools.captureAvailable
                    ? Language.text("Bir görüntü seçerek önizle ve düzenle.")
                    : Language.text("Görüntüler Resimler dizinindeki Prizma klasörüne kaydedilir.")
            }

            ToolButton {
                Layout.fillWidth: true
                objectName: "shotPreviewPicker"
                visible: !!pane.panel?.shots
                enabled: visible && !pane.panel.shots.blocked
                glyph: "document-open"
                text: Language.text("Görüntü seç ve önizle")
                onClicked: imagePicker.open()
            }

            ToolButton {
                Layout.fillWidth: true
                visible: !!pane.tools && pane.tools.captureAvailable
                Layout.preferredHeight: 41
                enabled: !!pane.tools && pane.tools.captureAvailable && !pane.tools.captureBusy && pane.tools.stashAvailable
                glyph: "camera-photo"
                text: Language.text("Tüm ekranların görüntüsünü al")
                onClicked: {
                    pane.tools.captureScreenshot(false)
                    pane.hideRequested()
                }
            }
            ToolButton {
                Layout.fillWidth: true
                Layout.preferredHeight: 41
                enabled: !!pane.tools && pane.tools.captureAvailable && !pane.tools.captureBusy && pane.tools.stashAvailable
                glyph: "edit-select"
                text: Language.text("Alan seç ve görüntüyü al")
                onClicked: {
                    pane.tools.captureScreenshot(true)
                    pane.hideRequested()
                }
            }
            ToolButton {
                Layout.fillWidth: true
                Layout.preferredHeight: 41
                enabled: !!pane.tools && pane.tools.captureAvailable && pane.tools.wayland && !pane.tools.captureBusy && pane.tools.stashAvailable
                glyph: "media-record"
                text: Language.text("Alan seç ve ekranı kaydet")
                onClicked: {
                    pane.tools.recordRegion()
                    pane.hideRequested()
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Repeater {
                    model: 5
                    ToolButton {
                        required property int index
                        readonly property var entry: quick.apps[index]
                        Layout.fillWidth: true
                        iconOnly: true
                        text: entry?.name ?? Language.text("Uygulama ekle")
                        appIcon: !!entry
                        glyph: entry?.icon ?? "list-add"
                        onClicked: if (entry) pane.panel.launch(entry.id); else pane.editingSlot = index
                        onPressAndHold: pane.editingSlot = index
                    }
                }
            }
            PanelComboBox {
                Layout.fillWidth: true
                visible: pane.editingSlot >= 0
                model: visible && typeof desktop.allApps === "function" ? [{name:Language.text("Kısayolu kaldır")}, ...desktop.allApps()] : []
                textRole: "name"; displayText: Language.text("Kısayol için uygulama seç")
                onActivated: index => {
                    const slots = Array.from(quick.apps)
                    slots[pane.editingSlot] = index ? model[index] : null
                    quick.apps = slots
                    pane.editingSlot = -1
                }
            }
            ToolButton {
                Layout.fillWidth: true
                visible: typeof desktop.allApps === "function" && desktop.allApps().some(app => app.id === "com.obsproject.Studio.desktop")
                glyph: "camera-video"
                text: Language.text("OBS yayın ve kayıt denetimleri")
                onClicked: pane.panel.openStudio(2)
            }
            Item { Layout.fillHeight: true }
            ToolButton {
                Layout.alignment: Qt.AlignRight
                visible: !!pane.tools && pane.tools.stashAvailable && pane.tools.latestCapture.toString() !== ""
                text: Language.text("Son ekran görüntüsünü aç")
                glyph: "document-open"
                onClicked: if (pane.panel?.shots) pane.panel.shots.preview(pane.tools.latestCapture); else pane.tools.openLocalFile(pane.tools.latestCapture)
            }
        }
    }

    ToolText {
        Layout.fillWidth: true
        visible: text !== ""
        color: pane.muted
        font.pixelSize: Look.captionSize
        text: pane.tools ? pane.tools.status : ""
    }
}
