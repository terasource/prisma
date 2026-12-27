pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import "."
import "Language.js" as Language

// Install on a TextInput or TextEdit. Keep the editor and its selection alive
// while the popup has focus. Build the rows only on the first request.
TapHandler {
    id: handler
    readonly property var field: parent
    readonly property bool attachedMenu: typeof ContextMenu !== "undefined"
    property var menu: null
    acceptedButtons: Qt.RightButton
    enabled: !attachedMenu
    onTapped: point => openMenu(point.position)
    Component.onCompleted: {
        // Qt 6.9 added ContextMenu (including the style's default editing menu).
        if (attachedMenu) {
            // Read first so a deferred style menu cannot replace ours on the first click.
            if (field.ContextMenu.menu) field.ContextMenu.menu = null
            field.ContextMenu.requested.connect(openMenu)
        }
    }
    function openMenu(position) {
        if (!menu) menu = factory.createObject(field, {parent: field})
        menu.popup(position.x, position.y)
    }
    property Component factory: Component {
        PanelMenu {
            id: edit
            objectName: "editorMenu"
            popupType: Popup.Window
            width: Look.type(202)
            readonly property var field: handler.field
            readonly property bool writable: !field.readOnly
            readonly property bool selection: field.selectionEnd > field.selectionStart
            readonly property bool canCopy: selection && (field.echoMode === undefined || field.echoMode === TextInput.Normal)
            readonly property color tint: field.Window.window?.accent ?? Look.quiet
            component Command: PanelMenuItem {
                id: command
                required property string symbol
                property string key: ""
                objectName: "edit-" + symbol
                accent: edit.tint
                contentItem: Row {
                    spacing: Look.gap
                    SymbolIcon {
                        width: 16; height: 16
                        anchors.verticalCenter: parent.verticalCenter
                        name: command.symbol
                        ink: command.enabled ? edit.tint : Look.faint
                    }
                    Text {
                        width: parent.width - 16 - 2 * Look.gap - hint.width
                        anchors.verticalCenter: parent.verticalCenter
                        text: command.text
                        color: command.enabled ? (Look.light ? Look.ink : "#f5f5f7") : Look.faint
                        font { family: Look.family; pixelSize: Look.bodySize }
                    }
                    Text {
                        id: hint
                        anchors.verticalCenter: parent.verticalCenter
                        text: command.key ? (Qt.platform.os === "osx" ? "⌘" : "Ctrl+") + command.key : ""
                        color: command.enabled ? Look.quiet : Look.faint
                        font { family: Look.family; pixelSize: Look.captionSize }
                    }
                }
            }
            component Divider: MenuSeparator {
                padding: Look.unit
                contentItem: Rectangle { implicitHeight: 1; color: Look.hairline }
                background: null
            }
            Command { symbol: "undo"; key: "Z"; text: Language.text("Geri al"); enabled: edit.writable && edit.field.canUndo; onTriggered: edit.field.undo() }
            Command { symbol: "redo"; key: Qt.platform.os === "osx" ? "⇧Z" : "Y"; text: Language.text("Yinele"); enabled: edit.writable && edit.field.canRedo; onTriggered: edit.field.redo() }
            Divider {}
            Command { symbol: "scissors"; key: "X"; text: Language.text("Kes"); enabled: edit.writable && edit.canCopy; onTriggered: edit.field.cut() }
            Command { symbol: "copy"; key: "C"; text: Language.text("Kopyala"); enabled: edit.canCopy; onTriggered: edit.field.copy() }
            Command { symbol: "clipboard"; key: "V"; text: Language.text("Yapıştır"); enabled: edit.writable && edit.field.canPaste; onTriggered: edit.field.paste() }
            Command { symbol: "trash"; text: Language.text("Sil"); enabled: edit.writable && edit.selection; onTriggered: edit.field.remove(edit.field.selectionStart, edit.field.selectionEnd) }
            Divider {}
            Command { symbol: "selectAll"; key: "A"; text: Language.text("Tümünü seç"); enabled: edit.field.length > 0; onTriggered: edit.field.selectAll() }
        }
    }
}
