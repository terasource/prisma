pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    readonly property var source: panel.translator
    readonly property bool ready: source?.available === true
    spacing: 9

    function focusSearch() { if (!words.text) words.forceActiveFocus() }
    function translate(target) { source.translate(words.text, target ?? "") }
    Component.onCompleted: words.text = source?.source ?? ""
    Component.onDestruction: source?.forget()

    SegmentRow {
        Layout.fillWidth: true
        enabled: page.ready
        chosen: page.source?.target ?? ""
        options: [{ value: "tr", name: "translateTo-tr", label: "Türkçe" }, { value: "en", name: "translateTo-en", label: "English" },
            { value: "de", name: "translateTo-de", label: "Deutsch" }, { value: "es", name: "translateTo-es", label: "Español" }]
        onPicked: value => page.translate(value)
    }

    component Sheet: Rectangle {
        default property alias content: scroll.contentData
        property alias view: scroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: 100
        radius: Look.corner(18)
        color: Look.card
        ScrollView {
            id: scroll
            anchors.fill: parent
            anchors.margins: 3
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        }
    }
    component Words: TextArea {
        persistentSelection: true
        EditorMenu {}
        wrapMode: TextEdit.Wrap
        textFormat: TextEdit.PlainText
        color: page.panel.ink
        placeholderTextColor: Look.quiet
        selectionColor: "#5a5a5f"
        selectedTextColor: "#ffffff"
        selectByMouse: true
        background: null
        padding: 11
        font { family: page.panel.typeface; pixelSize: Look.type(13) }
    }

    Sheet {
        Words {
            id: words
            objectName: "translateSource"
            color: Look.soft
            placeholderText: Language.text("Yaz ya da yapıştır, Enter çevirir")
            Accessible.name: placeholderText
            Keys.onPressed: event => {
                if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                    event.accepted = true
                    page.translate("")
                }
            }
        }
    }
    Sheet {
        Words {
            objectName: "translateResult"
            readOnly: true
            font.pixelSize: Look.type(15)
            color: page.source?.failed || !page.ready ? "#ff9f0a" : page.source?.busy ? Look.quiet : page.panel.ink
            Accessible.name: Language.text("Çeviri")
            text: !page.ready ? Language.text("Çeviri için translate-shell kurulu olmalı.")
                : page.source.busy ? Language.text("Çevriliyor…")
                : page.source.failed ? Language.text("Çevrilemedi. İnternet bağlantısını denetle.") : page.source.result
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            text: Language.text("Metin çeviri için Google’a gönderilir.")
            color: Look.quiet
            wrapMode: Text.WordWrap
            font { family: page.panel.typeface; pixelSize: Look.type(10) }
        }
        PanelButton {
            objectName: "translateCopy"
            text: Language.text("Kopyala")
            symbol: "clipboard"
            iconSize: 14
            enabled: !!page.source?.result
            selected: enabled
            onClicked: {
                page.source.copyResult()
                page.panel.mode = ""
                page.panel.flash("clipboard", Language.text("Panoya alındı"), -1, "#a5edc5", 1600)
            }
        }
    }
}
