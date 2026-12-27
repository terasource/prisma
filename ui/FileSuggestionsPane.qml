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
    required property var panel
    objectName: "fileSuggestionsPane"
    readonly property bool available: !panel.fileSuggestionsBlocked
    readonly property bool watching: available && panel.fileSuggestions?.active === true
    readonly property var groups: available ? panel.fileSuggestionGroups : []
    readonly property var rows: watching && !panel.fileAutoMode ? panel.fileSuggestionRows : []
    readonly property var automaticItems: available ? panel.fileAutoItems : []
    readonly property bool hasReview: automaticItems.length > 0
    property bool automaticDraft: false
    property bool automaticConfirmed: false
    onChosenFolderChanged: automaticConfirmed = false
    onChosenGroupChanged: automaticConfirmed = false
    onGroupsChanged: automaticConfirmed = false
    onAutomaticDraftChanged: automaticConfirmed = false
    readonly property string problem: available ? ({
        "folder-limit": Language.text("Klasörde çok fazla öğe var; daha küçük bir klasör seç."),
        "watch-unavailable": Language.text("Klasör artık izlenemiyor; yeniden seç ve başlat."),
        "invalid-folder": Language.text("Yerel klasör artık geçerli değil."),
        "invalid-rules": Language.text("Dosya uzantısı kuralı geçersiz.")
    })[panel.fileSuggestions?.status ?? ""] ?? "" : ""
    readonly property string externalSuffix: panel.externalFileRuleSuffix ?? ""
    onExternalSuffixChanged: {
        folderPicker.close()
        clearDraft()
        if (externalSuffix) extensions.text = externalSuffix
    }
    Component.onCompleted: if (externalSuffix) extensions.text = externalSuffix
    property url chosenFolder: ""
    property string chosenGroup: ""
    property string feedback: ""
    spacing: Look.gap

    function clearDraft() {
        automaticDraft = false
        automaticConfirmed = false
        chosenFolder = ""
        chosenGroup = ""
        extensions.clear()
        feedback = ""
    }
    onAvailableChanged: if (!available) {
        folderPicker.close()
        clearDraft()
    }
    onWatchingChanged: if (!watching) clearDraft()

    function acceptFolder(url) {
        if (panel.mode !== "fileSuggestions" || !available || watching || !Organizer.localReference("folder", String(url))) return false
        chosenFolder = url
        feedback = ""
        return true
    }
    function chooseGroup(id) {
        if (panel.mode !== "fileSuggestions" || !available || watching || !groups.some(group => group.id === id)) return false
        chosenGroup = id
        feedback = ""
        return true
    }
    function begin() {
        if (panel.mode !== "fileSuggestions" || !available || watching || !String(chosenFolder) || !chosenGroup) return
        if (panel.startFileSuggestions(chosenFolder, chosenGroup, extensions.text, automaticDraft, automaticConfirmed)) {
            // Once activated, only the backend retains the selection.
            clearDraft()
        } else {
            feedback = Language.text("İzleme başlatılamadı. Yerel klasörü ve kuralı kontrol et.")
        }
    }
    function add(id) {
        feedback = panel.addFileSuggestion(id) ? Language.text("Başvuru eklendi; dosya aynı yerde.")
            : Language.text("Başvuru eklenemedi · dosya, hedef veya kapasite değişti.")
    }
    FolderDialog {
        id: folderPicker
        title: Language.text("İzlenecek yerel klasörü seç")
        onAccepted: pane.acceptFolder(selectedFolder)
    }

    component Words: Text {
        color: Look.ink
        textFormat: Text.PlainText
        font { family: Look.family; pixelSize: Look.bodySize }
        elide: Text.ElideRight
    }
    component Hint: Words { color: Look.quiet; font.pixelSize: Look.captionSize }
    RowLayout {
        Layout.fillWidth: true
        SymbolIcon { name: "folder"; ink: pane.panel.accent; Layout.preferredWidth: 22; Layout.preferredHeight: 22 }
        ColumnLayout {
            Layout.fillWidth: true; spacing: 1
            Words { Layout.fillWidth: true; text: Language.text("Yeni dosya önerileri"); font.pixelSize: Look.headingSize; font.weight: Font.DemiBold }
            Hint { Layout.fillWidth: true; text: Language.text("Yalnızca başvurular · dosyalar taşınmaz") }
        }
        PanelButton {
            objectName: "fileSuggestionsBack"
            iconOnly: true; symbol: pane.externalSuffix ? "close" : "back"; text: Language.text(pane.externalSuffix ? "Vazgeç" : "Masa grupları")
            Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
            onClicked: if (pane.externalSuffix) pane.panel.cancelExternalFileRuleReview(); else pane.panel.toggle("organizer", true)
        }
    }

    Hint {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        text: Language.text("Sadece seçtiğin klasördeki yeni dosya adları izlenir. İçerik okunmaz; alt klasörler izlenmez. İzleme bu oturumla sınırlıdır.")
    }
    Hint {
        objectName: "fileRuleExternalReview"
        Layout.fillWidth: true
        visible: pane.externalSuffix !== ""
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        text: Language.text("Ajan yalnızca .%1 uzantısını önerdi. Klasörü ve grubu kendin seç, ardından Başlat.").arg(pane.externalSuffix)
    }
    Hint {
        Layout.fillWidth: true
        visible: pane.panel.nativeShell
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        text: Language.text("Windows ve macOS üzerinde henüz canlı izleme doğrulanmadı.")
    }

    PanelCard {
        visible: pane.available && !pane.watching && !pane.hasReview
        Layout.fillWidth: true
        Layout.preferredHeight: setup.implicitHeight + 20
        ColumnLayout {
            id: setup
            anchors.fill: parent; anchors.margins: 10
            spacing: Look.unit
            PanelButton {
                objectName: "fileSuggestionChooseFolder"
                Layout.fillWidth: true; Layout.preferredHeight: Look.controlHeight
                symbol: "folder"
                text: String(pane.chosenFolder) ? Language.text("Klasör seçildi · değiştir") : Language.text("İzlenecek klasörü seç")
                onClicked: folderPicker.open()
            }
            PanelTextField {
                objectName: "fileSuggestionFolderReview"
                Layout.fillWidth: true
                visible: !!String(pane.chosenFolder)
                readOnly: true
                text: String(pane.chosenFolder)
                Accessible.name: Language.text("Seçilen klasör")
            }
            PanelComboBox {
                objectName: "fileSuggestionGroup"
                Layout.fillWidth: true
                model: pane.groups
                textRole: "name"; valueRole: "id"
                currentIndex: pane.groups.findIndex(group => group.id === pane.chosenGroup)
                displayText: currentIndex < 0 ? Language.text("Hedef grubu seç") : currentText
                Accessible.name: Language.text("Hedef grubu seç")
                onActivated: index => pane.chooseGroup(pane.groups[index]?.id ?? "")
            }
            PanelTextField {
                id: extensions
                objectName: "fileSuggestionExtensions"
                Layout.fillWidth: true
                placeholderText: Language.text("Uzantılar: pdf, png, jpg")
                Accessible.name: Language.text("Dosya uzantıları")
                maximumLength: 140
                onTextChanged: pane.automaticConfirmed = false
                readOnly: pane.externalSuffix !== ""
                enabled: pane.available && !pane.watching
            }
            Hint {
                visible: pane.groups.length === 0
                Layout.fillWidth: true
                text: Language.text("Önce Masa grupları sayfasından bir grup oluştur.")
            }
            CompactCheckBox {
                objectName: "fileSuggestionAutomatic"
                visible: !pane.externalSuffix
                checked: pane.automaticDraft
                text: Language.text("Otomatik başvuru ekle")
                hint: Language.text("Varsayılan: tek tek öneri")
                onToggled: pane.automaticDraft = checked
            }
            CompactCheckBox {
                objectName: "fileSuggestionAutomaticConfirm"
                visible: pane.automaticDraft && !pane.externalSuffix
                enabled: !!String(pane.chosenFolder) && !!pane.chosenGroup && pane.panel.fileSuggestionExtensions(extensions.text).length > 0
                checked: pane.automaticConfirmed
                text: Language.text("Bu klasör, uzantı ve grubu onaylıyorum")
                hint: Language.text("Dosyalar taşınmaz, silinmez veya kopyalanmaz.")
                onToggled: pane.automaticConfirmed = checked
            }
            PanelButton {
                objectName: "fileSuggestionStart"
                Layout.fillWidth: true; Layout.preferredHeight: Look.controlHeight
                symbol: "play"; text: Language.text(pane.automaticDraft ? "Otomatik eklemeyi başlat" : "İzlemeyi başlat")
                selected: true
                enabled: pane.available && !pane.watching && !!String(pane.chosenFolder)
                    && pane.groups.some(group => group.id === pane.chosenGroup)
                    && pane.panel.fileSuggestionExtensions(extensions.text).length > 0
                    && (!pane.automaticDraft || pane.automaticConfirmed && !pane.externalSuffix)
                    && (!pane.externalSuffix || pane.panel.fileRuleReviewAllowed && extensions.text === pane.externalSuffix)
                onClicked: pane.begin()
            }
        }
    }
    PanelCard {
        visible: pane.watching
        Layout.fillWidth: true
        Layout.preferredHeight: activeLine.implicitHeight + 14
        RowLayout {
            id: activeLine
            anchors.fill: parent; anchors.margins: 7
            Rectangle { Layout.preferredWidth: 8; Layout.preferredHeight: 8; radius: 4; color: "#30d158" }
            ColumnLayout {
                Layout.fillWidth: true; spacing: 1
                Words { Layout.fillWidth: true; text: Language.text(pane.panel.fileAutoMode ? "Otomatik izleniyor" : "İzleniyor") + " · " + (pane.panel.fileSuggestionGroup?.name ?? "") }
                Hint { Layout.fillWidth: true; text: pane.panel.fileAutoMode ? Language.text("%1 otomatik başvuru").arg(pane.automaticItems.length) : Language.text("%1 / 32 öneri").arg(pane.rows.length) }
            }
            PanelButton {
                objectName: "fileSuggestionStop"
                text: Language.text("Durdur"); symbol: "stop"
                Layout.preferredHeight: Look.controlHeight
                onClicked: pane.panel.stopFileSuggestions()
            }
        }
    }
    Hint {
        Layout.fillWidth: true
        visible: pane.watching && pane.rows.length >= 32
        text: Language.text("Öneri sınırı dolu; yeni dosyalar sıraya alınmaz.")
    }
    Hint {
        Layout.fillWidth: true
        visible: !pane.watching && pane.problem !== "" && pane.feedback === ""
        text: pane.problem
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
    }
    Hint {
        Layout.fillWidth: true
        visible: pane.watching && pane.rows.length === 0 && pane.automaticItems.length === 0
        text: Language.text("Henüz yeni eşleşen dosya yok.")
    }
    ListView {
        id: list
        objectName: "fileSuggestionRows"
        Layout.fillWidth: true; Layout.fillHeight: true
        visible: pane.watching && !pane.panel.fileAutoMode
        clip: true; spacing: Look.unit
        model: pane.rows
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: PanelCard {
            id: row
            required property var modelData
            required property int index
            width: list.width - 5; height: 44
            RowLayout {
                anchors.fill: parent; anchors.margins: 6; spacing: 5
                SymbolIcon { name: "folder"; ink: Look.quiet; Layout.preferredWidth: 18; Layout.preferredHeight: 18 }
                ColumnLayout {
                    Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 1
                    Words { Layout.fillWidth: true; text: row.modelData.name ?? "" }
                    Hint { Layout.fillWidth: true; text: row.modelData.label ?? "" }
                }
                PanelButton {
                    objectName: "fileSuggestionAdd-" + row.index
                    text: Language.text("Başvuru ekle"); symbol: "plus"
                    iconOnly: true; Layout.preferredWidth: 30; Layout.preferredHeight: 30
                    onClicked: pane.add(row.modelData.id)
                }
                PanelButton {
                    objectName: "fileSuggestionDismiss-" + row.index
                    text: Language.text("Öneriyi kapat"); symbol: "close"
                    iconOnly: true; Layout.preferredWidth: 30; Layout.preferredHeight: 30
                    onClicked: pane.panel.dismissFileSuggestion(row.modelData.id)
                }
            }
        }
    }
    Hint {
        visible: pane.available && pane.panel.fileAutoMode
        Layout.fillWidth: true
        text: (pane.panel.fileAutoReview?.folder ?? "") + " · " + (pane.panel.fileAutoReview?.extensions ?? []).join(", ")
        elide: Text.ElideMiddle
    }
    Hint {
        objectName: "fileAutoStatus"
        visible: pane.available && pane.panel.fileAutoStatus !== ""
        Layout.fillWidth: true
        wrapMode: Text.WordWrap; elide: Text.ElideNone
        text: Language.text(({capacity:"Grup kapasitesi doldu; otomatik izleme durdu.",
            changed:"Gruplar değişti; otomatik izleme ve geri alma güvenlik için kapatıldı.",
            undone:"Otomatik başvurular geri alındı; dosyalar değişmedi.",
            kept:"Otomatik başvurular saklandı."})[pane.panel.fileAutoStatus] ?? "")
    }
    Hint {
        visible: pane.hasReview
        Layout.fillWidth: true
        text: Language.text("Bu oturumda eklenen %1 başvuru").arg(pane.automaticItems.length)
    }
    ListView {
        objectName: "fileAutoReviewRows"
        visible: pane.hasReview
        Layout.fillWidth: true; Layout.fillHeight: true
        clip: true; spacing: Look.unit
        model: pane.automaticItems
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: Words {
            required property var modelData
            width: ListView.view.width
            text: modelData.label
        }
    }
    RowLayout {
        visible: pane.hasReview
        Layout.fillWidth: true
        PanelButton {
            objectName: "fileAutoUndo"
            Layout.fillWidth: true; symbol: "back"
            text: Language.text("Durdur ve geri al")
            onClicked: pane.panel.finishAutomaticFileReview(true)
        }
        PanelButton {
            objectName: "fileAutoKeep"
            Layout.fillWidth: true; symbol: "check"
            text: Language.text("Durdur ve sakla")
            onClicked: pane.panel.finishAutomaticFileReview(false)
        }
    }
    Hint {
        Layout.fillWidth: true
        visible: pane.feedback !== ""
        text: pane.feedback
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
    }
    Item { visible: !pane.watching && !pane.hasReview || pane.watching && pane.panel.fileAutoMode && !pane.hasReview; Layout.fillHeight: true }
}
