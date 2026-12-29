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
    readonly property bool compactCards: Look.cloneLayout && Look.get("textSize") <= 100
    readonly property bool stackCards: Look.cloneLayout && width < 320
    readonly property int cardGap: compactCards ? 8 : 9
    readonly property real cardHeight: compactCards ? 72 : 104.5
    readonly property real cell: (width - cardGap) / 2
    readonly property var visibleIds: panel.overviewShownCards ?? OverviewCards.shown(null)
    readonly property bool originalLayout: visibleIds.length === 4 && !stackCards
    readonly property real cardsHeight: visibleIds.length ? Math.ceil(visibleIds.length / (stackCards ? 1 : 2)) * (cardHeight + cardGap) - cardGap : 0
    signal cityWanted()
    readonly property bool night: panel.clock.getHours() < 7 || panel.clock.getHours() >= 20
    implicitHeight: cardsHeight

    component Card: Button {
        id: card
        property string stain: ""
        required property string cardId
        readonly property int stackRow: grid.visibleIds.indexOf(cardId)
        readonly property var placement: grid.stackCards ? (stackRow < 0 ? null : {row: stackRow, column: 0, span: 2}) : OverviewCards.slot(grid.visibleIds, cardId)
        visible: placement !== null
        x: placement ? placement.column * (grid.cell + grid.cardGap) : 0
        y: placement ? placement.row * (grid.cardHeight + grid.cardGap) : 0
        width: placement?.span === 2 ? grid.width : grid.cell
        height: grid.cardHeight
        padding: 0
        hoverEnabled: true
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: PanelCard { radius: Look.corner(grid.compactCards ? 13 : 18); stain: card.stain; hovered: card.hovered; focused: card.visualFocus }
    }
    component Label: Text {
        color: grid.compactCards ? Look.ink : "#f5f5f7"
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
            Label { id: dayNumber; x: grid.compactCards ? 10 : 14; y: grid.compactCards ? 4 : 8; text: dates.today.getDate(); font.pixelSize: Look.type(grid.compactCards ? 24 : 27); font.weight: Look.heavy }
            Column {
                anchors { left: dayNumber.right; leftMargin: grid.compactCards ? 5 : 8; verticalCenter: dayNumber.verticalCenter }
                Label { text: Language.locale().toString(dates.today, "ddd").toLocaleUpperCase(); font.pixelSize: Look.captionSize; font.weight: Font.Bold; color: Look.stained ? "#ffd9cf" : "#ff6961" }
                Label { text: Language.locale().toString(dates.today, "MMM").toLocaleUpperCase(); font.pixelSize: Look.captionSize; color: Look.quiet }
            }
            Label {
                anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: grid.compactCards ? 8 : 14 }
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
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 9; rightMargin: 9; bottomMargin: grid.compactCards ? 4 : 9 }
                Repeater {
                    model: 7
                    Rectangle {
                        id: column
                        required property int index
                        readonly property bool now: index === dates.weekday
                        readonly property date day: new Date(dates.today.getFullYear(), dates.today.getMonth(), dates.today.getDate() - dates.weekday + index)
                        width: parent.width / 7
                        height: grid.compactCards ? 27 : 38
                        radius: Look.corner(10)
                        color: now ? (Look.stained ? "#c9553c" : Look.dottedTabs ? "#ff453a" : "#40ffffff") : "transparent"
                        Column {
                            anchors.centerIn: parent
                            spacing: grid.compactCards ? 0 : 2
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
                x: grid.compactCards ? 10 : 12
                anchors.verticalCenter: parent.verticalCenter
                width: grid.compactCards ? 52 : 70; height: width
                preferredRendererType: Shape.CurveRenderer
                readonly property real share: grid.panel.remainingSeconds / Math.max(1, grid.panel.timerMinutes * 60)
                ShapePath {
                    strokeWidth: 5; strokeColor: "#39393c"; fillColor: "transparent"
                    PathAngleArc { centerX: ring.width / 2; centerY: ring.height / 2; radiusX: (ring.width - 8) / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
                }
                ShapePath {
                    strokeWidth: 5; strokeColor: grid.panel.timerRunning ? "#ff9f0a" : "#66ff9f0a"; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathAngleArc { centerX: ring.width / 2; centerY: ring.height / 2; radiusX: (ring.width - 8) / 2; radiusY: radiusX; startAngle: -90; sweepAngle: Math.max(0.1, 360 * Math.min(1, ring.share)) }
                }
                Label { anchors.centerIn: parent; text: grid.panel.timerText; font.pixelSize: Look.type(grid.compactCards ? 11 : 13); font.weight: Font.Bold; font.features: ({ "tnum": 1 }) }
            }
            Column {
                anchors { left: ring.right; leftMargin: grid.compactCards ? 9 : 13; right: parent.right; rightMargin: 8; top: parent.top; topMargin: grid.compactCards ? 7 : 13 }
                spacing: 1
                Label { width: parent.width; text: Language.text("Odak"); font.pixelSize: Look.type(grid.compactCards ? 12 : 13) }
                Label { width: parent.width; text: grid.panel.timerMinutes + Language.text(" dk"); color: Look.quiet }
            }
            Row {
                anchors { left: ring.right; leftMargin: grid.compactCards ? 8 : 11; bottom: parent.bottom; bottomMargin: grid.compactCards ? 6 : 13 }
                spacing: grid.compactCards ? 3 : 6
                component Round: PanelButton { width: grid.compactCards ? 23 : 29; height: width; iconOnly: true; quiet: false; iconSize: 14; ground: Look.chip }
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
            radius: Look.corner(grid.compactCards ? 13 : 18)
            gradient: Gradient {
                GradientStop { position: 0; color: grid.compactCards ? Look.card : grid.night ? "#1b2350" : sky.dull ? "#3d5068" : "#1f6fc4" }
                GradientStop { position: 1; color: grid.compactCards ? Look.card : grid.night ? "#3a2f6b" : sky.dull ? "#263445" : "#4aa3df" }
            }
            border.width: parent?.visualFocus ? 1.5 : 0
            border.color: "#f2f1ec"
        }
        onClicked: grid.cityWanted()
        contentItem: Item {
            Label { x: grid.compactCards ? 10 : 14; y: grid.compactCards ? 6 : 10; text: grid.weather.temperature !== undefined ? grid.weather.temperature + "°" : "—"; font.pixelSize: Look.type(26); font.weight: Look.heavy }
            WeatherArt { anchors { right: parent.right; rightMargin: 12; top: parent.top; topMargin: 9 } width: grid.compactCards ? 24 : 40; height: width; condition: grid.weather.condition ?? ""; night: grid.night }
            Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14; bottomMargin: grid.compactCards ? 25 : 34 } height: 1; color: "#33ffffff" }
            Label {
                anchors { left: parent.left; leftMargin: 14; right: highLow.left; rightMargin: 6; bottom: parent.bottom; bottomMargin: grid.compactCards ? 6 : 11 }
                text: grid.weather.condition || grid.weather.city || Language.text("Şehir seç")
                color: grid.compactCards ? Look.soft : "#d8e2f2"
            }
            Label {
                id: highLow
                anchors { right: parent.right; rightMargin: 14; bottom: parent.bottom; bottomMargin: grid.compactCards ? 6 : 11 }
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
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 13; rightMargin: 12; topMargin: grid.compactCards ? 5 : 10 }
                spacing: grid.compactCards ? 0 : 3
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
                        height: grid.compactCards ? 15 : 18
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
            Speed { anchors { left: parent.left; leftMargin: 13; bottom: parent.bottom; bottomMargin: grid.compactCards ? 4 : 8 } text: (load.m.rxBytesPerSecond ?? -1) >= 0 ? "↓ " + Language.locale().formattedDataSize(load.m.rxBytesPerSecond, 0) + "/s" : "" }
            Speed { anchors { right: parent.right; rightMargin: 13; bottom: parent.bottom; bottomMargin: grid.compactCards ? 4 : 8 } text: (load.m.txBytesPerSecond ?? -1) >= 0 ? "↑ " + Language.locale().formattedDataSize(load.m.txBytesPerSecond, 0) + "/s" : "" }
        }
    }

    Button {
        id: bell
        objectName: "widgetBell"
        visible: grid.originalLayout
        anchors.centerIn: parent
        width: grid.compactCards ? 38 : 44; height: width
        padding: 0
        hoverEnabled: true
        Accessible.name: Language.text("Bildirimler")
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        onClicked: { grid.panel.sessionHistory = true; grid.panel.toggle("sessions", true) }
        background: Rectangle { radius: Look.round(22); color: Qt.tint(Look.ground, bell.hovered ? Look.pressed : Look.raised); border.width: bell.visualFocus ? 1.5 : Look.frosted ? 0 : 4; border.color: bell.visualFocus ? Look.ink : Look.ground }
        contentItem: Item { SymbolIcon { anchors.centerIn: parent; width: 17; height: 17; name: "bell"; ink: Look.stained ? "#ffffff" : "#ff6961" } }
    }
}
