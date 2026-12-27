pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "."
import "Language.js" as Language

ColumnLayout {
    id: pane
    objectName: "stashPane"
    required property var panel
    required property var tools
    readonly property bool available: !panel.safeMode && tools?.stashAvailable === true
    readonly property var rows: available ? Array.from(tools.stashEntries ?? []) : []
    spacing: Look.gap
    property string feedback: ""

    function addFiles(urls) {
        if (!available) return 0
        const count = tools.addStashFiles(urls)
        feedback = count ? "+" + count : Language.text("Geçici rafa eklenmedi")
        return count
    }

    FileDialog {
        id: picker
        title: Language.text("Dosya seç")
        fileMode: FileDialog.OpenFiles
        onAccepted: pane.addFiles(selectedFiles)
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Look.unit
        Text {
            Layout.fillWidth: true
            text: Language.text("Geçici raf") + " · " + pane.rows.length + "/24"
            font { family: Look.family; pixelSize: Look.headingSize; weight: Font.DemiBold }
            color: Look.ink
            elide: Text.ElideRight
        }
        PanelButton {
            iconOnly: true; symbol: "folder"
            text: Language.text("Dosya rafı")
            tipEnabled: true
            Layout.preferredWidth: Look.controlHeight
            Layout.preferredHeight: Look.controlHeight
            onClicked: pane.panel.toggle("tools", true)
        }
        PanelButton {
            objectName: "stashClear"
            iconOnly: true; symbol: "trash"
            text: Language.text("Geçici rafı temizle")
            tipEnabled: true
            enabled: pane.available && pane.rows.length > 0
            Layout.preferredWidth: Look.controlHeight
            Layout.preferredHeight: Look.controlHeight
            onClicked: { pane.tools.clearStash(); pane.feedback = "" }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 58
        visible: pane.available
        radius: Look.cardRadius
        color: drop.containsDrag ? Qt.tint(Look.card, Qt.alpha(pane.panel.accent, 0.20)) : Look.card
        border.width: 1
        border.color: drop.containsDrag ? pane.panel.accent : Look.hairline
        RowLayout {
            anchors.fill: parent
            anchors.margins: Look.gap
            spacing: Look.gap
            SymbolIcon { name: "download"; ink: pane.panel.accent; Layout.preferredHeight: 20; Layout.preferredWidth: 20 }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Look.unit
                Text {
                    Layout.fillWidth: true
                    text: Language.text("Dosyaları adaya sürükle veya seç")
                    font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium }
                    color: Look.ink
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: pane.feedback || Language.text("Dosyalar taşınmaz · 10 dakika")
                    font { family: Look.family; pixelSize: Look.captionSize }
                    color: Look.quiet
                    elide: Text.ElideRight
                }
            }
            PanelButton {
                objectName: "stashChoose"
                iconOnly: true; symbol: "plus"; text: Language.text("Dosya seç")
                tipEnabled: true
                Layout.preferredWidth: Look.controlHeight
                Layout.preferredHeight: Look.controlHeight
                onClicked: picker.open()
            }
        }
        DropArea {
            id: drop
            anchors.fill: parent
            enabled: pane.available
            onEntered: drag => { drag.accepted = drag.hasUrls && (drag.supportedActions & Qt.CopyAction) !== 0 && Array.from(drag.urls).some(url => String(url).startsWith("file:///")) }
            onDropped: event => { if (event.hasUrls && (event.supportedActions & Qt.CopyAction) && pane.addFiles(event.urls)) event.accept(Qt.CopyAction) }
        }
    }

    ListView {
        id: list
        objectName: "stashList"
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 80
        clip: true
        spacing: Look.unit
        model: pane.rows
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            objectName: "stashRow" + index
            width: ListView.view.width - (list.contentHeight > list.height ? 8 : 0)
            height: 48
            radius: Look.cardRadius
            color: Look.card
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Look.gap; anchors.rightMargin: Look.unit
                spacing: Look.unit
                PanelButton {
                    id: grab
                    objectName: "stashCopy" + row.index
                    property string dragUri: ""
                    Layout.fillWidth: true
                    Layout.minimumWidth: 32
                    Layout.preferredHeight: 44
                    plain: true
                    enabled: pane.available && row.modelData.available
                    text: row.modelData.name
                    Accessible.name: text + " · " + Language.text("Sürükle veya panoya kopyala")
                    contentItem: RowLayout {
                        spacing: Look.gap
                        SymbolIcon { name: "folder"; ink: pane.panel.accent; Layout.preferredWidth: 19; Layout.preferredHeight: 19 }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true; text: row.modelData.name
                                textFormat: Text.PlainText; elide: Text.ElideRight
                                font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
                                color: Look.ink
                            }
                            Text {
                                Layout.fillWidth: true
                                text: row.modelData.available ? (row.modelData.kept ? Language.text("Oturum sonuna kadar tut") : Language.text("Sürükle veya panoya kopyala")) : Language.text("Dosya artık erişilemiyor")
                                font { family: Look.family; pixelSize: Look.captionSize }
                                color: Look.quiet; elide: Text.ElideRight
                            }
                        }
                    }
                    onClicked: if (pane.tools.copyStashEntry(row.modelData.id)) pane.feedback = Language.text("Panoya alındı")
                    Drag.active: carry.active && dragUri !== "" && pane.available
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction
                    Drag.mimeData: ({ "text/uri-list": dragUri + "\r\n" })
                    Drag.hotSpot: Qt.point(20, 20)
                    DragHandler {
                        id: carry
                        target: null
                        enabled: grab.enabled
                        onActiveChanged: grab.dragUri = active && pane.available ? pane.tools.stashDragUri(row.modelData.id) : ""
                    }
                }
                PanelButton {
                    objectName: "stashKeep" + row.index
                    enabled: pane.available
                    iconOnly: true; symbol: "pin"; selected: row.modelData.kept
                    text: Language.text(row.modelData.kept ? "10 dakika sonra bırak" : "Oturum sonuna kadar tut")
                    tipEnabled: true
                    Accessible.checkable: true
                    Accessible.checked: row.modelData.kept
                    Layout.preferredHeight: Look.controlHeight
                    Layout.preferredWidth: Look.controlHeight
                    onClicked: pane.tools.keepStashEntry(row.modelData.id, !row.modelData.kept)
                }
                PanelButton {
                    objectName: "stashRemove" + row.index
                    enabled: pane.available
                    iconOnly: true; symbol: "close"; text: Language.text("Kaldır")
                    tipEnabled: true
                    Layout.preferredHeight: Look.controlHeight
                    Layout.preferredWidth: Look.controlHeight
                    onClicked: pane.tools.removeStashEntry(row.modelData.id)
                }
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: "folder"
            title: Language.text(pane.available ? "Geçici raf boş" : "Geçici raf özel modda kapalı")
        }
    }
}
