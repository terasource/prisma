pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    readonly property var library: typeof prizmaWorkspaceLibrary === "undefined" ? null : prizmaWorkspaceLibrary
    property int editing: -2
    readonly property bool referenceGrid: Look.cloneLayout && width >= 330 && Look.get("textSize") <= 100
    // Known places wear their own colour; the rest get one from their name.
    readonly property var known: [[/music\.youtube/, "#ff0033", "youtubemusic"], [/youtube|youtu\.be/, "#ff0033", "youtube"], [/spotify/, "#1ed760", ""],
        [/twitch/, "#9146ff", "twitch"], [/soundcloud/, "#ff5500", "soundcloud"], [/netflix/, "#e50914", "netflix"], [/github/, "#8b949e", ""],
        [/discord/, "#5865f2", ""], [/reddit/, "#ff4500", ""], [/whatsapp/, "#25d366", ""], [/twitter|x\.com/, Look.quiet, ""], [/google/, "#4285f4", ""]]
    function look(site) {
        const address = String(site?.url ?? site?.detail ?? "").toLowerCase()
        const found = known.find(entry => entry[0].test(address))
        if (found) return { tone: found[1], brand: found[2] }
        const hue = Array.from(String(site?.name ?? "")).reduce((sum, letter) => sum + letter.charCodeAt(0) * 47, 0) % 360 / 360
        return { tone: String(Qt.hsla(hue, 0.5, 0.5, 1)), brand: "" }
    }
    function edit(index) {
        editing = index
        titleInput.text = library.sites[index]?.name ?? ""
        address.text = library.sites[index]?.url ?? ""
        address.forceActiveFocus()
    }
    spacing: Look.gap

    PanelTextField { id: titleInput; visible: page.editing >= -1; Layout.fillWidth: true; placeholderText: Language.text("Site adı") }
    PanelTextField { id: address; objectName: "siteAddress"; visible: page.editing >= -1; Layout.fillWidth: true; placeholderText: Language.text("Web adresi"); onAccepted: keep.click() }
    RowLayout {
        visible: page.editing >= -1
        PanelButton {
            id: keep
            text: Language.text("Kaydet"); symbol: "check"; selected: true
            onClicked: if (page.library.saveSite(page.editing, titleInput.text, address.text)) page.editing = -2; else address.forceActiveFocus()
        }
        PanelButton { text: Language.text("Vazgeç"); onClicked: page.editing = -2 }
        PanelButton { text: Language.text("Kaldır"); symbol: "trash"; visible: page.editing >= 0; onClicked: { page.library.removeSite(page.editing); page.editing = -2 } }
    }
    GridView {
        id: grid
        objectName: "sitesGrid"
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: page.editing < -1
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: Array.from(page.library?.sites ?? []).concat([null])
        cellWidth: Math.floor(width / Math.max(1, Math.floor(width / (page.referenceGrid ? 118 : 142))))
        cellHeight: page.referenceGrid ? 52 : 62
        delegate: Button {
            id: tile
            required property var modelData
            required property int index
            readonly property bool adds: !modelData
            readonly property var style: page.look(modelData)
            readonly property color tone: style.tone
            objectName: adds ? "siteAdd" : "site" + index
            width: grid.cellWidth - 7
            height: page.referenceGrid ? 45 : 55
            padding: 0
            hoverEnabled: true
            enabled: !!page.library
            Accessible.name: adds ? Language.text("Site ekle") : modelData.name
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            onClicked: if (adds) page.edit(-1); else if (page.library.openSite(index)) page.panel.mode = ""
            background: Item {
                DashedBox { anchors.fill: parent; visible: tile.adds; lit: tile.hovered }
                Rectangle {
                    anchors.fill: parent
                    visible: !tile.adds
                    radius: Look.cardRadius
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Qt.rgba(tile.tone.r * 0.36 + 0.04, tile.tone.g * 0.36 + 0.04, tile.tone.b * 0.36 + 0.04, 1) }
                        GradientStop { position: 1; color: tile.hovered ? Look.raised : Look.card }
                    }
                    border.width: tile.visualFocus ? 1.5 : 0
                    border.color: "#f2f1ec"
                }
            }
            contentItem: Item {
                Row {
                    visible: tile.adds
                    anchors.centerIn: parent
                    spacing: Look.gap
                    SymbolIcon { anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; name: "plus"; ink: Look.soft }
                    Text { text: Language.text("Site ekle"); color: Look.soft; font { family: page.panel.typeface; pixelSize: page.referenceGrid ? Look.type(11) : Look.bodySize; weight: Font.DemiBold } }
                }
                Rectangle {
                    id: mark
                    visible: !tile.adds
                    x: page.referenceGrid ? 7 : 9
                    anchors.verticalCenter: parent.verticalCenter
                    width: page.referenceGrid ? 30 : 36; height: width
                    radius: Look.controlRadius
                    color: Qt.rgba(tile.tone.r * 0.16, tile.tone.g * 0.16, tile.tone.b * 0.16, 1)
                    AppBadge { id: logo; anchors.centerIn: parent; width: page.referenceGrid ? 22 : 24; height: width; brand: tile.style.brand; app: !tile.style.brand && /spotify/i.test(tile.modelData?.url ?? tile.modelData?.detail ?? "") ? "spotify" : "" }
                    Text {
                        anchors.centerIn: parent
                        visible: !logo.known
                        text: String(tile.modelData?.name ?? "?").charAt(0).toLocaleUpperCase()
                        color: Qt.lighter(tile.tone, 1.25)
                        font { family: page.panel.typeface; pixelSize: Look.type(17); weight: Look.heavy }
                    }
                }
                Column {
                    visible: !tile.adds
                    anchors { left: mark.right; leftMargin: page.referenceGrid ? 6 : 10; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: tile.modelData?.name ?? ""; color: "#f5f5f7"; font { family: page.panel.typeface; pixelSize: page.referenceGrid ? Look.type(11) : Look.bodySize; weight: Font.DemiBold } }
                    Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: tile.modelData?.detail ?? ""; color: Look.soft; font { family: page.panel.typeface; pixelSize: Look.captionSize } }
                }
                PanelButton {
                    anchors { right: parent.right; top: parent.top; margins: 4 }
                    width: 23; height: 23
                    visible: !tile.adds && (tile.hovered || hovered)
                    iconOnly: true
                    iconSize: 12
                    symbol: "editor"
                    text: Language.text("Düzenle")
                    onClicked: page.edit(tile.index)
                }
            }
        }
    }
    Text {
        visible: page.editing < -1
        Layout.fillWidth: true
        text: Language.text("Sık açtığın siteleri ekle, buradan tek tıkla aç.")
        elide: Text.ElideRight
        color: Look.quiet
        font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
    }
}
