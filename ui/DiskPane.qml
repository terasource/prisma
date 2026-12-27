pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// What fills the disk. Files go to the trash only on a click, and the trash is emptied only on a second one.
ColumnLayout {
    id: page
    required property var panel
    readonly property var source: panel.disk
    readonly property var state: source?.state ?? ({})
    readonly property bool known: state.total > 0
    property string tab: "large"
    property bool certain: false
    spacing: 9
    function size(bytes) { return Language.locale().formattedDataSize(bytes ?? 0, 1, Locale.DataSizeSIFormat) }
    Component.onCompleted: source?.look()
    Timer { running: page.certain; interval: 5000; onTriggered: page.certain = false }

    SectionHeading {
        panel: page.panel
        title: Language.text("Disk temizliği")
        Layout.fillWidth: true
        PanelButton {
            Layout.preferredHeight: 28
            text: page.source?.busy ? Language.text("Bakılıyor…") : Language.text("Yeniden bak")
            enabled: !!page.source && !page.source.busy
            onClicked: page.source.look()
        }
    }
    PanelCard {
        Layout.fillWidth: true
        Layout.preferredHeight: 62
        Column {
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 13 }
            spacing: Look.gap
            Text {
                objectName: "diskFree"
                text: page.known ? Language.text("%1 boş, toplam %2").arg(page.size(page.state.free)).arg(page.size(page.state.total)) : Language.text("Bakılıyor…")
                color: page.panel.ink
                font { family: page.panel.typeface; pixelSize: Look.type(13); weight: Font.DemiBold }
            }
            Rectangle {
                width: parent.width; height: 6; radius: 3; color: Look.chip
                Rectangle { height: 6; radius: 3; width: page.known ? parent.width * (1 - page.state.free / page.state.total) : 0; color: page.known && page.state.free / page.state.total < 0.08 ? "#ff453a" : "#0a84ff" }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Look.gap
        PanelButton {
            objectName: "diskTrash"
            Layout.fillWidth: true; Layout.preferredWidth: 100; Layout.preferredHeight: 42
            symbol: "trash"; iconSize: 15; iconInk: "#ff453a"
            enabled: page.known && page.state.trash > 0 && !page.source.busy
            text: page.certain ? Language.text("Kalıcı silinsin mi?") : Language.text("Çöpü boşalt · %1").arg(page.size(page.state.trash))
            onClicked: { if (page.certain) page.source.emptyTrash(); page.certain = !page.certain }
        }
        PanelButton {
            objectName: "diskPackages"
            Layout.fillWidth: true; Layout.preferredWidth: 100; Layout.preferredHeight: 42
            symbol: "download"; iconSize: 15; iconInk: "#0a84ff"
            enabled: page.known && page.state.packages > 100000000
            text: Language.text("Eski paketler · %1").arg(page.size(page.state.packages))
            tipEnabled: true
            tipText: Language.text("Her paketin son iki sürümü kalır. Terminalde parolanı sorar.")
            onClicked: if (page.source.cleanPackages()) page.panel.mode = ""
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: [["large", Language.text("Büyük dosyalar")], ["old", Language.text("Eski indirilenler")], ["caches", Language.text("Önbellek")]]
            PanelButton {
                required property var modelData
                objectName: "diskTab-" + modelData[0]
                Layout.fillWidth: true; Layout.preferredWidth: 90; Layout.preferredHeight: 30
                text: modelData[1]
                selected: page.tab === modelData[0]
                onClicked: page.tab = modelData[0]
            }
        }
    }
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        ListView {
            id: list
            objectName: "diskList"
            anchors.fill: parent
            clip: true
            spacing: Look.unit
            model: Array.from(page.state[page.tab] ?? [])
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Rectangle {
                id: row
                required property var modelData
                width: ListView.view.width
                height: 44
                radius: Look.corner(13)
                color: rowHover.hovered ? Look.raised : Look.card
                HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: page.source.reveal(row.modelData.path) }
                Column {
                    anchors { left: parent.left; leftMargin: 13; right: amount.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    Text { width: parent.width; text: row.modelData.name; textFormat: Text.PlainText; elide: Text.ElideMiddle; color: page.panel.ink; font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold } }
                    Text { width: parent.width; text: row.modelData.place + " · " + Language.locale().toString(new Date(row.modelData.at), "d MMM yyyy"); textFormat: Text.PlainText; elide: Text.ElideMiddle; color: Look.quiet; font { family: page.panel.typeface; pixelSize: Look.type(10) } }
                }
                Text {
                    id: amount
                    anchors { right: bin.visible ? bin.left : parent.right; rightMargin: bin.visible ? 4 : 13; verticalCenter: parent.verticalCenter }
                    text: page.size(row.modelData.size)
                    color: "#d5d5d9"
                    font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold; features: ({ "tnum": 1 }) }
                }
                PanelButton {
                    id: bin
                    objectName: "diskBin"
                    visible: page.tab !== "caches"
                    anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    width: 32; height: 32
                    iconOnly: true; symbol: "trash"; iconSize: 15; iconInk: "#ff6961"
                    text: Language.text("Çöpe at")
                    onClicked: if (!page.source.discard(row.modelData.path)) page.panel.report(Language.text("Çöpe atılamadı."))
                }
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: page.source?.busy && !page.known ? "search" : "check"
            title: page.source?.busy && !page.known ? Language.text("Bakılıyor…") : page.tab === "large" ? Language.text("500 MB’tan büyük dosya yok.")
                : page.tab === "old" ? Language.text("Üç aydır dokunulmamış indirme yok.") : Language.text("Büyük önbellek yok.")
        }
    }
    Text {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: page.tab === "caches" ? Language.text("Programlar bunları yeniden oluşturur. Tıklayınca klasör açılır, silmek sana kalır.")
            : Language.text("Çöpe atılan dosya, çöp boşalınca yer açar.")
        color: Look.quiet
        font { family: page.panel.typeface; pixelSize: Look.type(10) }
    }
}
