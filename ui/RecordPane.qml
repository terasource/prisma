pragma ComponentBehavior: Bound
import QtQuick
import QtCore
import "Language.js" as Language
import "Tones.js" as Tones
import QtQuick.Controls
import QtQuick.Layouts

// Capturing the screen, and six programs of one's own.
ColumnLayout {
    id: page
    required property var panel
    readonly property var recorder: panel.recorder
    readonly property var tools: panel.tools
    readonly property var outputs: Array.from(desktop.panelOutputs ?? [])
    readonly property bool running: recorder?.recording ?? false
    property int editing: -1
    Settings { id: quick; category: "capture"; property var apps: [] }
    spacing: 9

    component Wide: PanelButton {
        Layout.fillWidth: true
        Layout.preferredWidth: 100
        Layout.preferredHeight: 44
        iconSize: 18
        fontSize: 13
        iconInk: Tones.of(symbol)
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Wide {
            objectName: "deckScreenshot"
            text: Language.text("Görüntü al")
            symbol: "camera"
            enabled: page.tools?.captureAvailable === true && !page.tools.captureBusy
            onClicked: { page.panel.mode = ""; page.tools.captureScreenshot(false) }
        }
        Wide {
            objectName: "deckSnip"
            text: Language.text("Alan seç")
            symbol: "scissors"
            enabled: page.tools?.captureAvailable === true && !page.tools.captureBusy
            onClicked: { page.panel.mode = ""; page.tools.captureScreenshot(true) }
        }
        Wide {
            objectName: "recordToggle"
            text: page.running ? Language.text("Durdur") + " " + page.panel.recordTime : Language.text("Kaydet")
            symbol: page.running ? "stop" : "dot"
            enabled: page.recorder?.available ?? false
            onClicked: page.panel.toggleRecording()
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Wide { objectName: "deckColor"; text: Language.text("Renk seç"); symbol: "dropper"; Layout.preferredHeight: 38; fontSize: 12; enabled: !!page.panel.screenTools; onClicked: page.panel.pickColor() }
        Wide { text: Language.text("Yazı kopyala"); symbol: "scan"; Layout.preferredHeight: 38; fontSize: 12; enabled: !!page.panel.screenTools; onClicked: page.panel.copyScreenText() }
        Wide { text: Language.text("Not al"); symbol: "note"; Layout.preferredHeight: 38; fontSize: 12; enabled: !!page.panel.notes; onClicked: page.panel.openNotes() }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Wide { objectName: "deckEmoji"; text: Language.text("Emoji"); symbol: "smile"; Layout.preferredHeight: 38; fontSize: 12; enabled: !!page.panel.emoji; onClicked: page.panel.openEmoji() }
        Wide { objectName: "deckGame"; text: Language.text("Oyun paneli"); symbol: "gamepad"; Layout.preferredHeight: 38; fontSize: 12; enabled: !!page.panel.game; onClicked: page.panel.openGame() }
        Wide { objectName: "deckUpdates"; text: Language.text("Güncellemeler"); symbol: "refresh"; Layout.preferredHeight: 38; fontSize: 12; enabled: page.panel.updates?.available === true; onClicked: page.panel.toggle("updates", true) }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Wide { objectName: "deckGif"; text: "GIF"; symbol: "picture"; Layout.preferredHeight: 38; fontSize: 12; enabled: page.panel.gif?.available === true && !page.panel.gif.making; onClicked: page.panel.toggleGif() }
        Wide { objectName: "deckCode"; text: Language.text("Karekod oku"); symbol: "scan"; Layout.preferredHeight: 38; fontSize: 12; enabled: !!page.panel.screenTools; onClicked: page.panel.readCode() }
        Wide { objectName: "deckMakeCode"; text: Language.text("Karekod yap"); symbol: "grid"; Layout.preferredHeight: 38; fontSize: 12; enabled: !!page.panel.screenTools; onClicked: page.panel.openCode("") }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Wide { objectName: "deckDictate"; text: Language.text("Konuş, yaz"); symbol: "microphone"; Layout.preferredHeight: 38; fontSize: 12; visible: page.panel.dictation?.ready === true; onClicked: page.panel.dictate() }
        Wide { objectName: "deckDisk"; text: Language.text("Disk temizliği"); symbol: "trash"; Layout.preferredHeight: 38; fontSize: 12; enabled: !!page.panel.disk; onClicked: page.panel.toggle("disk", true) }
        Wide { objectName: "deckLimits"; text: Language.text("Süre sınırları"); symbol: "timer"; Layout.preferredHeight: 38; fontSize: 12; enabled: !!page.panel.timeLimits; onClicked: page.panel.toggle("limits", true) }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Text {
            text: Language.text("Kayıtta")
            color: "#8e8e93"
            font { family: page.panel.typeface; pixelSize: 11; weight: Font.Medium }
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
            color: "#8e8e93"
            font { family: page.panel.typeface; pixelSize: 11; weight: Font.Medium }
        }
        Repeater {
            model: [["off", Language.text("Kapalı")], ["games", Language.text("Oyunda")], ["always", Language.text("Hep")]]
            PanelButton {
                required property var modelData
                objectName: "moment-" + modelData[0]
                Layout.preferredHeight: 27
                Layout.preferredWidth: 62
                enabled: page.recorder?.available ?? false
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
            enabled: page.panel.momentMode !== "off"
            fontSize: 11
            text: Language.text("%1 sn").arg(page.panel.momentSeconds)
            tipEnabled: true
            tipText: Language.text("Ne kadarı saklansın")
            onClicked: { const steps = [15, 30, 60, 120]; page.panel.momentSeconds = steps[(steps.indexOf(page.panel.momentSeconds) + 1) % steps.length] }
        }
        PanelButton {
            objectName: "momentSave"
            Layout.preferredWidth: 40; Layout.preferredHeight: 27
            iconOnly: true; quiet: false; iconSize: 14
            enabled: page.panel.remembering
            symbol: "download"
            text: Language.text("Son %1 saniyeyi kaydet").arg(page.panel.momentSeconds)
            onClicked: page.panel.saveMoment()
        }
    }
    RowLayout {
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
                Layout.preferredHeight: 74
                Button {
                    id: key
                    objectName: "deckSlot" + slot.index
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 52; height: 52
                    padding: 0
                    hoverEnabled: true
                    Accessible.name: slot.entry?.name ?? Language.text("Uygulama ekle")
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: if (slot.entry) { page.panel.launch(slot.entry.id); page.panel.mode = "" } else page.editing = slot.index
                    onPressAndHold: page.editing = slot.index
                    TapHandler { acceptedButtons: Qt.RightButton; onTapped: page.editing = slot.index }
                    background: Item {
                        DashedBox { anchors.fill: parent; visible: !slot.entry; lit: key.hovered; corner: 15 }
                        Rectangle { anchors.fill: parent; visible: !!slot.entry; radius: 15; color: key.hovered ? "#2b2b2e" : "#1c1c1e" }
                    }
                    contentItem: Item {
                        AppIcon { anchors.centerIn: parent; width: 32; height: 32; visible: !!slot.entry; icon: slot.entry?.icon ?? ""; name: slot.entry?.name ?? "" }
                        SymbolIcon { anchors.centerIn: parent; width: 17; height: 17; visible: !slot.entry; name: "plus"; ink: "#8e8e93" }
                    }
                }
                Text {
                    anchors { top: key.bottom; topMargin: 5; left: parent.left; right: parent.right }
                    horizontalAlignment: Text.AlignHCenter
                    text: slot.entry?.name ?? Language.text("Ekle")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: slot.entry ? "#d5d5d9" : "#8e8e93"
                    font { family: page.panel.typeface; pixelSize: 11; weight: Font.Medium }
                }
            }
        }
    }
    PanelComboBox {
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
