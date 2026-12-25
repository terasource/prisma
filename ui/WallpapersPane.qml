pragma ComponentBehavior: Bound
import QtQuick
import "Language.js" as Language
import QtQuick.Controls
import QtCore
import QtQuick.Dialogs
import QtQuick.Layouts

// Pictures for the desktop, by subject. A click chooses, the button below puts it on.
ColumnLayout {
    id: gallery
    required property var panel
    readonly property var api: panel.overview
    property url selection: ""
    property string shelf: "top"
    readonly property bool online: !["local", "favorites"].includes(shelf)
    readonly property var shelves: [["top", Language.text("Popüler")], ["new", Language.text("Yeni")], ["nature", Language.text("Doğa")], ["mountains", Language.text("Dağlar")],
        ["ocean", Language.text("Okyanus")], ["forest", Language.text("Orman")], ["space", Language.text("Uzay")], ["city", Language.text("Şehir")],
        ["architecture", Language.text("Mimari")], ["minimal", Language.text("Sade")], ["abstract", Language.text("Soyut")], ["night", Language.text("Gece")],
        ["earth", Language.text("NASA · Dünya")], ["nebula", Language.text("NASA · Bulutsular")], ["mars", "NASA · Mars"]]
    readonly property var items: {
        if (online) return Array.from(api?.collectionItems ?? [])
        const own = Array.from(api?.wallpapers ?? []).filter(item => shelf !== "favorites" || preferences.favorites.includes(item.url.toString()))
        const wanted = filter.text.toLocaleLowerCase()
        return own.filter(item => item.name.toLocaleLowerCase().includes(wanted))
    }
    Settings {
        id: preferences
        category: "wallpaperGallery"
        property var favorites: []
    }
    spacing: 9
    Component.onCompleted: { api?.loadWallpapers(); browse("local") }
    function browse(key) {
        selection = ""
        shelf = key
        filter.clear()
        if (online) api?.browseCollection(key)
        grid.positionViewAtBeginning()
    }
    function choose(item) { selection = item.url }

    RowLayout {
        Layout.fillWidth: true
        spacing: 7
        PanelTextField {
            id: filter
            objectName: "wallpaperSearch"
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            placeholderText: Language.text("Duvar kâğıdı ara, Enter’a bas")
            Accessible.name: placeholderText
            onAccepted: {
                if (!text.trim()) return
                gallery.selection = ""
                gallery.shelf = "search"
                gallery.api?.browseCollection("search", text.trim())
            }
        }
        PanelButton { objectName: "wallpaperLocal"; Layout.preferredHeight: 36; quiet: true; text: Language.text("Benimkiler"); selected: gallery.shelf === "local"; onClicked: gallery.browse("local") }
        PanelButton { Layout.preferredHeight: 36; quiet: true; text: Language.text("Favoriler"); selected: gallery.shelf === "favorites"; onClicked: gallery.browse("favorites") }
    }
    ListView {
        id: subjects
        objectName: "wallpaperSubjects"
        Layout.fillWidth: true
        Layout.preferredHeight: 30
        orientation: ListView.Horizontal
        spacing: 4
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: gallery.shelves
        WheelHandler { onWheel: event => subjects.contentX = Math.max(0, Math.min(subjects.contentWidth - subjects.width, subjects.contentX - event.angleDelta.y / 2)) }
        delegate: PanelButton {
            required property var modelData
            objectName: "wallpaperSubject-" + modelData[0]
            height: 30
            quiet: true
            soft: true
            text: modelData[1]
            selected: gallery.shelf === modelData[0]
            onClicked: gallery.browse(modelData[0])
        }
    }
    GridView {
        id: grid
        objectName: "wallpaperGrid"
        Layout.fillWidth: true
        Layout.fillHeight: true
        model: gallery.items
        cellWidth: Math.floor(width / Math.max(2, Math.floor(width / 140)))
        cellHeight: Math.round(cellWidth * 0.62)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        delegate: Button {
            id: card
            required property var modelData
            required property int index
            readonly property bool chosen: gallery.selection.toString() === modelData.url.toString()
            objectName: "wallpaper" + index
            width: grid.cellWidth - 7
            height: grid.cellHeight - 7
            Accessible.name: modelData.name
            padding: 0
            hoverEnabled: true
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            onClicked: gallery.choose(modelData)
            onDoubleClicked: { gallery.choose(modelData); apply.click() }
            background: Rectangle { radius: 14; color: "#1c1c1e" }
            contentItem: Item {
                Image {
                    anchors.fill: parent
                    source: card.modelData.url
                    sourceSize: Qt.size(320, 200)
                    fillMode: Image.PreserveAspectCrop
                    clip: true
                    asynchronous: true
                    scale: 1
                }
                // The frame has the page's black and rounds the picture's corners.
                Rectangle { anchors { fill: parent; margins: -8 } radius: 22; color: "transparent"; border { width: 8; color: "#000000" } }
                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: card.hovered && !card.chosen ? "#1affffff" : "transparent"
                    border { width: card.chosen ? 2.5 : card.visualFocus ? 1.5 : 0; color: "#f0efea" }
                }
            }
        }

        EmptyState {
            anchors.centerIn: parent
            visible: grid.count === 0 && !(gallery.online && (gallery.api?.wallpaperStatus ?? "") !== "")
            symbol: "picture"
            title: gallery.shelf === "favorites" ? Language.text("Henüz favorin yok.") : Language.text("Galeride henüz görsel yok.")
            hint: Language.text("Yukarıdan bir konu seç ya da kendi görselini ekle.")
        }
        Text {
            anchors.centerIn: parent
            visible: grid.count === 0 && gallery.online
            text: Language.text(gallery.api?.wallpaperStatus ?? "")
            color: "#8e8e93"
            font { family: gallery.panel.typeface; pixelSize: 13; weight: Font.Medium }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 7
        Text {
            Layout.fillWidth: true
            text: grid.count > 0 && (gallery.api?.wallpaperStatus ?? "") !== "" ? Language.text(gallery.api.wallpaperStatus)
                : gallery.online ? (["earth", "nebula", "mars"].includes(gallery.shelf) ? "images.nasa.gov" : "wallhaven.cc") : ""
            elide: Text.ElideRight
            color: "#8e8e93"
            font { family: gallery.panel.typeface; pixelSize: 10 }
        }
        PanelButton {
            visible: !gallery.online
            readonly property string path: gallery.selection.toString()
            readonly property bool saved: preferences.favorites.includes(path)
            Layout.preferredHeight: 34
            text: saved ? Language.text("Favoriden çıkar") : Language.text("Favoriye ekle")
            enabled: path.length > 0
            onClicked: preferences.favorites = saved ? preferences.favorites.filter(entry => entry !== path) : preferences.favorites.concat([path])
        }
        PanelButton { visible: !gallery.online; Layout.preferredHeight: 34; text: Language.text("Görsel ekle"); symbol: "plus"; iconSize: 14; enabled: !!gallery.api; onClicked: chooser.open() }
        PanelButton {
            objectName: "wallpaperSurprise"
            Layout.preferredHeight: 34
            text: Language.text("Şaşırt beni")
            enabled: grid.count > 0
            onClicked: {
                grid.currentIndex = Math.floor(Math.random() * grid.count)
                gallery.choose(gallery.items[grid.currentIndex])
                grid.positionViewAtIndex(grid.currentIndex, GridView.Contain)
            }
        }
        PanelButton {
            id: apply
            objectName: "wallpaperApply"
            Layout.preferredHeight: 34
            text: Language.text("Uygula")
            enabled: gallery.selection.toString() !== ""
            selected: enabled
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
