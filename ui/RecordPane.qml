pragma ComponentBehavior: Bound
import QtQuick
import "."
import QtCore
import "Language.js" as Language
import "Tones.js" as Tones
import QtQuick.Controls
import QtQuick.Layouts

// Capturing the screen, and six programs of one's own.
Item {
    id: page
    required property var panel
    readonly property var recorder: panel.recorder
    readonly property var tools: panel.tools
    readonly property var outputs: Array.from(desktop.panelOutputs ?? [])
    readonly property bool running: recorder?.recording ?? false
    property int editing: -1
    readonly property bool compactDeck: panel.cloneReferenceDensity === true
    property string momentShortcut: ""
    function refreshMomentShortcut() {
        if (page.panel.nativeShell || page.panel.momentBlocked) { momentShortcut = ""; return }
        const row = Array.from(desktop.shortcuts?.() ?? []).find(entry => entry.id === "moment")
        momentShortcut = row ? Array.from(row.sequences ?? (row.keys ? [row.keys] : [])).join(" · ") : ""
    }
    Component.onCompleted: refreshMomentShortcut()
    Connections {
        target: page.panel
        function onGameModeChanged() { Qt.callLater(page.refreshMomentShortcut) }
        function onMomentReadyChanged() { Qt.callLater(page.refreshMomentShortcut) }
        function onMomentBlockedChanged() { page.refreshMomentShortcut() }
    }
    Settings { id: quick; category: "capture"; property var apps: [] }
    implicitWidth: body.implicitWidth
    implicitHeight: body.implicitHeight
    Flickable {
        id: scroll
        objectName: "cloneRecordScroll"
        anchors.fill: parent
        visible: page.compactDeck
        clip: true
        contentWidth: width
        contentHeight: body.height
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
    }
    function revealControl(item) {
        if (!compactDeck || !item.activeFocus) return
        const y = item.mapToItem(body, 0, 0).y
        if (y < scroll.contentY) scroll.contentY = y
        else if (y + item.height > scroll.contentY + scroll.height)
            scroll.contentY = Math.min(Math.max(0,scroll.contentHeight-scroll.height),y + item.height - scroll.height)
    }

    component Wide: PanelButton {
        id: action
        // Its name in the settings, where it can be taken away.
        required property string key
        parent: page.compactDeck && !["shot", "snip", "record"].includes(key) ? additionalDeck : mainDeck
        onActiveFocusChanged: page.revealControl(action)
        visible: page.panel.deckShown.includes(key)
        Layout.fillWidth: true
        Layout.preferredWidth: 100
        Layout.preferredHeight: page.compactDeck ? 36 : 38
        iconSize: 17
        iconInk: Tones.of(symbol)
    }
    ColumnLayout {
        id: body
        parent: page.compactDeck ? scroll.contentItem : page
        width: page.width
        height: page.compactDeck ? implicitHeight : page.height
        spacing: page.compactDeck ? 8 : 9
    GridLayout {
        id: mainDeck
        Layout.fillWidth: true
        columns: 3
        columnSpacing: Look.gap
        rowSpacing: Look.gap
        uniformCellWidths: true
        Wide {
            key: "shot"; objectName: "deckScreenshot"
            text: Language.text("Görüntü al")
            symbol: "camera"
            enabled: page.tools?.captureAvailable === true && !page.tools.captureBusy
            onClicked: { page.panel.mode = ""; page.tools.captureScreenshot(false) }
        }
        Wide {
            key: "snip"; objectName: "deckSnip"
            text: Language.text("Alan seç")
            symbol: "scissors"
            enabled: page.tools?.captureAvailable === true && !page.tools.captureBusy
            onClicked: { page.panel.mode = ""; page.tools.captureScreenshot(true) }
        }
        Wide {
            key: "record"; objectName: "recordToggle"
            text: page.running ? Language.text("Durdur") + " " + page.panel.recordTime : Language.text("Kaydet")
            symbol: page.running ? "stop" : "dot"
            enabled: page.recorder?.available ?? false
            onClicked: page.panel.toggleRecording()
        }
        Wide { key: "color"; objectName: "deckColor"; text: Language.text("Renk seç"); symbol: "dropper"; enabled: page.panel.screenToolsAllowed; onClicked: page.panel.pickColor() }
        Wide { key: "text"; text: Language.text("Yazı kopyala"); symbol: "scan"; enabled: page.panel.screenToolsAllowed; onClicked: page.panel.copyScreenText() }
        Wide { key: "note"; text: Language.text("Not al"); symbol: "note"; enabled: !!page.panel.notes; onClicked: page.panel.openNotes() }
        Wide { key: "emoji"; objectName: "deckEmoji"; text: Language.text("Emoji"); symbol: "smile"; enabled: !!page.panel.emoji; onClicked: page.panel.openEmoji() }
        Wide { key: "game"; objectName: "deckGame"; text: Language.text("Oyun paneli"); symbol: "gamepad"; enabled: !!page.panel.game; onClicked: page.panel.openGame() }
        Wide { key: "updates"; objectName: "deckUpdates"; text: Language.text("Güncellemeler"); symbol: "refresh"; enabled: page.panel.updates?.available === true; onClicked: page.panel.toggle("updates", true) }
        Wide { key: "gif"; objectName: "deckGif"; text: "GIF"; symbol: "picture"; enabled: page.panel.gif?.available === true && !page.panel.gif.making; onClicked: page.panel.toggleGif() }
        Wide { key: "code"; objectName: "deckCode"; text: Language.text("Karekod oku"); symbol: "scan"; enabled: page.panel.screenToolsAllowed; onClicked: page.panel.readCode() }
        Wide { key: "makecode"; objectName: "deckMakeCode"; text: Language.text("Karekod yap"); symbol: "grid"; enabled: page.panel.screenToolsAllowed; onClicked: page.panel.openCode("") }
        Wide { key: "dictate"; objectName: "deckDictate"; text: Language.text("Konuş, yaz"); symbol: "microphone"; onClicked: page.panel.dictate() }
        Wide { key: "disk"; objectName: "deckDisk"; text: Language.text("Disk temizliği"); symbol: "trash"; enabled: !!page.panel.disk; onClicked: page.panel.toggle("disk", true) }
        Wide { key: "limits"; objectName: "deckLimits"; text: Language.text("Süre sınırları"); symbol: "timer"; enabled: !!page.panel.timeLimits; onClicked: page.panel.toggle("limits", true) }
    }
    ColumnLayout {
        id: cloneSlotStrip
        visible: page.compactDeck
        Layout.fillWidth: true
        spacing: 6
    }
    GridLayout {
        id: additionalDeck
        Layout.topMargin: page.compactDeck ? 10 : 0
        Layout.fillWidth: true
        visible: page.compactDeck
        columns: 3
        columnSpacing: Look.gap
        rowSpacing: Look.gap
        uniformCellWidths: true
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Text {
            text: Language.text("Kayıtta")
            color: Look.quiet
            font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
        }
        Repeater {
            model: page.outputs.length > 1 ? page.outputs : []
            PanelButton {
                required property string modelData
                objectName: "recordOutput-" + modelData
                Layout.preferredHeight: 27
                Layout.fillWidth: true
                Layout.preferredWidth: 90
                Layout.minimumWidth: 0
                enabled: !page.running
                fontSize: 11
                text: modelData
                selected: page.panel.recordTarget === modelData
                onClicked: page.panel.recordOutput = modelData
            }
        }
        PanelButton {
            objectName: "recordSound"
            Layout.preferredWidth: 40; Layout.preferredHeight: 27
            iconOnly: true; quiet: false; iconSize: 14
            enabled: !page.running
            text: Language.text("Bilgisayarın sesi")
            symbol: page.panel.recordSound ? "volume" : "muted"
            selected: page.panel.recordSound
            onClicked: page.panel.recordSound = !page.panel.recordSound
        }
        PanelButton {
            objectName: "recordMicrophone"
            Layout.preferredWidth: 40; Layout.preferredHeight: 27
            iconOnly: true; quiet: false; iconSize: 14
            enabled: !page.running
            text: Language.text("Mikrofon")
            symbol: page.panel.recordMicrophone ? "microphone" : "mic-muted"
            selected: page.panel.recordMicrophone
            onClicked: page.panel.recordMicrophone = !page.panel.recordMicrophone
        }
    }
    // The seconds that have just passed, for when something happened before anyone pressed record.
    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            elide: Text.ElideRight
            text: Language.text("Son anı sakla")
            color: Look.quiet
            font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
        }
        Repeater {
            model: [["off", Language.text("Kapalı")], ["games", Language.text("Oyunda")], ["always", Language.text("Hep")]]
            PanelButton {
                required property var modelData
                objectName: "moment-" + modelData[0]
                Layout.preferredHeight: 27
                Layout.preferredWidth: 62
                enabled: page.recorder?.available === true && !page.panel.momentBlocked
                fontSize: 11
                text: modelData[1]
                selected: page.panel.momentMode === modelData[0]
                onClicked: page.panel.momentMode = modelData[0]
            }
        }
        PanelButton {
            objectName: "momentSeconds"
            Layout.preferredHeight: 27
            Layout.preferredWidth: 58
            enabled: page.panel.momentMode !== "off" && !page.panel.momentBlocked
            fontSize: 11
            text: Language.text("%1 sn").arg(page.panel.momentSeconds)
            tipEnabled: true
            tipText: Language.text("Ne kadarı saklansın")
            onClicked: { const steps = [15, 30, 60, 120]; page.panel.momentSeconds = steps[(steps.indexOf(page.panel.momentSeconds) + 1) % steps.length] }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Text {
                objectName: "momentStatus"
                Layout.fillWidth: true
                elide: Text.ElideRight
                color: page.panel.momentReady ? Look.ink : Look.quiet
                text: page.panel.momentStatus
                font.pixelSize: Look.captionSize
            }
            Text {
                Layout.fillWidth: true
                visible: !page.panel.momentBlocked && (page.panel.momentLastResult !== "" || page.momentShortcut !== "")
                elide: Text.ElideRight
                color: Look.quiet
                text: [page.panel.momentLastResult, page.momentShortcut].filter(Boolean).join(" · ")
                font.pixelSize: Look.type(10)
            }
        }
        PanelButton {
            objectName: "momentSave"
            Layout.preferredHeight: 30
            enabled: page.panel.canSaveMoment
            quiet: false
            symbol: "download"
            iconSize: 14
            text: Language.text("Son anı kaydet")
            onClicked: page.panel.saveMoment()
        }
        PanelButton {
            objectName: "momentShortcutSettings"
            visible: !page.panel.nativeShell && typeof desktop.openShortcutSettings === "function"
            Layout.preferredHeight: 30
            iconOnly: true
            symbol: "gear"
            text: Language.text("Kısayolları değiştir")
            tipText: text + (page.momentShortcut ? " · " + page.momentShortcut : "")
            onClicked: page.panel.openSettings(8)
        }
    }
    RowLayout {
        id: customSlots
        parent: page.compactDeck ? cloneSlotStrip : body
        Layout.fillWidth: true
        visible: page.editing < 0
        spacing: 6
        Repeater {
            model: 6
            Item {
                id: slot
                required property int index
                readonly property var entry: Array.from(quick.apps ?? [])[index] ?? null
                Layout.fillWidth: true
                Layout.preferredWidth: 60
                Layout.preferredHeight: page.compactDeck ? 60 : 74
                Button {
                    id: key
                    objectName: "deckSlot" + slot.index
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(parent.width, page.compactDeck ? 43 : 52); height: width
                    padding: 0
                    hoverEnabled: true
                    Accessible.name: slot.entry?.name ?? Language.text("Uygulama ekle")
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: if (slot.entry) { page.panel.launch(slot.entry.id); page.panel.mode = "" } else page.editing = slot.index
                    onPressAndHold: page.editing = slot.index
                    TapHandler { acceptedButtons: Qt.RightButton; onTapped: page.editing = slot.index }
                    background: Item {
                        DashedBox { anchors.fill: parent; visible: !slot.entry; lit: key.hovered; corner: 15 }
                        Rectangle { anchors.fill: parent; visible: !!slot.entry; radius: Look.corner(15); color: key.hovered ? Look.raised : Look.card }
                    }
                    contentItem: Item {
                        AppIcon { anchors.centerIn: parent; width: 32; height: 32; visible: !!slot.entry; icon: slot.entry?.icon ?? ""; name: slot.entry?.name ?? "" }
                        SymbolIcon { anchors.centerIn: parent; width: 17; height: 17; visible: !slot.entry; name: "plus"; ink: Look.quiet }
                    }
                }
                Text {
                    anchors { top: key.bottom; topMargin: 5; left: parent.left; right: parent.right }
                    horizontalAlignment: Text.AlignHCenter
                    text: slot.entry?.name ?? Language.text("Ekle")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: slot.entry ? "#d5d5d9" : Look.quiet
                    font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
                }
            }
        }
    }
    PanelComboBox {
        parent: page.compactDeck ? cloneSlotStrip : body
        Layout.fillWidth: true
        visible: page.editing >= 0
        model: visible && typeof desktop.allApps === "function" ? [{ name: Language.text("Boş bırak") }, ...desktop.allApps()] : []
        textRole: "name"
        displayText: Language.text("Bu yere uygulama seç")
        onActivated: index => {
            const slots = Array.from(quick.apps ?? [])
            while (slots.length < 6) slots.push(null)
            slots[page.editing] = index ? { id: model[index].id, name: model[index].name, icon: model[index].icon } : null
            quick.apps = slots
            page.editing = -1
        }
    }
    Item { Layout.fillHeight: true }
    }
}
