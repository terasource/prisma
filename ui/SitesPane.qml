pragma ComponentBehavior: Bound
import QtQuick
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    readonly property var library: typeof prizmaWorkspaceLibrary === "undefined" ? null : prizmaWorkspaceLibrary
    property int editing: -2
    function edit(index) {
        editing = index
        titleInput.text = library.sites[index]?.name ?? ""
        address.text = library.sites[index]?.url ?? ""
        address.forceActiveFocus()
    }
    SectionHeading {
        Layout.fillWidth: true
        title: Language.text("Siteler")
        panel: page.panel
        PanelButton { text: Language.text("Site ekle"); symbol: "plus"; enabled: !!page.library; onClicked: page.edit(-1) }
    }
    PanelTextField { id: titleInput; visible: page.editing >= -1; Layout.fillWidth: true; placeholderText: Language.text("Site adı") }
    PanelTextField { id: address; visible: page.editing >= -1; Layout.fillWidth: true; placeholderText: Language.text("Web adresi") }
    RowLayout {
        visible: page.editing >= -1
        PanelButton { text: Language.text("Kaydet"); symbol: "check"; onClicked: {
            if (page.library.saveSite(page.editing,titleInput.text,address.text)) page.editing = -2
            else address.forceActiveFocus()
        } }
        PanelButton { text: Language.text("Vazgeç"); symbol: "back"; onClicked: page.editing = -2 }
        PanelButton { text: Language.text("Kaldır"); symbol: "trash"; visible: page.editing >= 0
            onClicked: { page.library.removeSite(page.editing); page.editing = -2 } }
    }
    GridView {
        id: grid
        Layout.fillWidth: true; Layout.fillHeight: true; clip: true
        model: page.library?.sites ?? []
        cellWidth: width / Math.max(1, Math.floor(width/140)); cellHeight: 54
        EmptyState {
            anchors.centerIn: parent
            visible: grid.count === 0 && page.editing < -1
            symbol: "globe"
            title: Language.text("Henüz bir site eklenmedi.")
            hint: Language.text("Sık açtığın siteleri ekle, buradan tek tıkla aç.")
        }
        delegate: PanelCard {
            id: tile
            required property var modelData
            required property int index
            width: grid.cellWidth-5; height: 49; hovered: open.hovered; focused: open.activeFocus
            RowLayout {
                anchors.fill: parent; anchors.margins: 4
                Button {
                    id: open
                    background: null
                    Layout.fillWidth: true; Layout.minimumWidth: 0; hoverEnabled: true
                    Accessible.name: tile.modelData.name
                    contentItem: Column {
                        Text { width: parent.width; elide: Text.ElideRight; color: page.panel.ink; text: tile.modelData.name; textFormat: Text.PlainText }
                        Text { width: parent.width; elide: Text.ElideRight; color: page.panel.muted; font.pixelSize: 10; text: tile.modelData.detail; textFormat: Text.PlainText }
                    }
                    onClicked: if (page.library.openSite(tile.index)) page.panel.mode = ""
                }
                PanelButton { text: Language.text("Düzenle"); symbol: "editor"; iconOnly: true; Layout.preferredWidth: 25; onClicked: page.edit(tile.index) }
            }
        }
    }
}
