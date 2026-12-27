pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    readonly property var source: panel.notes
    readonly property var entries: Array.from(source?.entries ?? [])
    property string editing: ""
    spacing: Look.gap

    function focusSearch() { draft.forceActiveFocus() }
    function check(worked) { if (!worked) panel.report(Language.text("Not kaydedilemedi.")) }
    function save() {
        if (!draft.text.trim()) return
        const worked = editing ? source.edit(editing, draft.text) : source.add(draft.text)
        check(worked)
        if (!worked) return
        editing = ""
        draft.clear()
    }
    // What was typed is worth keeping even when the page is closed by a click elsewhere.
    Component.onDestruction: if (draft.text.trim() && source) { if (editing) source.edit(editing, draft.text); else source.add(draft.text) }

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

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.max(64, Math.min(150, draft.implicitHeight + 4))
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

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        ListView {
            id: list
            objectName: "noteList"
            anchors.fill: parent
            clip: true
            spacing: 6
            model: page.entries
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: ItemDelegate {
                id: note
                required property var modelData
                required property int index
                objectName: "note" + index
                width: ListView.view.width - 8
                height: words.implicitHeight + 20
                padding: 0
                hoverEnabled: true
                Accessible.name: modelData.text
                // Unsaved words in the box are stored first, so opening another note never drops them.
                onClicked: {
                    const id = modelData.id, text = modelData.text
                    page.save()
                    page.editing = id
                    draft.text = text
                    draft.cursorPosition = draft.length
                    draft.forceActiveFocus()
                }
                background: PanelCard { radius: Look.corner(10); hovered: note.hovered; lit: page.editing === note.modelData.id; focused: note.activeFocus }
                contentItem: Item {
                    Text {
                        id: words
                        anchors { left: parent.left; right: buttons.left; verticalCenter: parent.verticalCenter; leftMargin: 11; rightMargin: 6 }
                        text: note.modelData.text
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        color: page.panel.ink
                        font { family: page.panel.typeface; pixelSize: Look.bodySize }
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
                                if (page.editing === note.modelData.id) { page.editing = ""; draft.clear() }
                                page.check(page.source.remove(note.modelData.id))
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
            title: Language.text("Henüz not yok.")
        }
    }
    Text {
        Layout.fillWidth: true
        text: Language.text("Enter kaydeder · Shift+Enter alt satıra geçer")
        color: page.panel.muted
        font { family: page.panel.typeface; pixelSize: Look.type(10) }
    }
}
