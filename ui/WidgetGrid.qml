pragma ComponentBehavior: Bound
import QtQuick
import "."
import QtQuick.Shapes
import "Language.js" as Language
import "OverviewCards.js" as OverviewCards
import QtQuick.Controls

// Date, focus timer, weather and load: four cards around one bell.
Item {
    id: grid
    required property var panel
    readonly property var weather: panel.overview?.weather ?? ({})
    objectName: "overviewBuiltinGrid"
    readonly property real cell: (width - 9) / 2
    readonly property var visibleIds: panel.overviewShownCards ?? OverviewCards.shown(null)
    readonly property bool originalLayout: visibleIds.length === 4
    readonly property real cardsHeight: visibleIds.length ? Math.ceil(visibleIds.length / 2) * 113.5 - 9 : 0
    signal cityWanted()
    readonly property bool night: panel.clock.getHours() < 7 || panel.clock.getHours() >= 20
    implicitHeight: cardsHeight

    component Card: Button {
        id: card
        property string stain: ""
        required property string cardId
        readonly property var placement: OverviewCards.slot(grid.visibleIds, cardId)
        visible: placement !== null
        x: placement ? placement.column * (grid.cell + 9) : 0
        y: placement ? placement.row * 113.5 : 0
        width: placement?.span === 2 ? grid.width : grid.cell
        height: 104.5
        padding: 0
        hoverEnabled: true
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: PanelCard { radius: Look.corner(18); stain: card.stain; hovered: card.hovered; focused: card.visualFocus }
    }
    component Label: Text {
        color: "#f5f5f7"
        elide: Text.ElideRight
        font { family: grid.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
    }

    Card {
        objectName: "widgetDate"
        cardId: "date"
        stain: "rust"
        Accessible.name: Language.text("Takvim")
        onClicked: grid.panel.toggle("calendar", true)
        contentItem: Item {
            readonly property var today: grid.panel.clock
            readonly property int weekday: (today.getDay() + 6) % 7
            id: dates
            Label { id: dayNumber; x: 14; y: 8; text: dates.today.getDate(); font.pixelSize: Look.type(27); font.weight: Look.heavy }
            Column {
                anchors { left: dayNumber.right; leftMargin: 8; verticalCenter: dayNumber.verticalCenter }
                Label { text: Language.locale().toString(dates.today, "ddd").toLocaleUpperCase(); font.pixelSize: Look.captionSize; font.weight: Font.Bold; color: Look.stained ? "#ffd9cf" : "#ff6961" }
                Label { text: Language.locale().toString(dates.today, "MMM").toLocaleUpperCase(); font.pixelSize: Look.captionSize; color: Look.quiet }
            }
            Label {
                anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 14 }
                color: Look.quiet
                font.pixelSize: Look.captionSize
                text: {
                    const day = new Date(dates.today)
                    day.setHours(0, 0, 0, 0)
                    day.setDate(day.getDate() + 3 - (day.getDay() + 6) % 7)
                    const first = new Date(day.getFullYear(), 0, 4)
                    return Language.text("%1. hafta").arg(1 + Math.round(((day - first) / 86400000 - 3 + (first.getDay() + 6) % 7) / 7))
                }
            }
            Row {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 9; rightMargin: 9; bottomMargin: 9 }
                Repeater {
                    model: 7
                    Rectangle {
                        id: column
                        required property int index
                        readonly property bool now: index === dates.weekday
                        readonly property date day: new Date(dates.today.getFullYear(), dates.today.getMonth(), dates.today.getDate() - dates.weekday + index)
                        width: parent.width / 7
                        height: 38
                        radius: Look.corner(10)
                        color: now ? (Look.stained ? "#c9553c" : Look.dottedTabs ? "#ff453a" : "#40ffffff") : "transparent"
                        Column {
                            anchors.centerIn: parent
                            spacing: 2
                            Label { anchors.horizontalCenter: parent.horizontalCenter; text: Language.locale().toString(column.day, "ddd").charAt(0); font.pixelSize: Look.type(10); color: column.now ? "#ffffff" : Look.faint }
                            Label { anchors.horizontalCenter: parent.horizontalCenter; text: column.day.getDate(); font.pixelSize: Look.captionSize; color: column.index > 4 && !column.now ? Look.quiet : "#ffffff" }
                        }
                    }
                }
            }
        }
    }

    Card {
        objectName: "widgetFocus"
        cardId: "focus"
        stain: "ochre"
        Accessible.name: Language.text("Odak sayacı")
        onClicked: grid.panel.toggle("focus", true)
        contentItem: Item {
            Shape {
                id: ring
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 70; height: 70
                preferredRendererType: Shape.CurveRenderer
                readonly property real share: grid.panel.remainingSeconds / Math.max(1, grid.panel.timerMinutes * 60)
                ShapePath {
                    strokeWidth: 5; strokeColor: "#39393c"; fillColor: "transparent"
                    PathAngleArc { centerX: 35; centerY: 35; radiusX: 31; radiusY: 31; startAngle: 0; sweepAngle: 360 }
                }
                ShapePath {
                    strokeWidth: 5; strokeColor: grid.panel.timerRunning ? "#ff9f0a" : "#66ff9f0a"; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: 35; centerY: 35; radiusX: 31; radiusY: 31; startAngle: -90; sweepAngle: Math.max(0.1, 360 * Math.min(1, ring.share)) }
                }
                Label { anchors.centerIn: parent; text: grid.panel.timerText; font.pixelSize: Look.type(13); font.weight: Font.Bold; font.features: ({ "tnum": 1 }) }
            }
            Column {
                anchors { left: ring.right; leftMargin: 13; right: parent.right; rightMargin: 8; top: parent.top; topMargin: 13 }
                spacing: 1
                Label { width: parent.width; text: Language.text("Odak"); font.pixelSize: Look.type(13) }
                Label { width: parent.width; text: grid.panel.timerMinutes + Language.text(" dk"); color: Look.quiet }
            }
            Row {
                anchors { left: ring.right; leftMargin: 11; bottom: parent.bottom; bottomMargin: 13 }
                spacing: 6
                component Round: PanelButton { width: 29; height: 29; iconOnly: true; quiet: false; iconSize: 14; ground: Look.chip }
                Round {
                    objectName: "widgetTimerToggle"
                    text: grid.panel.timerRunning ? Language.text("Duraklat") : Language.text("Başlat")
                    symbol: grid.panel.timerRunning ? "pause-filled" : "play-filled"
                    iconSize: 13
                    selected: true
                    onClicked: grid.panel.toggleTimer()
                }
                Round { symbol: "minus"; text: "-5"; tipEnabled: false; enabled: !grid.panel.timerRunning && grid.panel.timerMinutes > 5; onClicked: grid.panel.selectTime(grid.panel.timerMinutes - 5) }
                Round { symbol: "plus"; text: "+5"; tipEnabled: false; enabled: !grid.panel.timerRunning && grid.panel.timerMinutes < 180; onClicked: grid.panel.selectTime(grid.panel.timerMinutes + 5) }
            }
        }
    }

    Card {
        objectName: "widgetWeather"
        cardId: "weather"
        stain: "navy"
        readonly property bool known: grid.weather.temperature !== undefined
        Accessible.name: Language.text("Hava durumu")
        background: Rectangle {
            id: sky
            readonly property bool dull: /Yağ|Sağanak|Gök|Sis|rain|storm|fog/i.test(grid.weather.condition ?? "")
            radius: Look.corner(18)
            gradient: Gradient {
                GradientStop { position: 0; color: grid.night ? "#1b2350" : sky.dull ? "#3d5068" : "#1f6fc4" }
                GradientStop { position: 1; color: grid.night ? "#3a2f6b" : sky.dull ? "#263445" : "#4aa3df" }
            }
            border.width: parent?.visualFocus ? 1.5 : 0
            border.color: "#f2f1ec"
        }
        onClicked: grid.cityWanted()
        contentItem: Item {
            Label { x: 14; y: 10; text: grid.weather.temperature !== undefined ? grid.weather.temperature + "°" : "—"; font.pixelSize: Look.type(26); font.weight: Look.heavy }
            WeatherArt { anchors { right: parent.right; rightMargin: 12; top: parent.top; topMargin: 9 } width: 40; height: 40; condition: grid.weather.condition ?? ""; night: grid.night }
            Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14; bottomMargin: 34 } height: 1; color: "#33ffffff" }
            Label {
                anchors { left: parent.left; leftMargin: 14; right: highLow.left; rightMargin: 6; bottom: parent.bottom; bottomMargin: 11 }
                text: grid.weather.condition || grid.weather.city || Language.text("Şehir seç")
                color: "#d8e2f2"
            }
            Label {
                id: highLow
                anchors { right: parent.right; rightMargin: 14; bottom: parent.bottom; bottomMargin: 11 }
                visible: grid.weather.high !== undefined
                text: grid.weather.high === undefined ? "" : "↑" + grid.weather.high + "°  ↓" + grid.weather.low + "°"
                font.pixelSize: Look.captionSize
            }
        }
    }

    Card {
        objectName: "widgetLoad"
        cardId: "load"
        stain: "teal"
        Accessible.name: Language.text("Sistem")
        onClicked: grid.panel.showMetrics("overview")
        contentItem: Item {
            id: load
            readonly property var m: grid.panel.metrics
            Column {
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 13; rightMargin: 12; topMargin: 10 }
                spacing: 3
                Repeater {
                    model: [
                        { key: "cpu", name: "CPU", tone: "#32ade6", heat: load.m.cpuTemp ?? -1 },
                        { key: "gpu", name: "GPU", tone: "#a970ff", heat: load.m.gpuTemp ?? -1 },
                        { key: "memory", name: "RAM", tone: "#ff9f0a", heat: -1 }
                    ]
                    Item {
                        id: line
                        required property var modelData
                        readonly property var past: grid.panel.metricsPast.map(entry => entry[modelData.key])
                        readonly property int value: load.m[modelData.key] ?? -1
                        width: parent.width
                        height: 18
                        Label { anchors.verticalCenter: parent.verticalCenter; text: line.modelData.name; font.pixelSize: Look.captionSize; color: Look.soft }
                        Shape {
                            x: 36
                            width: parent.width - 36 - 76
                            height: parent.height
                            preferredRendererType: Shape.CurveRenderer
                            visible: line.value >= 0
                            ShapePath {
                                strokeColor: line.modelData.tone; strokeWidth: 1.7; fillColor: "transparent"
                                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                PathPolyline {
                                    path: {
                                        const values = line.past.length > 1 ? line.past : [line.value, line.value]
                                        const wide = Math.max(1, line.width - 116)
                                        return values.map((value, index) => Qt.point(index * wide / (values.length - 1), 15 - 12 * Math.max(0, Math.min(100, value)) / 100))
                                    }
                                }
                            }
                        }
                        Label { anchors { right: heat.left; verticalCenter: parent.verticalCenter } text: line.value >= 0 ? line.value + "%" : "—"; font.pixelSize: Look.captionSize; font.features: ({ "tnum": 1 }) }
                        Label { id: heat; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 32; horizontalAlignment: Text.AlignRight; text: line.modelData.heat >= 0 ? Math.round(line.modelData.heat) + "°" : ""; font.pixelSize: Look.captionSize; font.features: ({ "tnum": 1 }) }
                    }
                }
            }
            component Speed: Label { color: Look.soft; font.pixelSize: Look.type(10); font.features: ({ "tnum": 1 }) }
            Speed { anchors { left: parent.left; leftMargin: 13; bottom: parent.bottom; bottomMargin: 8 } text: (load.m.rxBytesPerSecond ?? -1) >= 0 ? "↓ " + Language.locale().formattedDataSize(load.m.rxBytesPerSecond, 0) + "/s" : "" }
            Speed { anchors { right: parent.right; rightMargin: 13; bottom: parent.bottom; bottomMargin: 8 } text: (load.m.txBytesPerSecond ?? -1) >= 0 ? "↑ " + Language.locale().formattedDataSize(load.m.txBytesPerSecond, 0) + "/s" : "" }
        }
    }

    Button {
        id: bell
        objectName: "widgetBell"
        visible: grid.originalLayout
        anchors.centerIn: parent
        width: 44; height: 44
        padding: 0
        hoverEnabled: true
        Accessible.name: Language.text("Bildirimler")
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        onClicked: { grid.panel.sessionHistory = true; grid.panel.toggle("sessions", true) }
        background: Rectangle { radius: Look.round(22); color: Qt.tint(Look.ground, bell.hovered ? Look.pressed : Look.raised); border.width: bell.visualFocus ? 1.5 : Look.frosted ? 0 : 4; border.color: bell.visualFocus ? Look.ink : Look.ground }
        contentItem: Item { SymbolIcon { anchors.centerIn: parent; width: 17; height: 17; name: "bell"; ink: Look.stained ? "#ffffff" : "#ff6961" } }
    }
}
