pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    objectName: "clipboardPane"
    readonly property bool portable: panel.nativeShell === true || panel.tools?.clipboardEnabled === true
    readonly property var source: portable ? panel.tools : panel.clips
    readonly property bool blocked: panel.presentationMode || panel.tools?.clipboardPrivate === true || (!portable && source?.blocked === true)
    property string kind: ""
    readonly property var categories: [["", Language.text("Tümü"), "grid"], ["link", Language.text("Bağlantı"), "link"],
        ["image", Language.text("Görsel"), "picture"], ["text", Language.text("Metin"), "text"], ["path", Language.text("Dosya"), "folder"],
        ["color", Language.text("Renk"), "dropper"]].concat(portable ? [["kept", Language.text("Sabit"), "pin"]] : [])
    readonly property var entries: blocked ? [] : Array.from(portable ? (source?.clipboardEntries ?? []) : (source?.entries ?? [])).filter(entry => {
        const wanted = filter.text.trim().toLocaleLowerCase()
        const fits = !kind || (kind === "text" ? ["text", "code"].includes(entry.kind) : kind === "kept" ? entry.kept === true : entry.kind === kind)
        return fits && (!wanted || String(entry.text ?? entry.title ?? "").toLocaleLowerCase().includes(wanted)
            || String(entry.title ?? "").toLocaleLowerCase().includes(wanted)
            || entry.kind === "image" && Language.text("Resim").toLocaleLowerCase().startsWith(wanted))
    })
    readonly property var kinds: ({
        image: { name: Language.text("Resim"), symbol: "picture", tone: "#30d158" }, link: { name: Language.text("Bağlantı"), symbol: "link", tone: "#0a84ff" },
        code: { name: Language.text("Kod"), symbol: "terminal", tone: "#ff9f0a" }, path: { name: Language.text("Dosya"), symbol: "folder", tone: "#64d2ff" },
        color: { name: Language.text("Renk"), symbol: "dropper", tone: "#bf5af2" }, text: { name: Language.text("Metin"), symbol: "text", tone: Look.quiet }
    })
    readonly property bool referenceCards: panel.cloneReferenceDensity === true
    readonly property int fieldHeight: referenceCards ? 26 : Look.controlHeight
    spacing: referenceCards ? 4 : Look.gap
    property bool ready: false
    Component.onCompleted: { ready = true; if (!blocked && !portable) source?.refresh?.() }
    Component.onDestruction: if (!portable) source?.forget?.()
    onPortableChanged: {
        // The common Qt history is opted into explicitly. Returning to Klipper
        // requests its list only when privacy permits; discard any old UI cache.
        if (!ready) return
        panel.clips?.forget?.()
        if (!blocked && !portable) panel.clips?.refresh?.()
        if (filter) filter.clear()
        kind = ""
    }
    onBlockedChanged: {
        if (blocked) {
            if (filter) filter.clear()
            kind = ""
            if (!portable) source?.forget?.()
        }
    }

    function selectCategory(value) {
        kind = value
        list.currentIndex = entries.length ? 0 : -1
        filter.forceActiveFocus()
    }
    function nextCategory(amount) {
        const at = Math.max(0, categories.findIndex(item => item[0] === kind))
        selectCategory(categories[(at + amount + categories.length) % categories.length][0])
    }
    function keep(entry) {
        if (blocked || !portable || !entry) return
        source?.keepClipboardEntry?.(entry.id, !entry.kept)
    }

    function remove(entry) {
        if (blocked || !portable || !entry || !source?.clipboardEnabled) return
        const previousIndex = list.currentIndex
        if (!source.removeClipboardEntry(entry.id)) return
        list.currentIndex = entries.length ? Math.max(0, Math.min(previousIndex, entries.length - 1)) : -1
        filter.forceActiveFocus()
    }

    function focusSearch() { filter.forceActiveFocus() }
    function use(entry, paste) {
        if (!entry || blocked || !source) return
        // Native Qt fallback only copies on request; never fake an auto-paste
        // success when accessibility/automation permissions are unavailable.
        if (portable) {
            if (!source.restoreClipboard(entry.id)) return
            paste = false
        } else {
            source.choose(entry.index, paste)
        }
        panel.mode = ""
        if (!paste) panel.flash("clipboard", Language.text("Panoya alındı"), -1, "#a5edc5", 1600)
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Look.unit
        PanelTextField {
            id: filter
            objectName: "clipboardFilter"
            Layout.fillWidth: true
            Layout.minimumWidth: 44
            Layout.preferredHeight: page.fieldHeight
            placeholderText: Language.text("Ara")
            Accessible.name: Language.text("Kopyaladıklarında ara")
            enabled: !page.blocked
            onTextChanged: list.currentIndex = page.entries.length ? 0 : -1
            onAccepted: page.use(page.entries[list.currentIndex], true)
            function step(amount) { list.currentIndex = list.count ? Math.max(0, Math.min(list.count - 1, list.currentIndex + amount)) : -1 }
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
                } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                    event.accepted = true
                    page.nextCategory((event.modifiers & Qt.ShiftModifier) || event.key === Qt.Key_Backtab ? -1 : 1)
                } else if (event.key === Qt.Key_P && page.portable) {
                    event.accepted = true
                    page.keep(page.entries[list.currentIndex])
                } else if (event.key === Qt.Key_Delete && page.portable) {
                    event.accepted = true
                    page.remove(page.entries[list.currentIndex])
                }
            }
        }
        PanelButton {
            objectName: "clipboardEnable"
            visible: !!page.panel.tools
            enabled: !page.blocked
            iconOnly: true; symbol: "history"
            text: Language.text(page.panel.tools?.clipboardEnabled ? "Prisma oturum geçmişini kapat" : "Prisma oturum geçmişini aç")
            selected: page.panel.tools?.clipboardEnabled === true
            Layout.preferredWidth: page.fieldHeight
            Layout.preferredHeight: page.fieldHeight
            onClicked: page.panel.tools.setClipboardEnabled(!page.panel.tools.clipboardEnabled)
        }
        PanelButton {
            objectName: "clipboardReload"
            enabled: !page.blocked && (!page.portable || page.source?.clipboardEnabled === true)
            iconOnly: true; symbol: "refresh"; text: Language.text("Panoyu oku")
            Layout.preferredWidth: page.fieldHeight
            Layout.preferredHeight: page.fieldHeight
            onClicked: page.portable ? page.source?.collectClipboard?.() : page.source?.refresh?.()
        }
        PanelButton {
            objectName: "clipboardPrivateToggle"
            visible: !!page.panel.tools
            enabled: !page.panel.presentationMode
            iconOnly: true; symbol: "lock"; text: Language.text("Özel pano")
            selected: page.panel.tools?.clipboardPrivate === true
            Layout.preferredWidth: page.fieldHeight
            Layout.preferredHeight: page.fieldHeight
            onClicked: page.panel.tools.setClipboardPrivate(!page.panel.tools.clipboardPrivate)
        }
        PanelButton {
            visible: !!page.panel.tools
            iconOnly: true; symbol: "gear"; text: Language.text("Pano ayarları")
            Layout.preferredWidth: page.fieldHeight
            Layout.preferredHeight: page.fieldHeight
            onClicked: page.panel.toggle("clipboardSettings", true)
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Look.unit
        Repeater {
            model: page.categories
            PanelButton {
                required property var modelData
                objectName: "clipboardKind-" + modelData[0]
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.minimumWidth: 0
                Layout.preferredHeight: page.fieldHeight
                fontSize: 11
                text: modelData[1]
                iconOnly: page.width < 340
                symbol: iconOnly ? modelData[2] : ""
                iconSize: 15
                quiet: true
                enabled: !page.blocked
                selected: page.kind === modelData[0]
                focusPolicy: Qt.NoFocus
                Accessible.checkable: true
                Accessible.checked: selected
                onClicked: page.selectCategory(modelData[0])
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
        spacing: page.referenceCards ? 7 : 9
        model: page.entries
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: page.panel.motionDisabled ? 0 : 140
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
            width: page.referenceCards ? Math.floor((ListView.view.width - 2 * ListView.view.spacing) / 3) : 138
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
                    height: page.referenceCards ? 22 : 27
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
                    source: row.picture ? (page.portable ? row.modelData.thumbnail ?? "" : "file://" + row.modelData.path) : ""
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
                    color: Look.ink
                    font { family: row.modelData.kind === "code" ? "monospace" : page.panel.typeface; pixelSize: Look.captionSize }
                }
                Text {
                    id: foot
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 11; rightMargin: page.referenceCards ? 9 : (row.highlighted ? (page.portable ? 86 : 31) : row.modelData.kept ? 60 : 9); bottomMargin: 8 }
                    text: row.picture ? (page.portable ? row.modelData.title : row.modelData.width + " × " + row.modelData.height)
                        : row.modelData.fileCount > 0 ? Language.text("%1 dosya").arg(row.modelData.fileCount) : row.modelData.kind === "color" ? row.modelData.title
                        : row.modelData.lines > 1 ? Language.text("%1 satır").arg(row.modelData.lines) : Language.text("%1 karakter").arg(row.modelData.length ?? String(row.modelData.text ?? "").length)
                    elide: Text.ElideRight
                    color: Look.quiet
                    font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
                }
                PanelButton {
                    anchors { right: parent.right; bottom: parent.bottom; margins: 4; bottomMargin: page.referenceCards ? 22 : 4 }
                    width: 25; height: 25
                    visible: row.highlighted
                    iconOnly: true
                    iconSize: 13
                    symbol: "clipboard"
                    text: Language.text("Yalnızca kopyala")
                    focusPolicy: Qt.NoFocus
                    onClicked: page.use(row.modelData, false)
                }
                PanelButton {
                    objectName: "clipboardPin" + row.index
                    anchors { right: parent.right; rightMargin: 31; bottom: parent.bottom; bottomMargin: page.referenceCards ? 22 : 4 }
                    width: 25; height: 25
                    visible: page.portable && (row.highlighted || row.modelData.kept === true)
                    iconOnly: true; iconSize: 13; symbol: "pin"
                    selected: row.modelData.kept === true
                    text: Language.text(selected ? "Sabitlemeyi kaldır" : "Oturum sonuna kadar tut")
                    Accessible.checkable: true
                    Accessible.checked: selected
                    focusPolicy: Qt.NoFocus
                    onClicked: page.keep(row.modelData)
                }
                PanelButton {
                    objectName: "clipboardRemove" + row.index
                    anchors { right: parent.right; rightMargin: 58; bottom: parent.bottom; bottomMargin: page.referenceCards ? 22 : 4 }
                    width: 25; height: 25
                    visible: page.portable && row.highlighted
                    enabled: !page.blocked && page.source?.clipboardEnabled === true
                    iconOnly: true; iconSize: 13; symbol: "trash"
                    text: Language.text("Yalnızca Prisma geçmişinden kaldır")
                    focusPolicy: Qt.NoFocus
                    onClicked: page.remove(row.modelData)
                }
                Rectangle { anchors.fill: parent; radius: Look.cardRadius; color: "transparent"; border { width: 2; color: Look.focusRing } visible: row.highlighted }
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: "clipboard"
            title: page.blocked ? Language.text("Pano geçmişi özel modda kapalı") : page.portable && !page.source?.clipboardEnabled ? Language.text("Geçmiş kapalı.")
                : filter.text || page.kind ? Language.text("Eşleşen sonuç yok.") : page.portable || page.source?.available
                ? Language.text("Pano geçmişi boş.") : Language.text("KDE pano geçmişine ulaşılamıyor.")
        }
    }
    Text {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: page.blocked ? "" : page.portable ? Language.text("Enter kopyala · Ctrl+P sabitle · Ctrl+Del kaldır · Ctrl+Tab tür") : Language.text("Enter yapıştırır · Ctrl+Enter kopyalar · Ctrl+Tab tür")
        color: Look.quiet
        font { family: page.panel.typeface; pixelSize: Look.type(10); weight: Font.Medium }
    }
}
