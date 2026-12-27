pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// Emoji and signs by name. Enter or a click writes one where the user was typing.
ColumnLayout {
    id: page
    required property var panel
    property int group: panel.recentEmoji.length ? -1 : 1
    readonly property var groups: [[-1, "🕘", Language.text("Son kullanılanlar")], [1, "😀", Language.text("Yüzler")], [2, "👋", Language.text("İnsanlar")], [4, "🐻", Language.text("Doğa")], [5, "🍔", Language.text("Yemek")],
        [6, "🚗", Language.text("Gezi")], [7, "⚽", Language.text("Etkinlik")], [8, "💡", Language.text("Nesneler")], [9, "❤️", Language.text("Simgeler")], [10, "→", Language.text("İşaretler")]]
    readonly property var entries: filter.text.trim() ? Array.from(panel.emoji?.find(filter.text, 0) ?? [])
        : group < 0 ? Array.from(panel.recentEmoji).map(text => ({ text: text, name: text })) : Array.from(panel.emoji?.find("", group) ?? [])
    spacing: 9
    function focusSearch() { filter.forceActiveFocus() }
    onEntriesChanged: { grid.currentIndex = 0; grid.positionViewAtBeginning() }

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
                focusPolicy: Qt.NoFocus
                enabled: modelData[0] !== -1 || page.panel.recentEmoji.length > 0
                Accessible.name: modelData[2]
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: { filter.clear(); page.group = modelData[0]; filter.forceActiveFocus() }
                background: Rectangle { radius: Look.corner(11); color: tab.current ? Look.chip : tab.hovered ? Look.card : "transparent" }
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
        EmptyState { anchors.centerIn: parent; visible: grid.count === 0; symbol: "search"; title: Language.text("Eşleşen sonuç yok.") }
    }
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
}
