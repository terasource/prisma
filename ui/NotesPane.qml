pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "NotesSearch.js" as NoteSearch
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    objectName: "notesPane"
    readonly property var source: panel.notes
    readonly property var entries: Array.from(source?.entries ?? [])
    readonly property bool supportsTags: typeof source?.addTagged === "function" && typeof source?.editTagged === "function"
    readonly property var tags: NoteSearch.allTags(entries)
    property string selectedTag: ""
    readonly property var filtered: NoteSearch.filter(entries, query.text, selectedTag)
    property string editing: ""
    onTagsChanged: if (selectedTag && !tags.some(tag => NoteSearch.fold(tag) === NoteSearch.fold(selectedTag))) selectedTag = ""
    spacing: Look.gap

    function focusSearch() { draft.forceActiveFocus() }
    function check(worked) { if (!worked) panel.report(Language.text("Not kaydedilemedi.")) }
    function selectTag(tag) {
        if (!tag) { selectedTag = ""; return true }
        const found = tags.find(value => NoteSearch.fold(value) === NoteSearch.fold(tag))
        if (!found) return false
        selectedTag = found
        return true
    }
    function resetDraft() {
        editing = ""
        draft.clear()
        tagInput.clear()
    }
    function writeDraft(autosave) {
        if (!draft.text.trim()) return true
        if (!source) return false
        const parsed = supportsTags ? NoteSearch.parseTags(tagInput.text) : []
        if (parsed === null && !autosave) {
            panel.report(Language.text("En çok 8 etiket, her biri en çok 24 karakter olmalı."))
            return false
        }
        // If an unfinished tag is invalid while closing, keep the note text via
        // the legacy method rather than losing a draft or overwriting old tags.
        if (supportsTags && parsed !== null)
            return editing ? source.editTagged(editing, draft.text, parsed) : source.addTagged(draft.text, parsed)
        return editing ? source.edit(editing, draft.text) : source.add(draft.text)
    }
    function save() {
        if (!draft.text.trim()) return true
        if (supportsTags && NoteSearch.parseTags(tagInput.text) === null) {
            panel.report(Language.text("En çok 8 etiket, her biri en çok 24 karakter olmalı."))
            return false
        }
        const worked = writeDraft(false)
        check(worked)
        if (!worked) return false
        resetDraft()
        return true
    }
    // What was typed is worth keeping even when the page is closed by a click elsewhere.
    Component.onDestruction: if (draft.text.trim() && source) writeDraft(true)
    Shortcut { sequences: [StandardKey.Find]; enabled: page.visible; onActivated: query.forceActiveFocus() }

    SectionHeading {
        panel: page.panel
        title: Language.text("Notlar")
        Layout.fillWidth: true
        PanelButton {
            objectName: "noteRestore"
            visible: page.source?.canRestore === true
            Layout.preferredHeight: 27
            text: Language.text("Silineni geri al")
            accent: page.panel.accent
            onClicked: page.check(page.source.restore())
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Look.unit
        PanelTextField {
            id: query
            objectName: "noteQuery"
            Layout.fillWidth: true
            Layout.minimumWidth: 80
            maximumLength: 120
            placeholderText: Language.text("Notlarda ara")
            Accessible.name: placeholderText
            Keys.onEscapePressed: clear()
        }
        PanelButton {
            visible: query.text !== ""
            iconOnly: true; symbol: "close"
            text: Language.text("Aramayı temizle")
            Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
            onClicked: { query.clear(); query.forceActiveFocus() }
        }
        PanelComboBox {
            objectName: "noteTagFilter"
            visible: page.tags.length > 0
            Layout.preferredWidth: 132
            model: [Language.text("Tüm etiketler")].concat(page.tags)
            currentIndex: page.selectedTag ? Math.max(0, page.tags.findIndex(tag => NoteSearch.fold(tag) === NoteSearch.fold(page.selectedTag)) + 1) : 0
            Accessible.name: Language.text("Etikete göre filtrele")
            onActivated: index => page.selectTag(index > 0 ? page.tags[index-1] : "")
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(64, Math.min(130, draft.implicitHeight + 4))
        radius: Look.corner(10)
        color: draft.activeFocus ? "#12ffffff" : "#0dffffff"
        border.color: draft.activeFocus ? Qt.alpha(page.panel.accent, 0.8) : "#20ffffff"
        ScrollView {
            anchors.fill: parent
            anchors.rightMargin: 40
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            TextArea {
                persistentSelection: true
                EditorMenu {}
                id: draft
                objectName: "noteDraft"
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                placeholderText: page.editing ? Language.text("Notu düzenle") : Language.text("Aklındakini yaz")
                Accessible.name: placeholderText
                placeholderTextColor: Look.soft
                selectedTextColor: "#ffffff"
                selectByMouse: true
                color: page.panel.ink
                selectionColor: Qt.alpha(page.panel.accent, 0.45)
                font { family: page.panel.typeface; pixelSize: Look.type(13) }
                background: null
                padding: 11
                Keys.onPressed: event => {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                        event.accepted = true
                        page.save()
                    }
                }
            }
        }
        PanelButton {
            objectName: "noteSave"
            anchors { right: parent.right; bottom: parent.bottom; margins: 6 }
            width: 30; height: 30
            iconOnly: true
            iconSize: 14
            symbol: page.editing ? "check" : "plus"
            text: Language.text("Kaydet")
            enabled: draft.text.trim() !== ""
            selected: enabled
            accent: page.panel.accent
            onClicked: page.save()
        }
    }

    RowLayout {
        visible: page.supportsTags || page.editing !== ""
        Layout.fillWidth: true
        spacing: Look.unit
        PanelTextField {
            id: tagInput
            objectName: "noteTags"
            visible: page.supportsTags
            Layout.fillWidth: true
            maximumLength: 220
            placeholderText: Language.text("Etiketler (virgülle ayır)")
            Accessible.name: Language.text("Not etiketleri")
            onAccepted: page.save()
        }
        PanelButton {
            objectName: "noteCancelEdit"
            visible: page.editing !== ""
            iconOnly: true; symbol: "close"
            text: Language.text("Düzenlemeyi iptal et")
            Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
            onClicked: page.resetDraft()
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        ListView {
            id: list
            objectName: "noteList"
            anchors.fill: parent
            clip: true
            spacing: 6
            model: page.filtered
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: ItemDelegate {
                id: note
                required property var modelData
                required property int index
                objectName: "note" + index
                width: ListView.view.width - 8
                height: noteText.implicitHeight + 20
                padding: 0
                hoverEnabled: true
                Accessible.name: modelData.text
                // Unsaved words in the box are stored first, so opening another note never drops them.
                onClicked: {
                    const id = modelData.id, text = modelData.text, tags = NoteSearch.tagsFor(modelData)
                    if (!page.save()) return
                    page.editing = id
                    draft.text = text
                    tagInput.text = tags.join(", ")
                    draft.cursorPosition = draft.length
                    draft.forceActiveFocus()
                }
                background: PanelCard { radius: Look.corner(10); hovered: note.hovered; lit: page.editing === note.modelData.id; focused: note.activeFocus }
                contentItem: Item {
                    Column {
                        id: noteText
                        anchors { left: parent.left; right: buttons.left; verticalCenter: parent.verticalCenter; leftMargin: 11; rightMargin: 6 }
                        spacing: 3
                        Text {
                            id: words
                            width: parent.width
                            text: note.modelData.text
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            maximumLineCount: 4
                            elide: Text.ElideRight
                            color: page.panel.ink
                            font { family: page.panel.typeface; pixelSize: Look.bodySize }
                        }
                        Text {
                            objectName: "noteTagLabel" + note.index
                            width: parent.width
                            readonly property var labels: NoteSearch.tagsFor(note.modelData)
                            visible: labels.length > 0
                            text: labels.map(tag => "#" + tag).join(" · ")
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Look.quiet
                            font { family: page.panel.typeface; pixelSize: Look.captionSize }
                        }
                    }
                    Row {
                        id: buttons
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: 5 }
                        width: 84
                        layoutDirection: Qt.RightToLeft
                        component Action: PanelButton {
                            width: 28; height: 28
                            iconOnly: true
                            iconSize: 13
                            accent: page.panel.accent
                        }
                        Action {
                            objectName: "noteRemove" + note.index
                            visible: note.hovered || activeFocus
                            symbol: "trash"
                            text: Language.text("Sil")
                            onClicked: {
                                const id = note.modelData.id
                                const worked = page.source.remove(id)
                                if (worked && page.editing === id) page.resetDraft()
                                page.check(worked)
                            }
                        }
                        Action {
                            visible: note.hovered || activeFocus
                            symbol: "clipboard"
                            text: Language.text("Kopyala")
                            onClicked: {
                                page.panel.clips?.copy(note.modelData.text)
                                page.panel.flash("clipboard", Language.text("Panoya alındı"), -1, "#a5edc5", 1600)
                            }
                        }
                        Action {
                            objectName: "notePin" + note.index
                            visible: note.hovered || note.modelData.pinned === true || activeFocus
                            glyph: "pin"
                            text: note.modelData.pinned ? Language.text("Sabitlemeyi kaldır") : Language.text("Üste sabitle")
                            selected: note.modelData.pinned === true
                            onClicked: page.check(page.source.pin(note.modelData.id, !note.modelData.pinned))
                        }
                    }
                }
            }
        }
        ListFade { list: list; parent: list; z: 2; anchors.rightMargin: 8 }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: "note"
            title: Language.text(page.entries.length ? "Eşleşen not yok." : "Henüz not yok.")
        }
    }
    Text {
        Layout.fillWidth: true
        text: Language.text("Enter kaydeder · Shift+Enter alt satıra geçer")
        color: page.panel.muted
        font { family: page.panel.typeface; pixelSize: Look.type(10) }
    }
}
