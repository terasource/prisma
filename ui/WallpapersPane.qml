pragma ComponentBehavior: Bound
import QtQuick
import "Language.js" as Language
import QtQuick.Controls
import QtCore
import QtQuick.Dialogs
import QtQuick.Layouts

ColumnLayout {
    id: gallery
    required property var panel
    readonly property var api: panel.overview
    property url selection: ""
    readonly property var collections: ["local", "earth", "nebula", "mars"]
    readonly property bool online: catalog.currentIndex > 0
    property bool favoritesOnly: false
    Settings {
        id: preferences
        category: "wallpaperGallery"
        property var favorites: []
    }
    spacing: 8
    Component.onCompleted: if (api) api.loadWallpapers()

    SectionHeading { panel: gallery.panel; title: Language.text("Duvar kâğıtları"); Layout.fillWidth: true }

    PanelComboBox {
        id: catalog
        Layout.fillWidth: true
        model: [Language.text("Yerel galeri"), Language.text("NASA · Dünya"), Language.text("NASA · Bulutsular"), "NASA · Mars"]
        onActivated: {
            gallery.selection = ""
            gallery.favoritesOnly = false
            gallery.api?.browseCollection(gallery.collections[currentIndex])
        }
    }

    RowLayout {
        Layout.fillWidth: true
        PanelTextField { id: filter; Layout.fillWidth: true; placeholderText: Language.text("Galeride ara") }
        PanelButton {
            visible: !gallery.online
            text: Language.text("Favoriler")
            selected: gallery.favoritesOnly
            onClicked: gallery.favoritesOnly = !gallery.favoritesOnly
        }
        PanelButton { text: Language.text("Rastgele seç"); symbol: "refresh"; enabled: grid.count > 0; onClicked: {
            grid.currentIndex = Math.floor(Math.random() * grid.count)
            gallery.selection = grid.model[grid.currentIndex].url
            grid.positionViewAtIndex(grid.currentIndex, GridView.Contain)
        } }
    }
    GridView {
        id: grid
        Layout.fillWidth: true
        Layout.fillHeight: true
        model: ((gallery.online ? gallery.api?.collectionItems : gallery.api?.wallpapers) ?? []).filter(item => (!gallery.favoritesOnly || preferences.favorites.includes(item.url.toString())) && item.name.toLocaleLowerCase().includes(filter.text.toLocaleLowerCase()))
        cellWidth: Math.floor(width / Math.max(2, Math.floor(width / 115)))
        cellHeight: 92
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        delegate: Button {
            id: card
            required property var modelData
            width: Math.max(0, GridView.view.cellWidth - 5)
            height: 85
            Accessible.name: modelData.name
            padding: 4
            hoverEnabled: true
            onClicked: gallery.selection = modelData.url
            background: Rectangle {
                radius: 8
                color: Qt.alpha(gallery.panel.accent, card.hovered ? 0.14 : 0.06)
                border.color: card.activeFocus || gallery.selection.toString() === card.modelData.url.toString()
                    ? gallery.panel.accent : "#2dffffff"
            }
            contentItem: ColumnLayout {
                spacing: 2
                Image {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    source: card.modelData.url
                    sourceSize: Qt.size(200, 115)
                    fillMode: Image.PreserveAspectCrop
                    clip: true
                    asynchronous: true
                }
                Text {
                    Layout.fillWidth: true
                    text: card.modelData.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: gallery.panel.ink
                    font { family: gallery.panel.typeface; pixelSize: 10 }
                }
            }
        }

        EmptyState {
            anchors.centerIn: parent
            visible: grid.count === 0
            symbol: "picture"
            title: Language.text("Galeride henüz görsel yok.")
            hint: Language.text("Kendi görselini ekle veya yukarıdan bir NASA koleksiyonu seç.")
        }
    }

    Text {
        Layout.fillWidth: true
        visible: text !== ""
        text: Language.text(gallery.api?.wallpaperStatus ?? "")
        color: gallery.panel.muted
        font.pixelSize: 11
    }
    RowLayout {
        Layout.fillWidth: true
        PanelButton {
            visible: !gallery.online
            text: Language.text("Görsel ekle")
            symbol: "picture"
            enabled: !!gallery.api
            Layout.preferredHeight: 32
            onClicked: chooser.open()
        }
        PanelButton {
            visible: !gallery.online
            readonly property string path: gallery.selection.toString()
            readonly property bool saved: preferences.favorites.includes(path)
            text: saved ? Language.text("Favoriden çıkar") : Language.text("Favoriye ekle")
            enabled: path.length > 0
            onClicked: preferences.favorites = saved
                ? preferences.favorites.filter(entry => entry !== path)
                : preferences.favorites.concat([path])
        }
        Item { Layout.fillWidth: true }
        PanelButton {
            text: Language.text("Masaüstüne uygula")
            symbol: "check"
            enabled: gallery.selection.toString() !== ""
            selected: enabled
            accent: gallery.panel.accent
            Layout.preferredHeight: 32
            onClicked: gallery.online ? gallery.api.saveCollectionImage(gallery.selection) : gallery.api.applyWallpaper(gallery.selection)
        }
    }
    FileDialog {
        id: chooser
        title: Language.text("Duvar kâğıdı seç")
        nameFilters: [Language.text("Görseller (*.png *.jpg *.jpeg *.webp *.jxl)")]
        onAccepted: gallery.api.addWallpaper(selectedFile)
    }
}
