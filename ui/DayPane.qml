pragma ComponentBehavior: Bound
import QtQuick
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: day
    required property var panel
    readonly property var log: typeof prizmaDay === "undefined" ? null : prizmaDay
    readonly property var entries: Array.from(log?.entries ?? [])
    readonly property int total: log?.seconds ?? 0
    readonly property var providers: Array.from(panel.tokens?.local ?? [])
    readonly property var projectTokens: {
        const found = {}
        for (const row of Array.from(panel.tokens?.projects ?? [])) {
            if (row.path) found[row.path] = row.input + row.output
        }
        return found
    }
    // Short visits are gathered in one line so they do not bury the day's real work.
    readonly property var rows: {
        const main = entries.filter((entry, index) => entry.seconds >= 60 && index < 8)
        const rest = entries.filter(entry => !main.includes(entry)).reduce((sum, entry) => sum + entry.seconds, 0)
        return rest >= 60 ? main.concat([{ app: "", project: "", name: Language.text("Diğer"), seconds: rest }]) : main
    }
    spacing: 8
    Component.onCompleted: {
        log?.refresh()
        panel.tokens?.refresh(false)
    }

    SectionHeading {
        panel: day.panel
        title: Language.text("Gün özeti")
        Layout.fillWidth: true
        PanelButton {
            objectName: "dayClear"
            visible: day.entries.length > 0
            Layout.preferredHeight: 27
            text: Language.text("Sıfırla")
            accent: day.panel.accent
            onClicked: day.log.clear()
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 7
        Repeater {
            model: [
                { name: "dayTotal", symbol: "timer", value: day.panel.durationText(day.total), label: Language.text("ekran başında") },
                { name: "dayTokens", symbol: "tokens", label: Language.text("AI token"),
                  value: day.panel.shortTokens(day.providers.reduce((sum, row) => sum + row.input + row.output, 0)) }
            ]
            PanelCard {
                id: tile
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 100
                Layout.preferredHeight: 54
                light: 0.35
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 9
                    IconBadge { Layout.preferredWidth: 30; Layout.preferredHeight: 30; symbol: tile.modelData.symbol }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            objectName: tile.modelData.name
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: tile.modelData.value
                            color: day.panel.ink
                            font { family: day.panel.typeface; pixelSize: 16; weight: Font.DemiBold }
                        }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: tile.modelData.label
                            color: day.panel.muted
                            font { family: day.panel.typeface; pixelSize: 10 }
                        }
                    }
                }
            }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        ListView {
            id: list
            objectName: "dayRows"
            anchors.fill: parent
            clip: true
            spacing: 9
            model: day.rows
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: RowLayout {
                id: row
                required property var modelData
                readonly property real tokens: day.projectTokens[modelData.project] ?? 0
                width: ListView.view.width - 8
                spacing: 10
                AppBadge {
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 22
                    app: row.modelData.app
                    symbol: row.modelData.project ? "folder" : "windows"
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 5
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            objectName: "dayRowName"
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            text: row.modelData.name || desktop.windowApp?.("", row.modelData.app)?.name || row.modelData.app
                            color: day.panel.ink
                            font { family: day.panel.typeface; pixelSize: 12; weight: Font.DemiBold }
                        }
                        Text {
                            visible: row.tokens > 0
                            text: day.panel.shortTokens(row.tokens) + " token"
                            color: day.panel.muted
                            font { family: day.panel.typeface; pixelSize: 10 }
                        }
                        Text {
                            text: day.panel.durationText(row.modelData.seconds)
                            color: day.panel.ink
                            font { family: day.panel.typeface; pixelSize: 11 }
                        }
                    }
                    GlowBar {
                        Layout.fillWidth: true
                        tone: row.modelData.project ? day.panel.accent : Qt.alpha(day.panel.accent, 0.55)
                        progress: row.modelData.seconds / Math.max(1, day.entries[0]?.seconds ?? 1)
                    }
                }
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: "timer"
            title: day.log?.enabled ? Language.text("Süreler birkaç dakika içinde burada görünür.") : Language.text("Süre tutma kapalı.")
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: Language.text("Yalnız proje ve uygulama adı ile süre, bu bilgisayarda, bugün için tutulur.")
            color: day.panel.muted
            font { family: day.panel.typeface; pixelSize: 10 }
        }
        PanelSwitch {
            objectName: "dayLogSwitch"
            Layout.preferredWidth: 38
            Layout.minimumWidth: 38
            Accessible.name: Language.text("Süre tut")
            enabled: !!day.log
            checked: day.log?.enabled ?? false
            onToggled: day.log.enabled = checked
        }
    }
}
