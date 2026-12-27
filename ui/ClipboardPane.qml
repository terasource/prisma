pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    readonly property var source: panel.clips
    property string kind: ""
    readonly property var entries: Array.from(source?.entries ?? []).filter(entry => {
        const wanted = filter.text.trim().toLocaleLowerCase()
        const fits = !kind || (kind === "text" ? !["image", "link"].includes(entry.kind) : entry.kind === kind)
        return fits && (!wanted || entry.text.toLocaleLowerCase().includes(wanted)
            || entry.kind === "image" && Language.text("Resim").toLocaleLowerCase().startsWith(wanted))
    })
    readonly property var kinds: ({
        image: { name: Language.text("Resim"), symbol: "picture", tone: "#30d158" }, link: { name: Language.text("Bağlantı"), symbol: "link", tone: "#0a84ff" },
        code: { name: Language.text("Kod"), symbol: "terminal", tone: "#ff9f0a" }, path: { name: Language.text("Dosya"), symbol: "folder", tone: "#64d2ff" },
        color: { name: Language.text("Renk"), symbol: "dropper", tone: "#bf5af2" }, text: { name: Language.text("Metin"), symbol: "text", tone: Look.quiet }
    })
    spacing: 9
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

    RowLayout {
        Layout.fillWidth: true
        spacing: 5
        Repeater {
            model: [["", Language.text("Tümü")], ["link", Language.text("Bağlantılar")], ["image", Language.text("Görseller")], ["text", Language.text("Metinler")]]
            PanelButton {
                required property var modelData
                objectName: "clipboardKind-" + modelData[0]
                Layout.preferredHeight: 29
                fontSize: 11
                text: modelData[1]
                quiet: true
                selected: page.kind === modelData[0]
                focusPolicy: Qt.NoFocus
                onClicked: { page.kind = modelData[0]; list.currentIndex = 0; filter.forceActiveFocus() }
            }
        }
        PanelTextField {
            id: filter
            objectName: "clipboardFilter"
            Layout.fillWidth: true
            Layout.minimumWidth: 60
            Layout.preferredHeight: 29
            placeholderText: Language.text("Ara")
            Accessible.name: Language.text("Kopyaladıklarında ara")
            onTextChanged: list.currentIndex = 0
            onAccepted: page.use(page.entries[list.currentIndex], true)
            function step(amount) { list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + amount)) }
            Keys.onDownPressed: step(1)
            Keys.onUpPressed: step(-1)
            Keys.onPressed: event => {
                if (!text && (event.key === Qt.Key_Right || event.key === Qt.Key_Left)) {
                    event.accepted = true
                    step(event.key === Qt.Key_Right ? 1 : -1)
                    return
                }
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
    }
    ListView {
        id: list
        objectName: "clipboardList"
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 120
        orientation: ListView.Horizontal
        clip: true
        spacing: 9
        model: page.entries
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 140
        preferredHighlightBegin: 0
        preferredHighlightEnd: width - 60
        // A wheel scrolls sideways here.
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => list.contentX = Math.max(0, Math.min(Math.max(0, list.contentWidth - list.width),
                list.contentX - (event.angleDelta.x || event.angleDelta.y)))
        }
        delegate: ItemDelegate {
            id: row
            required property var modelData
            required property int index
            readonly property bool picture: modelData.kind === "image"
            readonly property var style: page.kinds[modelData.kind] ?? page.kinds.text
            readonly property color tone: style.tone
            objectName: "clipboardRow" + index
            width: 138
            height: ListView.view.height
            padding: 0
            hoverEnabled: true
            focusPolicy: Qt.NoFocus
            highlighted: ListView.isCurrentItem
            Accessible.name: modelData.title || Language.text("Resim")
            onHoveredChanged: if (hovered) list.currentIndex = index
            onClicked: page.use(modelData, true)
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            background: Rectangle { radius: Look.cardRadius; color: Look.card }
            contentItem: Item {
                Rectangle {
                    id: strip
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    height: 27
                    topLeftRadius: Look.cardRadius
                    topRightRadius: Look.cardRadius
                    color: Qt.rgba(row.tone.r * 0.32 + 0.03, row.tone.g * 0.32 + 0.03, row.tone.b * 0.32 + 0.03, 1)
                    SymbolIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 13; height: 13; name: row.style.symbol; ink: Qt.lighter(row.tone, 1.2) }
                    Text {
                        x: 29
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.style.name
                        color: Qt.lighter(row.tone, 1.2)
                        font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
                    }
                    Text {
                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        visible: row.index < 9
                        text: row.index + 1
                        color: Look.soft
                        font { family: page.panel.typeface; pixelSize: Look.type(10); weight: Font.DemiBold }
                    }
                }
                Image {
                    objectName: "clipboardPicture"
                    anchors { left: parent.left; right: parent.right; top: strip.bottom; bottom: foot.top; margins: 5 }
                    visible: row.picture
                    asynchronous: true
                    cache: false
                    fillMode: Image.PreserveAspectFit
                    sourceSize: Qt.size(384, 270)
                    source: row.picture ? "file://" + row.modelData.path : ""
                }
                Rectangle {
                    anchors { left: parent.left; right: parent.right; top: strip.bottom; bottom: foot.top; margins: 9 }
                    visible: row.modelData.kind === "color"
                    radius: Look.corner(10)
                    color: row.modelData.color ?? "transparent"
                }
                Text {
                    anchors { left: parent.left; right: parent.right; top: strip.bottom; bottom: foot.top; leftMargin: 11; rightMargin: 9; topMargin: 8 }
                    visible: !row.picture && row.modelData.kind !== "color"
                    text: String(row.modelData.text ?? row.modelData.title).slice(0, 300)
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                    color: "#e5e5ea"
                    font { family: row.modelData.kind === "code" ? "monospace" : page.panel.typeface; pixelSize: Look.captionSize }
                }
                Text {
                    id: foot
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 11; rightMargin: 9; bottomMargin: 8 }
                    text: row.picture ? row.modelData.width + " × " + row.modelData.height : row.modelData.kind === "color" ? row.modelData.title
                        : row.modelData.lines > 1 ? Language.text("%1 satır").arg(row.modelData.lines) : Language.text("%1 karakter").arg(row.modelData.length ?? row.modelData.text.length)
                    elide: Text.ElideRight
                    color: Look.quiet
                    font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
                }
                PanelButton {
                    anchors { right: parent.right; bottom: parent.bottom; margins: 4 }
                    width: 25; height: 25
                    visible: row.highlighted
                    iconOnly: true
                    iconSize: 13
                    symbol: "clipboard"
                    text: Language.text("Yalnızca kopyala")
                    focusPolicy: Qt.NoFocus
                    onClicked: page.use(row.modelData, false)
                }
                Rectangle { anchors.fill: parent; radius: Look.cardRadius; color: "transparent"; border { width: 2; color: "#f0efea" } visible: row.highlighted }
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: "clipboard"
            title: filter.text || page.kind ? Language.text("Eşleşen sonuç yok.") : page.source?.available
                ? Language.text("Pano geçmişi boş.") : Language.text("KDE pano geçmişine ulaşılamıyor.")
        }
    }
    Text {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        text: Language.text("Enter yapıştırır · Ctrl+Enter yalnızca kopyalar")
        color: Look.quiet
        font { family: page.panel.typeface; pixelSize: Look.type(10); weight: Font.Medium }
    }
}
