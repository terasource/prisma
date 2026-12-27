pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "."
import "Language.js" as Language

ColumnLayout {
    id: pane
    objectName: "stashPane"
    required property var panel
    required property var tools
    readonly property bool available: !panel.safeMode && tools?.stashAvailable === true
    readonly property var rows: available ? Array.from(tools.stashEntries ?? []) : []
    spacing: Look.gap
    property string feedback: ""
    property string selectedId: ""
    property bool selecting: false
    property var selectedIds: []
    function toggleSelecting() {
        if (!available || !rows.length) return
        clearSelection()
        selecting = !selecting
        selectedIds = []
        feedback = ""
    }
    function toggleSelected(id) {
        if (!available || !selecting || !rows.some(row => row.id === id && row.available)) return
        selectedIds = selectedIds.includes(id) ? selectedIds.filter(key => key !== id)
                      : selectedIds.concat([id]).slice(0, 24)
        feedback = ""
    }
    function selectAll() {
        if (!available || !selecting) return
        const current = rows.filter(row => row.available).map(row => row.id).slice(0, 24)
        selectedIds = current.length === selectedIds.length ? [] : current
        feedback = ""
    }
    function copySelected() {
        if (!available || !selecting || !selectedIds.length) return
        if (tools.copyStashEntries(selectedIds)) {
            feedback = Language.text("%1 dosya panoya alındı").arg(selectedIds.length)
        } else {
            selectedIds = []
            feedback = Language.text("Seçim değişti, yeniden seç")
        }
    }
    property var metadata: ({})
    readonly property bool selectedPdf: metadata.suffix === "PDF"
    readonly property var preview: available && selectedId && tools?.stashPreview?.id === selectedId ? tools.stashPreview : ({})
    function clearSelection() {
        selectedId = ""
        metadata = ({})
        tools?.clearStashPreview?.()
    }
    function selectDetails(id) {
        if (!available || selecting) return
        const selected = tools.stashMetadata?.(id)
        if (!selected?.id) return
        tools.clearStashPreview?.()
        selectedId = id
        metadata = selected
    }
    function formatSize(bytes) {
        const size = Number(bytes)
        if (!Number.isFinite(size) || size < 0) return ""
        if (size < 1024) return String(size) + " B"
        if (size < 1024 * 1024) return Language.locale().toString(size / 1024, "f", 1) + " KB"
        if (size < 1024 * 1024 * 1024) return Language.locale().toString(size / (1024 * 1024), "f", 1) + " MB"
        return Language.locale().toString(size / (1024 * 1024 * 1024), "f", 1) + " GB"
    }
    onAvailableChanged: if (!available) {
        picker.close(); clearSelection(); selecting = false; selectedIds = []; feedback = ""
    }
    onRowsChanged: {
        if (selectedId && !rows.some(row => row.id === selectedId && row.available)) clearSelection()
        if (selectedIds.some(id => !rows.some(row => row.id === id && row.available))) {
            selectedIds = []
            feedback = Language.text("Seçim değişti, yeniden seç")
        }
        if (!rows.length) selecting = false
    }
    Component.onDestruction: tools?.clearStashPreview?.()

    function addFiles(urls) {
        if (!available) return 0
        const count = tools.addStashFiles(urls)
        feedback = count ? "+" + count : Language.text("Geçici rafa eklenmedi")
        return count
    }

    FileDialog {
        id: picker
        title: Language.text("Dosya seç")
        fileMode: FileDialog.OpenFiles
        onAccepted: pane.addFiles(selectedFiles)
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Look.unit
        PanelButton {
            objectName: "stashDetailsBack"
            visible: pane.selectedId !== ""
            symbol: "back"; iconOnly: true; text: Language.text("Geri")
            Layout.preferredWidth: Look.controlHeight
            Layout.preferredHeight: Look.controlHeight
            onClicked: pane.clearSelection()
        }
        Text {
            Layout.fillWidth: true
            text: pane.selectedId ? Language.text("Dosya ayrıntıları")
                  : pane.selecting ? Language.text("Seçilen dosyalar") + " · " + pane.selectedIds.length
                  : Language.text("Geçici raf") + " · " + pane.rows.length + "/24"
            font { family: Look.family; pixelSize: Look.headingSize; weight: Font.DemiBold }
            color: Look.ink
            elide: Text.ElideRight
        }
        PanelButton {
            objectName: "stashSelectMode"
            visible: pane.selectedId === "" && typeof pane.tools?.copyStashEntries === "function"
            enabled: pane.available && pane.rows.length > 0
            iconOnly: true
            symbol: pane.selecting ? "close" : "check"
            selected: pane.selecting
            text: Language.text(pane.selecting ? "Seçimi bitir" : "Birden çok dosya seç")
            tipEnabled: true
            Accessible.checkable: true
            Accessible.checked: pane.selecting
            Layout.preferredWidth: Look.controlHeight
            Layout.preferredHeight: Look.controlHeight
            onClicked: pane.toggleSelecting()
        }
        PanelButton {
            objectName: "stashSelectAll"
            visible: pane.selecting
            enabled: pane.available && pane.rows.some(row => row.available)
            iconOnly: true; symbol: "grid"
            text: Language.text("Tümünü seç veya bırak")
            tipEnabled: true
            Layout.preferredWidth: Look.controlHeight
            Layout.preferredHeight: Look.controlHeight
            onClicked: pane.selectAll()
        }
        PanelButton {
            visible: pane.selectedId === "" && !pane.selecting
            iconOnly: true; symbol: "folder"
            text: Language.text("Dosya rafı")
            tipEnabled: true
            Layout.preferredWidth: Look.controlHeight
            Layout.preferredHeight: Look.controlHeight
            onClicked: pane.panel.toggle("tools", true)
        }
        PanelButton {
            objectName: "stashClear"
            visible: pane.selectedId === "" && !pane.selecting
            iconOnly: true; symbol: "trash"
            text: Language.text("Geçici rafı temizle")
            tipEnabled: true
            enabled: pane.available && pane.rows.length > 0
            Layout.preferredWidth: Look.controlHeight
            Layout.preferredHeight: Look.controlHeight
            onClicked: { pane.tools.clearStash(); pane.feedback = "" }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 58
        visible: pane.available && pane.selectedId === "" && !pane.selecting
        radius: Look.cardRadius
        color: drop.containsDrag ? Qt.tint(Look.card, Qt.alpha(pane.panel.accent, 0.20)) : Look.card
        border.width: 1
        border.color: drop.containsDrag ? pane.panel.accent : Look.hairline
        RowLayout {
            anchors.fill: parent
            anchors.margins: Look.gap
            spacing: Look.gap
            SymbolIcon { name: "download"; ink: pane.panel.accent; Layout.preferredHeight: 20; Layout.preferredWidth: 20 }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Look.unit
                Text {
                    Layout.fillWidth: true
                    text: Language.text("Dosyaları adaya sürükle veya seç")
                    font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium }
                    color: Look.ink
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: pane.feedback || Language.text("Dosyalar taşınmaz · 10 dakika")
                    font { family: Look.family; pixelSize: Look.captionSize }
                    color: Look.quiet
                    elide: Text.ElideRight
                }
            }
            PanelButton {
                objectName: "stashChoose"
                iconOnly: true; symbol: "plus"; text: Language.text("Dosya seç")
                tipEnabled: true
                Layout.preferredWidth: Look.controlHeight
                Layout.preferredHeight: Look.controlHeight
                onClicked: picker.open()
            }
        }
        DropArea {
            id: drop
            anchors.fill: parent
            enabled: pane.available && !pane.selecting
            onEntered: drag => { drag.accepted = drag.hasUrls && (drag.supportedActions & Qt.CopyAction) !== 0 && Array.from(drag.urls).some(url => String(url).startsWith("file:///")) }
            onDropped: event => { if (event.hasUrls && (event.supportedActions & Qt.CopyAction) && pane.addFiles(event.urls)) event.accept(Qt.CopyAction) }
        }
    }

    ListView {
        id: list
        objectName: "stashList"
        visible: pane.selectedId === ""
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 80
        clip: true
        spacing: Look.unit
        model: pane.rows
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            objectName: "stashRow" + index
            width: ListView.view.width - (list.contentHeight > list.height ? 8 : 0)
            height: 48
            radius: Look.cardRadius
            color: pane.selecting && pane.selectedIds.includes(modelData.id) ? Qt.tint(Look.card, Qt.alpha(pane.panel.accent, 0.16)) : Look.card
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Look.gap; anchors.rightMargin: Look.unit
                spacing: Look.unit
                PanelButton {
                    id: grab
                    objectName: "stashCopy" + row.index
                    property string dragUri: ""
                    Layout.fillWidth: true
                    Layout.minimumWidth: 32
                    Layout.preferredHeight: 44
                    plain: true
                    enabled: pane.available && row.modelData.available
                    text: row.modelData.name
                    Accessible.name: text + " · " + Language.text(pane.selecting ? "Birden çok dosya seç" : "Sürükle veya panoya kopyala")
                    Accessible.checkable: pane.selecting
                    Accessible.checked: pane.selecting && pane.selectedIds.includes(row.modelData.id)
                    contentItem: RowLayout {
                        spacing: Look.gap
                        Rectangle {
                            visible: pane.selecting
                            radius: 5
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                            color: pane.selectedIds.includes(row.modelData.id) ? pane.panel.accent : Look.card
                            border.width: 1
                            border.color: pane.selectedIds.includes(row.modelData.id) ? pane.panel.accent : Look.hairline
                            SymbolIcon {
                                anchors.centerIn: parent
                                width: 15; height: 15; name: "check"
                                visible: pane.selectedIds.includes(row.modelData.id)
                                ink: Look.foregroundFor(pane.panel.accent)
                            }
                        }
                        SymbolIcon { visible: !pane.selecting; name: "folder"; ink: pane.panel.accent; Layout.preferredWidth: 19; Layout.preferredHeight: 19 }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true; text: row.modelData.name
                                textFormat: Text.PlainText; elide: Text.ElideRight
                                font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
                                color: Look.ink
                            }
                            Text {
                                Layout.fillWidth: true
                                text: row.modelData.available ? (pane.selecting ? Language.text(pane.selectedIds.includes(row.modelData.id) ? "Seçildi" : "Seçmek için tıkla") : row.modelData.kept ? Language.text("Oturum sonuna kadar tut") : Language.text("Sürükle veya panoya kopyala")) : Language.text("Dosya artık erişilemiyor")
                                font { family: Look.family; pixelSize: Look.captionSize }
                                color: Look.quiet; elide: Text.ElideRight
                            }
                        }
                    }
                    onClicked: {
                        if (pane.selecting) pane.toggleSelected(row.modelData.id)
                        else if (pane.tools.copyStashEntry(row.modelData.id)) pane.feedback = Language.text("Panoya alındı")
                    }
                    Drag.active: carry.active && dragUri !== "" && pane.available && !pane.selecting
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction
                    Drag.mimeData: ({ "text/uri-list": dragUri + "\r\n" })
                    Drag.hotSpot: Qt.point(20, 20)
                    DragHandler {
                        id: carry
                        target: null
                        enabled: grab.enabled && !pane.selecting
                        onActiveChanged: grab.dragUri = active && pane.available ? pane.tools.stashDragUri(row.modelData.id) : ""
                    }
                }
                PanelButton {
                    objectName: "stashDetails" + row.index
                    visible: !pane.selecting
                    enabled: grab.enabled && typeof pane.tools.stashMetadata === "function"
                    iconOnly: true; symbol: "search"; text: Language.text("Dosya ayrıntıları")
                    tipEnabled: true
                    Layout.preferredHeight: Look.controlHeight
                    Layout.preferredWidth: Look.controlHeight
                    onClicked: pane.selectDetails(row.modelData.id)
                }
                PanelButton {
                    objectName: "stashKeep" + row.index
                    visible: !pane.selecting
                    enabled: pane.available
                    iconOnly: true; symbol: "pin"; selected: row.modelData.kept
                    text: Language.text(row.modelData.kept ? "10 dakika sonra bırak" : "Oturum sonuna kadar tut")
                    tipEnabled: true
                    Accessible.checkable: true
                    Accessible.checked: row.modelData.kept
                    Layout.preferredHeight: Look.controlHeight
                    Layout.preferredWidth: Look.controlHeight
                    onClicked: pane.tools.keepStashEntry(row.modelData.id, !row.modelData.kept)
                }
                PanelButton {
                    objectName: "stashRemove" + row.index
                    visible: !pane.selecting
                    enabled: pane.available
                    iconOnly: true; symbol: "close"; text: Language.text("Kaldır")
                    tipEnabled: true
                    Layout.preferredHeight: Look.controlHeight
                    Layout.preferredWidth: Look.controlHeight
                    onClicked: pane.tools.removeStashEntry(row.modelData.id)
                }
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: "folder"
            title: Language.text(pane.available ? "Geçici raf boş" : "Geçici raf özel modda kapalı")
        }
    }
    RowLayout {
        visible: pane.available && pane.selecting
        Layout.fillWidth: true
        spacing: Look.unit
        Text {
            objectName: "stashSelectionFeedback"
            Layout.fillWidth: true
            text: pane.feedback || Language.text("%1 dosya seçildi").arg(pane.selectedIds.length)
            color: Look.quiet
            elide: Text.ElideRight
            font { family: Look.family; pixelSize: Look.captionSize }
        }
        PanelButton {
            objectName: "stashCopySelected"
            Layout.preferredHeight: 32
            text: Language.text("Seçilenleri kopyala")
            symbol: "clipboard"
            selected: enabled
            enabled: pane.available && pane.selectedIds.length > 0
            onClicked: pane.copySelected()
        }
    }

    ColumnLayout {
        id: detail
        objectName: "stashDetailPane"
        visible: pane.available && pane.selectedId !== ""
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Look.unit
        Flickable {
            id: detailsScroll
            objectName: "stashDetailsScroll"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            clip: true
            contentWidth: width
            contentHeight: detailsContent.height
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            ColumnLayout {
                id: detailsContent
                width: Math.max(0, detailsScroll.width - (detailsScroll.contentHeight > detailsScroll.height ? 6 : 0))
                height: Math.max(implicitHeight, detailsScroll.height)
                spacing: Look.unit
                Text {
                    objectName: "stashMetadataName"
                    Layout.fillWidth: true
                    text: pane.metadata.name ?? ""
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                    color: Look.ink
                    font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
                }
                Text {
                    objectName: "stashMetadataSize"
                    Layout.fillWidth: true
                    text: [pane.metadata.suffix || Language.text("Dosya"), pane.formatSize(pane.metadata.bytes),
                           pane.preview.kind === "pdf" && pane.preview.pageCount ? Language.text("İlk sayfa / %1").arg(pane.preview.pageCount)
                               : pane.preview.originalWidth && pane.preview.originalHeight ? pane.preview.originalWidth + "×" + pane.preview.originalHeight : ""].filter(Boolean).join(" · ")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Look.quiet
                    font { family: Look.family; pixelSize: Look.captionSize }
                }
                Text {
                    Layout.fillWidth: true
                    visible: Number(pane.metadata.modified) > 0
                    text: Language.text("Değiştirildi: %1").arg(Language.locale().toString(new Date(pane.metadata.modified), "d MMM yyyy · hh:mm"))
                    color: Look.quiet
                    font { family: Look.family; pixelSize: Look.captionSize }
                    elide: Text.ElideRight
                }
                PanelCard {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 44
                    Layout.preferredHeight: pane.preview.state === "ready" ? 160 : 65
                    clip: true
                    Image {
                        objectName: "stashPreviewImage"
                        anchors.fill: parent
                        anchors.margins: Look.unit
                        visible: pane.preview.state === "ready"
                        source: visible ? pane.preview.image ?? "" : ""
                        cache: false
                        sourceSize: Qt.size(320, 200)
                        fillMode: Image.PreserveAspectFit
                        Accessible.name: Language.text(pane.selectedPdf ? "İlk sayfayı önizle" : "Görsel önizleme")
                    }
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 2 * Look.gap
                        visible: pane.preview.state !== "ready"
                        text: pane.preview.state === "loading" ? Language.text("Önizleme hazırlanıyor…")
                              : pane.preview.state === "protected" ? Language.text("Şifreli PDF önizlenmez")
                              : pane.preview.state === "unsupported" ? Language.text(pane.selectedPdf ? "Bu PDF önizlenemiyor" : "Bu görsel önizlenemiyor")
                              : pane.preview.state === "changed" ? Language.text("Dosya değişti · ayrıntıları yeniden aç")
                              : pane.preview.state === "unavailable" ? Language.text("Dosya artık erişilemiyor")
                              : pane.selectedPdf ? Language.text(pane.metadata.pdfAvailable ? "PDF · İlk sayfa · En fazla 4 MB" : "Bu derlemede PDF önizleme yok")
                              : Language.text("PNG/JPEG · En fazla 4 MB")
                        color: Look.quiet
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        font { family: Look.family; pixelSize: Look.captionSize }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            PanelButton {
                objectName: "stashPreviewRequest"
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                text: Language.text(pane.selectedPdf ? "İlk sayfayı önizle" : "Görsel önizleme")
                symbol: "picture"
                enabled: pane.available && pane.metadata.previewEligible === true && !pane.tools?.stashPreviewBusy && pane.preview.state !== "changed"
                onClicked: pane.tools.requestStashPreview(pane.selectedId)
            }
            PanelButton {
                objectName: "stashDetailsCopy"
                Layout.preferredHeight: 30
                text: Language.text("Dosyayı kopyala")
                symbol: "clipboard"
                enabled: pane.available && pane.selectedId !== "" && pane.preview.state !== "changed"
                onClicked: if (pane.tools.copyStashEntry(pane.selectedId)) pane.feedback = Language.text("Panoya alındı")
            }
        }
    }

}
