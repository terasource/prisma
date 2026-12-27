pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: day
    required property var panel
    readonly property var log: typeof prizmaDay === "undefined" ? null : prizmaDay
    property bool weekly: false
    readonly property var week: Array.from(log?.week ?? [])
    readonly property var entries: Array.from((weekly ? log?.weekEntries : log?.entries) ?? [])
    readonly property int total: entries.reduce((sum, entry) => sum + entry.seconds, 0)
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
    spacing: Look.gap
    Component.onCompleted: {
        log?.refresh()
        panel.tokens?.refresh(false)
    }

    SectionHeading {
        panel: day.panel
        title: day.weekly ? Language.text("Hafta özeti") : Language.text("Gün özeti")
        Layout.fillWidth: true
        PanelButton {
            objectName: "dayWeekly"
            Layout.preferredHeight: 27
            text: day.weekly ? Language.text("Bugün") : Language.text("Son 7 gün")
            symbol: "calendar"
            iconSize: 12
            accent: day.panel.accent
            onClicked: day.weekly = !day.weekly
        }
        PanelButton {
            objectName: "dayLimits"
            visible: !!day.panel.timeLimits
            Layout.preferredHeight: 27
            text: Language.text("Sınırlar")
            onClicked: day.panel.mode = "limits"
        }
        PanelButton {
            objectName: "dayClear"
            visible: day.entries.length > 0
            Layout.preferredHeight: 27
            text: Language.text("Sıfırla")
            accent: day.panel.accent
            onClicked: day.log.clear(day.weekly)
        }
    }

    RowLayout {
        id: chart
        objectName: "weekChart"
        visible: day.weekly
        Layout.fillWidth: true
        Layout.fillHeight: false
        Layout.preferredHeight: 96
        Layout.maximumHeight: 96
        spacing: 7
        readonly property int most: Math.max(1, ...day.week.map(entry => entry.seconds))
        Repeater {
            model: day.weekly ? day.week : []
            Item {
                id: column
                required property var modelData
                required property int index
                readonly property bool today: index === day.week.length - 1
                Layout.fillWidth: true
                Layout.fillHeight: true
                HoverHandler { id: columnHover }
                PanelToolTip {
                    parent: column
                    text: Language.locale().toString(new Date(column.modelData.date + "T12:00:00"), "d MMMM dddd") + " · "
                        + day.panel.durationText(column.modelData.seconds)
                    visible: columnHover.hovered
                }
                Text {
                    id: amount
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: stick.top; bottomMargin: 3 }
                    visible: column.modelData.seconds >= 60
                    text: column.modelData.seconds >= 3600 ? Language.locale().toString(column.modelData.seconds / 3600, "f", 1) : "<1"
                    color: column.today || columnHover.hovered ? day.panel.ink : day.panel.muted
                    font { family: day.panel.typeface; pixelSize: Look.type(10); weight: Font.DemiBold }
                }
                Rectangle {
                    id: stick
                    anchors { left: parent.left; right: parent.right; bottom: dayName.top; bottomMargin: 5; leftMargin: 5; rightMargin: 5 }
                    height: Math.max(2, (parent.height - 38) * column.modelData.seconds / chart.most)
                    radius: Math.min(4, height / 2)
                    color: column.modelData.seconds < 1 ? "#1effffff" : column.today ? day.panel.accent
                        : Qt.alpha(day.panel.accent, columnHover.hovered ? 0.65 : 0.42)
                }
                Text {
                    id: dayName
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                    text: Language.locale().toString(new Date(column.modelData.date + "T12:00:00"), "ddd")
                    color: column.today ? day.panel.ink : day.panel.muted
                    font { family: day.panel.typeface; pixelSize: Look.type(10) }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 7
        Repeater {
            model: [
                { name: "dayTotal", symbol: "timer", value: day.panel.durationText(day.total), label: day.weekly ? Language.text("son 7 günde") : Language.text("ekran başında") },
                { name: "dayTokens", symbol: "tokens", label: day.weekly ? Language.text("AI token, bugün") : Language.text("AI token"),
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
                            font { family: day.panel.typeface; pixelSize: Look.type(16); weight: Font.DemiBold }
                        }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: tile.modelData.label
                            color: day.panel.muted
                            font { family: day.panel.typeface; pixelSize: Look.type(10) }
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
                readonly property real tokens: day.weekly ? 0 : day.projectTokens[modelData.project] ?? 0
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
                            font { family: day.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                        }
                        Text {
                            visible: row.tokens > 0
                            text: day.panel.shortTokens(row.tokens) + " token"
                            color: day.panel.muted
                            font { family: day.panel.typeface; pixelSize: Look.type(10) }
                        }
                        Text {
                            text: day.panel.durationText(row.modelData.seconds)
                            color: day.panel.ink
                            font { family: day.panel.typeface; pixelSize: Look.captionSize }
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
            text: Language.text("Yalnız proje ve uygulama adı ile süre, bu bilgisayarda, son yedi gün için tutulur.")
            color: day.panel.muted
            font { family: day.panel.typeface; pixelSize: Look.type(10) }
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
