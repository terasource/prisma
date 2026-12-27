pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "EmojiFavorites.js" as EmojiFavorites
import QtQuick.Controls
import QtQuick.Layouts

// Emoji and signs by name. Enter or a click writes one where the user was typing.
ColumnLayout {
    id: page
    required property var panel
    objectName: "emojiPane"
    readonly property var recentRows: panel.emojiHistoryAllowed
        ? EmojiFavorites.recentEntries(panel.recentEmoji,
            typeof panel.emoji?.exact === "function" ? value => panel.emoji.exact(value) : null) : []
    property int group: recentRows.length ? -1 : 1
    readonly property var favoriteRows: panel.emojiFavoritesAllowed
        ? EmojiFavorites.entries(panel.favoriteEmojiStore, value => panel.emoji.exact(value)) : []
    readonly property var groups: [
        ...(panel.emojiFavoritesAllowed ? [[-2, "★", Language.text("Favoriler")]] : []),
        ...(panel.emojiHistoryAllowed ? [[-1, "🕘", Language.text("Son kullanılanlar")]] : []),
        [1, "😀", Language.text("Yüzler")], [2, "👋", Language.text("İnsanlar")], [4, "🐻", Language.text("Doğa")], [5, "🍔", Language.text("Yemek")],
        [6, "🚗", Language.text("Gezi")], [7, "⚽", Language.text("Etkinlik")], [8, "💡", Language.text("Nesneler")], [9, "❤️", Language.text("Simgeler")], [10, "→", Language.text("İşaretler")]]
    readonly property bool viewingFavorites: !filter.text.trim() && group === -2 && panel.emojiFavoritesAllowed
    readonly property bool viewingRecents: !filter.text.trim() && group === -1 && panel.emojiHistoryAllowed
    readonly property var entries: filter.text.trim() ? Array.from(panel.emoji?.find(filter.text, 0) ?? [])
        : group === -2 ? (viewingFavorites ? favoriteRows ?? [] : [])
        : group === -1 ? (viewingRecents ? recentRows : [])
        : Array.from(panel.emoji?.find("", group) ?? [])
    readonly property var selectedFavoriteEntry: panel.emojiFavoritesAllowed && favoriteRows !== null
        ? EmojiFavorites.catalogEntry(entries[grid.currentIndex]?.text, value => panel.emoji.exact(value)) : null
    readonly property bool selectedIsFavorite: !!selectedFavoriteEntry
        && favoriteRows.some(row => row.text === selectedFavoriteEntry.text)
    readonly property bool canToggleFavorite: !!selectedFavoriteEntry
        && (selectedIsFavorite || favoriteRows.length < EmojiFavorites.maximumFavorites)
    function toggleFavorite() {
        return canToggleFavorite && panel.toggleFavoriteEmoji(selectedFavoriteEntry.text)
    }
    onGroupsChanged: if (!groups.some(row => row[0] === group)) group = 1
    spacing: 9
    function focusSearch() { filter.forceActiveFocus() }
    onEntriesChanged: { grid.currentIndex = 0; grid.positionViewAtBeginning() }
    Shortcut {
        sequence: "Ctrl+D"
        enabled: page.visible && page.panel.mode === "emoji" && page.canToggleFavorite
        onActivated: page.toggleFavorite()
    }

    PanelTextField {
        id: filter
        objectName: "emojiFilter"
        Layout.fillWidth: true
        placeholderText: Language.text("Emoji ya da simge ara: kalp, gülen, ok…")
        Accessible.name: Language.text("Emoji ara")
        function step(amount) { grid.currentIndex = Math.max(0, Math.min(grid.count - 1, grid.currentIndex + amount)) }
        onAccepted: if (page.entries[grid.currentIndex]) page.panel.useEmoji(page.entries[grid.currentIndex].text)
        Keys.onDownPressed: step(grid.columns)
        Keys.onUpPressed: step(-grid.columns)
        Keys.onPressed: event => {
            if (event.key !== Qt.Key_Right && event.key !== Qt.Key_Left || cursorPosition < length && event.key === Qt.Key_Right || text && event.key === Qt.Key_Left && grid.currentIndex === 0) return
            event.accepted = true
            step(event.key === Qt.Key_Right ? 1 : -1)
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 2
        Repeater {
            model: page.groups
            Button {
                id: tab
                required property var modelData
                readonly property bool current: !filter.text.trim() && page.group === modelData[0]
                objectName: "emojiGroup" + modelData[0]
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                padding: 0
                hoverEnabled: true
                focusPolicy: modelData[0] === -2 ? Qt.StrongFocus : Qt.NoFocus
                enabled: modelData[0] !== -1 || page.recentRows.length > 0
                Accessible.name: modelData[2]
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: { filter.clear(); page.group = modelData[0]; filter.forceActiveFocus() }
                background: Rectangle {
                    radius: Look.corner(11)
                    color: tab.current ? Look.chip : tab.hovered ? Look.card : "transparent"
                    border.width: tab.visualFocus ? 2 : 0
                    border.color: page.panel.accent
                }
                contentItem: Text { text: tab.modelData[1]; opacity: tab.enabled ? tab.current ? 1 : 0.7 : 0.25; color: "#ffffff"; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; font.pixelSize: Look.type(16) }
            }
        }
    }
    GridView {
        id: grid
        objectName: "emojiGrid"
        readonly property int columns: Math.max(1, Math.floor(width / (page.group === 10 && !filter.text.trim() ? 60 : 45)))
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        model: page.entries
        cellWidth: Math.floor(width / columns)
        cellHeight: 44
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool wide: modelData.text.length > 6 && modelData.text.charCodeAt(0) < 0x2300
            objectName: "emoji" + index
            width: grid.cellWidth
            height: grid.cellHeight
            Accessible.name: modelData.name
            Accessible.role: Accessible.Button
            Rectangle { anchors { fill: parent; margins: 2 } radius: Look.controlRadius; color: cell.GridView.isCurrentItem ? Look.chip : "transparent" }
            Text {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 6)
                text: cell.modelData.text
                textFormat: Text.PlainText
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 7
                horizontalAlignment: Text.AlignHCenter
                color: "#ffffff"
                scale: cell.GridView.isCurrentItem ? 1.12 : 1
                font.pixelSize: cell.wide ? 11 : 25
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: grid.currentIndex = cell.index
                onClicked: page.panel.useEmoji(cell.modelData.text)
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: grid.count === 0
            symbol: page.viewingFavorites ? "pin" : "search"
            title: page.viewingFavorites ? (page.favoriteRows === null ? Language.text("Favoriler geçersiz.")
                : Language.text("Henüz emoji favorin yok.")) : Language.text("Eşleşen sonuç yok.")
            hint: page.viewingFavorites && page.favoriteRows !== null
                ? Language.text("Bir emoji seç, Favoriye ekle veya Ctrl+D ile sabitle.") : ""
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Look.unit
        Text {
            objectName: "emojiName"
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: (page.entries[grid.currentIndex]?.name ?? "") + (page.entries.length ? "  ·  " + Language.text("Enter yazdığın yere koyar") : "")
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Look.quiet
            font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
        }
        PanelButton {
            objectName: "emojiFavoriteToggle"
            visible: page.panel.emojiFavoritesAllowed && !!page.selectedFavoriteEntry
            enabled: page.canToggleFavorite
            Layout.preferredHeight: 28
            fontSize: 11
            symbol: "pin"
            iconSize: 13
            selected: page.selectedIsFavorite
            text: page.selectedIsFavorite ? Language.text("Favoriden çıkar") : Language.text("Favoriye ekle")
            tipEnabled: true
            tipText: page.canToggleFavorite ? text + " · Ctrl+D" : Language.text("32 emoji favorisi sınırı")
            Accessible.description: tipText
            onClicked: page.toggleFavorite()
        }
        PanelButton {
            objectName: "emojiFavoriteReset"
            visible: page.viewingFavorites && page.favoriteRows === null
            Layout.preferredHeight: 28
            fontSize: 11
            text: Language.text("Favorileri sıfırla")
            onClicked: page.panel.resetFavoriteEmoji()
        }
    }
}
