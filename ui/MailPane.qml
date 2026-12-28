pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."
import "Language.js" as Language

ColumnLayout {
    id: pane
    objectName: "mailPane"
    required property var panel
    readonly property var activity: panel.mailActivity
    readonly property bool blocked: activity.blocked
    readonly property var filtered: {
        const query = search.text.trim().toLocaleLowerCase()
        const groups = new Map()
        for (const row of activity.rows) {
            if (query && ![row.group, row.source, row.summary].join(" ").toLocaleLowerCase().includes(query)) continue
            if (!groups.has(row.group)) groups.set(row.group, [])
            groups.get(row.group).push(row)
        }
        const result = []
        for (const entries of groups.values()) {
            for (let i = 0; i < entries.length; ++i)
                result.push(Object.assign({}, entries[i], {head: i === 0, groupSize: entries.length}))
        }
        return result
    }
    readonly property int mailCount: filtered.length
    readonly property int groupCount: filtered.filter(row => row.head).length
    property string actionError: ""
    onBlockedChanged: if (blocked) { search.clear(); actionError = "" }
    spacing: Look.gap
    function openNotice(key) {
        if (blocked || panel.mode !== "mail") return
        if (activity.open(key)) panel.mode = ""
        else actionError = Language.text("Bildirim açılamadı.")
    }
    function dismissNotice(key) { if (!blocked && panel.mode === "mail") activity.dismiss(key) }

    component Label: Text {
        textFormat: Text.PlainText
        color: Look.ink
        font { family: Look.family; pixelSize: Look.bodySize; weight: Font.Medium }
        elide: Text.ElideRight
    }

    RowLayout {
        Layout.fillWidth: true
        PanelButton {
            symbol: "back"; iconOnly: true; text: Language.text("Geri")
            Layout.preferredWidth: 30; Layout.preferredHeight: 30
            onClicked: pane.panel.toggle("dashboard", true)
        }
        ColumnLayout {
            Layout.fillWidth: true; spacing: 0
            Label { Layout.fillWidth: true; text: Language.text("Posta etkinliği"); font.pixelSize: Look.headingSize; font.weight: Font.DemiBold }
            Label { Layout.fillWidth: true; text: Language.text("Masaüstü bildirimleri · gelen kutusu değil"); color: Look.quiet; font.pixelSize: Look.captionSize }
        }
        PanelButton {
            objectName: "mailClear"
            text: Language.text("Etkinliği temizle")
            symbol: "trash"; iconOnly: true
            enabled: !pane.blocked && pane.activity.rows.length > 0
            Layout.preferredWidth: 30; Layout.preferredHeight: 30
            onClicked: pane.activity.clear()
        }
    }
    PanelTextField {
        id: search
        objectName: "mailSearch"
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        enabled: !pane.blocked
        placeholderText: Language.text("Kaynak veya başlık ara")
        maximumLength: 120
        onTextChanged: pane.actionError = ""
    }
    PanelButton {
        visible: !pane.blocked && pane.panel.nativeHub?.canListen === true && !pane.panel.nativeHub?.listening
        Layout.fillWidth: true; Layout.preferredHeight: 30
        text: Language.text("Bildirim geçmişini aç")
        symbol: "bell"
        onClicked: { pane.panel.sessionHistory = true; pane.panel.toggle("sessions", true) }
    }

    ListView {
        id: list
        objectName: "mailList"
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 48
        clip: true
        spacing: Look.unit
        model: pane.filtered
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: Item {
            id: row
            required property var modelData
            width: Math.max(0, list.width - 6)
            height: modelData.head ? 82 : 56
            ColumnLayout {
                anchors.fill: parent; spacing: 4
                RowLayout {
                    visible: row.modelData.head
                    Layout.fillWidth: true
                    Layout.preferredHeight: 20
                    Label {
                        Layout.fillWidth: true
                        text: row.modelData.group
                        font.pixelSize: Look.captionSize
                        font.weight: Font.DemiBold
                        color: Look.soft
                    }
                    Label { text: String(row.modelData.groupSize); color: Look.quiet; font.pixelSize: Look.captionSize }
                }
                PanelCard {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: Look.gap
                        spacing: Look.unit
                        IconBadge { symbol: "bell"; Layout.preferredWidth: 30; Layout.preferredHeight: 30 }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 2
                            Label {
                                Layout.fillWidth: true
                                text: row.modelData.summary || Language.text("Posta bildirimi")
                            }
                            Label {
                                Layout.fillWidth: true
                                font.pixelSize: Look.captionSize; color: Look.quiet
                                text: Language.locale().toString(new Date(row.modelData.at), "d MMM · hh:mm")
                                      + (!row.modelData.actionable ? " · " + Language.text("Kaynağa gidilemiyor") : "")
                            }
                        }
                        PanelButton {
                            objectName: "mailOpen"
                            text: Language.text("Kaynağa git"); symbol: "arrow"; iconOnly: true
                            enabled: !pane.blocked && row.modelData.actionable
                            Layout.preferredWidth: 30; Layout.preferredHeight: 30
                            onClicked: pane.openNotice(row.modelData.key)
                        }
                        PanelButton {
                            objectName: "mailDismiss"
                            text: Language.text("Prisma'dan kaldır"); symbol: "close"; iconOnly: true
                            enabled: !pane.blocked
                            Layout.preferredWidth: 30; Layout.preferredHeight: 30
                            onClicked: pane.dismissNotice(row.modelData.key)
                        }
                    }
                }
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: "bell"
            title: pane.blocked ? Language.text("Özel modda posta etkinliği gizli")
                   : search.text.trim() ? Language.text("Eşleşen bildirim yok")
                   : Language.text("Posta bildirimi yok")
            hint: pane.blocked ? Language.text("Özel veya sunum modundan çık.")
                  : pane.panel.nativeShell && pane.panel.nativeHub?.canListen !== true
                  ? Language.text("Bu platformda posta bildirimleri kullanılamıyor.")
                  : Language.text("Tanımlı posta uygulamalarının masaüstü bildirimleri burada görünür.")
        }
    }
    Label {
        Layout.fillWidth: true
        visible: pane.actionError !== ""
        color: "#ffad9d"; text: pane.actionError
    }
    Label {
        Layout.fillWidth: true
        color: Look.quiet
        font.pixelSize: Look.captionSize
        text: Language.text("Kaldırma yalnızca bu görünümü etkiler.")
    }
}
