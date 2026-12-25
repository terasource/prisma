pragma ComponentBehavior: Bound
import QtQuick
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    readonly property var source: panel.clips
    readonly property var entries: Array.from(source?.entries ?? []).filter(entry => {
        const wanted = filter.text.trim().toLocaleLowerCase()
        return !wanted || entry.text.toLocaleLowerCase().includes(wanted)
            || entry.kind === "image" && Language.text("Resim").toLocaleLowerCase().startsWith(wanted)
    })
    spacing: 8
    Component.onCompleted: source?.refresh()
    Component.onDestruction: source?.forget()

    function focusSearch() { filter.forceActiveFocus() }
    function use(entry, paste) {
        if (!entry) return
        // Read before closing: the page and its list go away with it.
        const index = entry.index
        source.choose(index, paste)
        panel.mode = ""
        if (!paste) panel.flash("clipboard", Language.text("Panoya alındı"), -1, "#a5edc5", 1600)
    }

    SectionHeading { panel: page.panel; title: Language.text("Pano geçmişi"); Layout.fillWidth: true }
    PanelTextField {
        id: filter
        objectName: "clipboardFilter"
        Layout.fillWidth: true
        placeholderText: Language.text("Kopyaladıklarında ara")
        Accessible.name: placeholderText
        onTextChanged: list.currentIndex = 0
        onAccepted: page.use(page.entries[list.currentIndex], true)
        Keys.onDownPressed: list.currentIndex = Math.min(list.count - 1, list.currentIndex + 1)
        Keys.onUpPressed: list.currentIndex = Math.max(0, list.currentIndex - 1)
        Keys.onPressed: event => {
            if (!(event.modifiers & Qt.ControlModifier)) return
            const digit = event.key - Qt.Key_1
            if (digit >= 0 && digit < 9) {
                event.accepted = true
                page.use(page.entries[digit], true)
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                event.accepted = true
                page.use(page.entries[list.currentIndex], false)
            }
        }
    }
    ListView {
        id: list
        objectName: "clipboardList"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 4
        model: page.entries
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 90
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: ItemDelegate {
            id: row
            required property var modelData
            required property int index
            objectName: "clipboardRow" + index
            width: ListView.view.width - 8
            readonly property bool picture: modelData.kind === "image"
            height: picture ? 74 : 44
            padding: 8
            hoverEnabled: true
            focusPolicy: Qt.NoFocus
            highlighted: ListView.isCurrentItem
            Accessible.name: modelData.title || Language.text("Resim")
            onHoveredChanged: if (hovered) list.currentIndex = index
            onClicked: page.use(modelData, true)
            background: PanelCard { radius: 9; hovered: row.highlighted; pressed: row.down }
            contentItem: RowLayout {
                spacing: 9
                Rectangle {
                    visible: row.picture
                    Layout.preferredWidth: 92
                    Layout.preferredHeight: 58
                    radius: 6
                    color: "#12ffffff"
                    Image {
                        objectName: "clipboardPicture"
                        anchors.fill: parent
                        anchors.margins: 2
                        asynchronous: true
                        cache: false
                        fillMode: Image.PreserveAspectFit
                        sourceSize: Qt.size(276, 174)
                        source: row.picture ? "file://" + row.modelData.path : ""
                    }
                }
                IconBadge {
                    visible: !row.picture
                    implicitWidth: 26
                    implicitHeight: 26
                    symbol: ({ link: "link", path: "folder", code: "terminal", color: "appearance" })[row.modelData.kind] ?? "text"
                    tone: row.modelData.kind === "color" ? row.modelData.color : page.panel.accent
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.title || Language.text("Resim")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: page.panel.ink
                        font { family: row.modelData.kind === "code" ? "monospace" : page.panel.typeface; pixelSize: 12 }
                    }
                    Text {
                        visible: row.picture || row.modelData.lines > 1
                        text: row.picture ? row.modelData.width + " × " + row.modelData.height : Language.text("%1 satır").arg(row.modelData.lines)
                        color: page.panel.muted
                        font { family: page.panel.typeface; pixelSize: 9 }
                    }
                }
                PanelButton {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    visible: row.highlighted
                    iconOnly: true
                    iconSize: 13
                    symbol: "clipboard"
                    text: Language.text("Yalnızca kopyala")
                    focusPolicy: Qt.NoFocus
                    onClicked: page.use(row.modelData, false)
                }
                Text {
                    visible: row.index < 9
                    text: "Ctrl " + (row.index + 1)
                    color: Qt.alpha(page.panel.muted, 0.7)
                    font { family: page.panel.typeface; pixelSize: 9 }
                }
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: "clipboard"
            title: filter.text ? Language.text("Eşleşen sonuç yok.") : page.source?.available
                ? Language.text("Pano geçmişi boş.") : Language.text("KDE pano geçmişine ulaşılamıyor.")
        }
    }
    Text {
        Layout.fillWidth: true
        text: Language.text("Enter yapıştırır · Ctrl+Enter yalnızca kopyalar")
        color: page.panel.muted
        font { family: page.panel.typeface; pixelSize: 10 }
    }
}
