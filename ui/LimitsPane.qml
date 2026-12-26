pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// Daily times for programs and sites. The island tells when one is used up.
ColumnLayout {
    id: page
    required property var panel
    readonly property var source: panel.timeLimits
    readonly property var rules: Array.from(source?.rules ?? [])
    readonly property var used: {
        const seen = new Set()
        return Array.from(panel.dayLog?.entries ?? []).filter(row => row.app && !seen.has(row.app) && seen.add(row.app))
            .map(row => ({ app: row.app, name: desktop.windowApp?.("", row.app)?.name || row.app }))
            .filter(row => !rules.some(rule => rule.app === row.app))
    }
    spacing: 9
    function focusSearch() { name.forceActiveFocus() }
    Component.onCompleted: { source?.refresh(); panel.dayLog?.refresh() }
    function add() { if (name.text.trim()) { source.set(name.text.trim(), "", 60); name.clear() } }

    SectionHeading {
        panel: page.panel
        title: Language.text("Süre sınırları")
        Layout.fillWidth: true
        PanelButton { Layout.preferredHeight: 28; text: Language.text("Gün özeti"); onClicked: page.panel.mode = "day" }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 7
        PanelTextField {
            id: name
            objectName: "limitName"
            Layout.fillWidth: true
            maximumLength: 40
            placeholderText: Language.text("Site ya da uygulama: YouTube")
            Accessible.name: placeholderText
            onAccepted: page.add()
        }
        PanelButton { objectName: "limitAdd"; Layout.preferredHeight: 34; text: Language.text("Ekle"); selected: name.text.trim() !== ""; enabled: name.text.trim() !== ""; onClicked: page.add() }
    }
    PanelComboBox {
        objectName: "limitApps"
        Layout.fillWidth: true
        visible: page.used.length > 0
        model: page.used
        textRole: "name"
        displayText: Language.text("Bugün açtıklarından seç")
        onActivated: index => { const row = page.used[index]; page.source.set(row.name, row.app, 60) }
    }
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        ListView {
            id: list
            anchors.fill: parent
            clip: true
            spacing: 6
            model: page.rules
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property real share: modelData.seconds / 60 / modelData.minutes
                width: ListView.view.width
                height: 62
                radius: Look.corner(15)
                color: Look.card
                function change(amount) { page.source.set(modelData.name, modelData.app, Math.max(5, modelData.minutes + amount)) }
                RowLayout {
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 13; rightMargin: 7; topMargin: 7 }
                    spacing: 2
                    Column {
                        Layout.fillWidth: true
                        Text { width: parent.width; text: row.modelData.name; textFormat: Text.PlainText; elide: Text.ElideRight; color: page.panel.ink; font { family: page.panel.typeface; pixelSize: Look.type(13); weight: Font.DemiBold } }
                        Text { width: parent.width; elide: Text.ElideRight; text: Language.text("%1 kullanıldı").arg(page.panel.durationText(row.modelData.seconds)); color: Look.quiet; font { family: page.panel.typeface; pixelSize: Look.type(10) } }
                    }
                    PanelButton { objectName: "limitLess"; Layout.preferredWidth: 28; Layout.preferredHeight: 28; iconOnly: true; symbol: "minus"; iconSize: 13; tipEnabled: false; text: Language.text("Azalt"); onClicked: row.change(row.modelData.minutes > 60 ? -30 : -15) }
                    Text { objectName: "limitMinutes"; Layout.preferredWidth: 74; horizontalAlignment: Text.AlignHCenter; text: page.panel.durationText(row.modelData.minutes * 60); color: page.panel.ink; font { family: page.panel.typeface; pixelSize: Look.type(12); weight: Font.DemiBold } }
                    PanelButton { objectName: "limitMore"; Layout.preferredWidth: 28; Layout.preferredHeight: 28; iconOnly: true; symbol: "plus"; iconSize: 13; tipEnabled: false; text: Language.text("Artır"); onClicked: row.change(row.modelData.minutes >= 60 ? 30 : 15) }
                    PanelButton { objectName: "limitDrop"; Layout.preferredWidth: 28; Layout.preferredHeight: 28; iconOnly: true; symbol: "trash"; iconSize: 14; iconInk: "#ff6961"; text: Language.text("Kaldır"); onClicked: page.source.set(row.modelData.name, row.modelData.app, 0) }
                }
                Rectangle {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 13; rightMargin: 13; bottomMargin: 9 }
                    height: 4; radius: 2; color: Look.chip
                    Rectangle { height: 4; radius: 2; width: parent.width * Math.min(1, row.share); color: row.share >= 1 ? "#ff453a" : row.share >= 0.8 ? "#ff9f0a" : "#30d158" }
                }
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: "timer"
            title: Language.text("Bir isim yaz. Günlük süresi dolunca ada haber verir, hiçbir şeyi kapatmaz.")
        }
    }
}
