pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "TodayData.js" as Today

// Opt-in board rail. Read-only projections of the existing panel's live data.
// The board owner handles navigation and explicit countdown intents; no independent
// timer, polling, provider/account access, launching, or desktop control occurs here.
ScrollView {
    id: rail
    objectName: "desktopTodayPane"
    required property var panel
    property bool privacyMode: false
    property bool configurable: false
    property bool focusControlAvailable: false
    property string cardSettings: ""
    property bool orderConfigurable: false
    property string orderSettings: ""
    property bool densityConfigurable: false
    property string densitySettings: ""
    readonly property var savedDensity: Today.readDensity(densitySettings)
    readonly property bool compactMode: savedDensity === "compact" && !restricted
    property bool editingCards: false
    readonly property var hiddenCards: Today.readHidden(cardSettings)
    readonly property var savedOrder: Today.readOrder(orderSettings)
    readonly property var cardOrder: savedOrder ?? Today.readOrder("")
    signal cardSettingsRequested(string encoded)
    signal orderSettingsRequested(string encoded)
    signal densityRequested(string desired, string snapshot)
    function setDensity(desired) {
        if (!configurable || !densityConfigurable || restricted || !editingCards || !visible
                || Today.changeDensity(densitySettings, desired) === null) return
        cancelDrag()
        densityRequested(desired, densitySettings)
    }
    property string dragSource: ""
    property string dragTarget: ""
    property string dragOrderSnapshot: ""
    property string dragHiddenSnapshot: ""
    property point dragStart: Qt.point(0, 0)
    function canDrag(key) { return canMove(key, -1) || canMove(key, 1) }
    function cancelDrag() {
        dragSource = ""
        dragTarget = ""
        dragOrderSnapshot = ""
        dragHiddenSnapshot = ""
    }
    function beginDrag(key, point) {
        cancelDrag()
        if (!canDrag(key) || !visible) return
        dragSource = key
        dragStart = point
        dragOrderSnapshot = orderSettings
        dragHiddenSnapshot = cardSettings
    }
    function previewDrag(point) {
        dragTarget = ""
        if (!dragSource || !canDrag(dragSource) || !visible || orderSettings !== dragOrderSnapshot
                || cardSettings !== dragHiddenSnapshot) { cancelDrag(); return }
        if (Math.abs(point.x - dragStart.x) + Math.abs(point.y - dragStart.y) < 6) return
        const withinRail = options.mapToItem(rail, point.x, point.y)
        if (withinRail.x < 0 || withinRail.x >= width || withinRail.y < 0 || withinRail.y >= height) return
        for (let i = 0; i < choiceRows.count; ++i) {
            const row = choiceRows.itemAt(i)
            if (!row || point.x < row.x || point.x >= row.x + row.width
                    || point.y < row.y || point.y >= row.y + row.height) continue
            if (Today.dropOrder(orderSettings, cardSettings, dragSource, row.modelData.id) !== null)
                dragTarget = row.modelData.id
            return
        }
    }
    function finishDrag(point) {
        previewDrag(point)
        const next = dragTarget ? Today.dropOrder(orderSettings, cardSettings, dragSource, dragTarget) : null
        cancelDrag()
        if (next !== null) orderSettingsRequested(next)
    }
    onOrderSettingsChanged: cancelDrag()
    onCardSettingsChanged: cancelDrag()
    onDensitySettingsChanged: cancelDrag()
    onEditingCardsChanged: if (!editingCards) cancelDrag()
    onVisibleChanged: if (!visible) cancelDrag()
    onWidthChanged: cancelDrag()
    onHeightChanged: cancelDrag()
    onConfigurableChanged: if (!configurable) cancelDrag()
    onOrderConfigurableChanged: if (!orderConfigurable) cancelDrag()
    Shortcut {
        sequence: "Escape"
        enabled: !!rail.dragSource
        context: Qt.WindowShortcut
        onActivated: rail.cancelDrag()
    }
    function canMove(key, delta) {
        return configurable && orderConfigurable && !restricted && editingCards
            && Today.moveOrder(orderSettings, cardSettings, key, delta) !== null
    }
    function moveCard(key, delta) {
        if (!canMove(key, delta)) return
        orderSettingsRequested(Today.moveOrder(orderSettings, cardSettings, key, delta))
        // The settings repeater rebuilds on order change: keep the moved card's
        // button (or its other available action at the boundary) focused.
        const moved = choiceRows.itemAt(cardOrder.indexOf(key))
        if (moved) moved.focusMove(delta)
    }
    function cardEnabled(key) { return !(hiddenCards ?? []).includes(key) }
    function toggleCard(key) {
        if (!configurable || restricted || !editingCards) return
        const next = Today.toggleHidden(cardSettings, key)
        if (next !== null) cardSettingsRequested(next)
    }
    onRestrictedChanged: if (restricted) editingCards = false
    readonly property var defaultChoices: [
        {id:"weather", label:Language.text("Hava durumu")},
        {id:"agenda", label:Language.text("Bugünkü program")},
        {id:"tasks", label:Language.text("Açık görevler")},
        {id:"focus", label:Language.text("Odak")},
        {id:"media", label:Language.text("Medya")},
        {id:"system", label:Language.text("Sistem")}
    ]
    readonly property var cardChoices: cardOrder.map(id => defaultChoices.find(choice => choice.id === id))
    readonly property bool restricted: privacyMode || panel.safeMode === true
        || panel.presentationMode === true || panel.tools?.presentationMode === true || panel.tools?.clipboardPrivate === true
    signal shortcutRequested(string mode)
    signal focusActionRequested(string action)
    implicitWidth: 264
    implicitHeight: Math.min(560, stack.implicitHeight)
    contentWidth: availableWidth
    contentHeight: stack.implicitHeight
    clip: true
    padding: 0
    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
    ScrollBar.vertical.policy: ScrollBar.AsNeeded

    readonly property color accent: panel.accent ?? Window.window?.accent ?? Look.ink
    readonly property color readingInk: Qt.tint(Look.ink, Qt.alpha(accent,.62))
    readonly property var now: panel.clock
    readonly property bool clockKnown: !!Today.dateKey(now)
    readonly property string clockReading: !clockKnown ? "—" : typeof panel.timeText === "function"
        ? panel.timeText(now) : Qt.formatTime(now, "HH:mm")
    readonly property bool plannerReady: !restricted && !!panel.planner
    readonly property bool agendaAvailable: plannerReady && visible && !editingCards && cardEnabled("agenda")
    property bool agendaWeek: false
    onAgendaAvailableChanged: if (!agendaAvailable) agendaWeek = false
    function selectAgenda(week) {
        if (agendaAvailable) agendaWeek = week
    }
    readonly property var agenda: !agendaAvailable || agendaWeek ? ({total:0, rows:[]})
        : Today.agenda(panel.plannerEvents ?? panel.planner.events ?? [], now)
    readonly property string agendaDayKey: Today.dateKey(now)
    readonly property var weekAgenda: !agendaAvailable || !agendaWeek ? []
        : Today.weekAgenda(panel.plannerEvents ?? panel.planner.events ?? [], agendaDayKey)
    readonly property var tasks: !plannerReady || !cardEnabled("tasks") ? ({total:0, rows:[]}) : Today.tasks(panel.planner.tasks ?? [])
    readonly property var agendaRows: agenda.rows.slice(0, compactMode ? 1 : 3)
    readonly property var taskRows: tasks.rows.slice(0, compactMode ? 1 : 2)
    readonly property var weather: restricted || !cardEnabled("weather") ? null : Today.weather(panel.overview?.weather ?? {})
    readonly property string weatherStatus: restricted || !panel.overview ? "" : Today.text(panel.overview.weatherStatus, 100)
    readonly property var media: restricted || !cardEnabled("media") ? null : Today.media(panel.session?.media ?? {})
    readonly property bool focusKnown: !restricted && cardEnabled("focus") && typeof panel.timerRunning === "boolean"
    readonly property bool focusActive: focusKnown && (panel.timerRunning === true || panel.focusSessionStarted === true)
    readonly property bool focusFinished: focusKnown && panel.timerFinished === true
    readonly property string focusControlAction: focusControlAvailable && focusKnown && !editingCards
        && visible && hiddenCards !== null ? Today.focusAction(panel) : ""
    function requestFocusAction(action) {
        if (action && action === focusControlAction) focusActionRequested(action)
    }
    readonly property int battery: Today.percent(panel.batteryPercent ?? panel.metrics?.battery ?? panel.session?.metrics?.battery) ?? -1
    readonly property int cpu: restricted ? -1 : Today.percent(panel.cpuPercent ?? panel.metrics?.cpu ?? panel.session?.metrics?.cpu) ?? -1
    readonly property int ram: restricted ? -1 : Today.percent(panel.memoryPercent ?? panel.metrics?.memory ?? panel.session?.metrics?.memory) ?? -1
    // Dated aggregate only, from the existing logger's normal changed signal.
    // No foreground entries/paths, tracking, refresh, timer or other provider.
    readonly property var screenTimeSnapshot: !restricted && visible && !editingCards && cardEnabled("system")
        && panel.todayScreenTimeOptIn === true && panel.mirror !== true && panel.nativeShell !== true
        && panel.organizerPreviewOnly !== true && panel.dayLog?.available === true && panel.dayLog?.enabled === true
        ? Today.screenTimeSnapshot(Array.from(panel.dayLog.week ?? []), panel.dayLog.seconds) : null
    readonly property var screenTimeSeconds: Today.screenTime(screenTimeSnapshot, now)
    readonly property string screenTimeText: screenTimeSeconds === null ? "" :
        typeof panel.durationText === "function" ? panel.durationText(screenTimeSeconds) : ""
    readonly property var network: !restricted && visible && !editingCards && cardEnabled("system")
        && panel.todayNetworkOptIn === true && panel.mirror !== true && panel.nativeShell !== true
        && panel.organizerPreviewOnly !== true
        ? Today.networkRates(panel.metrics, typeof panel.todayNetworkNow === "function" ? panel.todayNetworkNow() : now) : null
    function networkText(rate) {
        return Language.text("%1/sn").arg(Language.locale().formattedDataSize(rate, 1))
    }
    readonly property bool systemReadingPresent: cpu >= 0 || ram >= 0 || battery >= 0 || !!screenTimeText || !!network
    readonly property string systemDestination: cpu >= 0 || ram >= 0 || !!network ? "metrics" : battery >= 0 ? "battery" : ""
    readonly property var quickRoutes: Today.quickShortcuts(panel,
        !restricted && visible && !editingCards && cardEnabled("system") && hiddenCards !== null && systemReadingPresent,
        systemDestination === "battery")
    readonly property bool batteryRouteAvailable: !restricted && visible && !editingCards && cardEnabled("system")
        && battery >= 0 && (systemDestination === "battery" || quickRoutes.includes("battery"))
    function request(mode) {
        if (visible && !editingCards && Today.shortcut(mode, restricted, quickRoutes)
                && (mode !== "battery" || batteryRouteAvailable)) shortcutRequested(mode)
    }
    function requestQuick(mode) {
        if (quickRoutes.includes(mode)) request(mode)
    }

    component Line: Text {
        Layout.fillWidth: true
        color: Look.ink
        font { family: Look.family; pixelSize: Look.bodySize; weight: Font.Medium }
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
    }
    component Caption: Line {
        color: Look.quiet
        font.pixelSize: Look.captionSize
        font.weight: Font.Normal
    }
    component Card: PanelCard {
        id: card
        default property alias body: column.data
        property string heading
        property string glyph
        property string destination
        property bool compact: rail.compactMode
        readonly property int cardInset: compact ? Look.gap : Look.inset
        Layout.fillWidth: true
        implicitHeight: column.implicitHeight + 2 * cardInset
        radius: Look.cardRadius
        ColumnLayout {
            id: column
            anchors.fill: parent
            anchors.margins: card.cardInset
            spacing: card.compact ? Math.max(2, Look.unit / 2) : Look.unit
            RowLayout {
                Layout.fillWidth: true
                spacing: Look.gap
                SymbolIcon {
                    Layout.preferredWidth: 16; Layout.preferredHeight: 16
                    name: card.glyph; ink: Look.quiet
                }
                Line { text: card.heading; font.weight: Font.DemiBold }
                PanelButton {
                    objectName: "todayShortcut_" + card.objectName
                    visible: !!card.destination && !rail.restricted
                    enabled: visible
                    Layout.preferredWidth: Look.controlHeight
                    Layout.preferredHeight: 24
                    iconOnly: true
                    symbol: "forward"
                    tipText: Language.text("Aç: %1").arg(card.heading)
                    text: tipText
                    onClicked: rail.request(card.destination)
                }
            }
        }
    }
    component Meter: RowLayout {
        id: meter
        required property int reading
        required property string label
        required property string glyph
        visible: reading >= 0
        Layout.fillWidth: true
        spacing: Look.gap
        SymbolIcon { Layout.preferredWidth: 14; Layout.preferredHeight: 14; name: meter.glyph; ink: Look.quiet }
        Caption { Layout.fillWidth: false; Layout.preferredWidth: 34; text: meter.label }
        Rectangle {
            Layout.fillWidth: true; Layout.preferredHeight: 5; radius: 3; color: Look.raised
            Rectangle {
                width: parent.width * Math.max(0, meter.reading) / 100
                height: parent.height; radius: 3; color: rail.readingInk
            }
        }
        Caption { Layout.fillWidth: false; Layout.preferredWidth: 35; horizontalAlignment: Text.AlignRight; text: meter.reading < 0 ? "" : meter.reading + "%" }
    }

    GridLayout {
        id: stack
        width: rail.availableWidth
        columns: 1
        rowSpacing: Look.gap
        RowLayout {
            Layout.row: 0; Layout.column: 0
            Layout.fillWidth: true
            spacing: Look.gap
            Line { text: Language.text("Bugün"); font.pixelSize: Look.headingSize; font.weight: Font.DemiBold }
            Caption {
                Layout.fillWidth: false; visible: rail.restricted
                text: Language.text("Özel görünüm")
            }
            PanelButton {
                objectName: "todayCardSettings"
                visible: rail.configurable && !rail.restricted
                iconOnly: true
                symbol: rail.editingCards ? "check" : "sliders"
                text: Language.text(rail.editingCards ? "Bitti" : "Bugün kartlarını seç")
                tipEnabled: true
                selected: rail.editingCards
                Layout.preferredHeight: 28; Layout.preferredWidth: 30
                onClicked: rail.editingCards = !rail.editingCards
            }
        }
        PanelCard {
            objectName: "todayCardChoices"
            Layout.row: 1; Layout.column: 0
            visible: rail.editingCards && !rail.restricted
            Layout.fillWidth: true
            implicitHeight: options.implicitHeight + 2 * Look.inset
            ColumnLayout {
                id: options
                anchors.fill: parent; anchors.margins: Look.inset
                spacing: Look.unit
                Caption { text: Language.text("Saat her zaman ilk sırada."); wrapMode: Text.WordWrap; elide: Text.ElideNone; maximumLineCount: 2 }
                Caption {
                    visible: rail.orderConfigurable
                    text: Language.text("Sürükle veya ↑ ↓ ile sırala.")
                    wrapMode: Text.WordWrap; elide: Text.ElideNone; maximumLineCount: 2
                }
                Caption {
                    visible: rail.hiddenCards === null || rail.savedOrder === null
                    text: Language.text("Kart ayarı geçersiz; sıfırla.")
                    wrapMode: Text.WordWrap
                }
                RowLayout {
                    visible: rail.densityConfigurable
                    Layout.fillWidth: true
                    spacing: Look.unit
                    Caption { text: Language.text("Kart yoğunluğu"); Layout.minimumWidth: 0 }
                    PanelButton {
                        objectName: "todayDensityNormal"
                        text: Language.text("Normal")
                        selected: rail.savedDensity === "normal"
                        Accessible.name: Language.text("Kart yoğunluğu") + " · " + text
                        Accessible.checkable: true
                        Accessible.checked: selected
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: 64
                        onClicked: rail.setDensity("normal")
                    }
                    PanelButton {
                        objectName: "todayDensityCompact"
                        text: Language.text("Kompakt")
                        enabled: rail.savedDensity !== null
                        selected: rail.savedDensity === "compact"
                        Accessible.name: Language.text("Kart yoğunluğu") + " · " + text
                        Accessible.checkable: true
                        Accessible.checked: selected
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: 76
                        onClicked: rail.setDensity("compact")
                    }
                }
                Caption {
                    objectName: "todayDensityInvalid"
                    visible: rail.densityConfigurable && rail.savedDensity === null
                    text: Language.text("Yoğunluk ayarı geçersiz; Normal ile sıfırla.")
                    wrapMode: Text.WordWrap; elide: Text.ElideNone; maximumLineCount: 2
                }
                Repeater {
                    id: choiceRows
                    model: rail.cardChoices
                    delegate: Item {
                        id: choiceRow
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: rowControls.implicitHeight
                        function focusMove(delta) {
                            const preferred = delta < 0 ? up : down
                            const alternate = delta < 0 ? down : up
                            const target = preferred.enabled ? preferred : alternate.enabled ? alternate : toggle
                            target.forceActiveFocus(Qt.TabFocusReason)
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: Look.smallRadius
                            visible: rail.dragTarget === choiceRow.modelData.id
                            color: Qt.alpha(rail.accent, 0.12)
                            border.color: rail.accent
                            border.width: 1
                        }
                        RowLayout {
                            id: rowControls
                            anchors.fill: parent
                            spacing: Look.unit
                            opacity: rail.dragSource === choiceRow.modelData.id ? 0.65 : 1
                            Item {
                                id: grip
                                objectName: "todayDrag_" + choiceRow.modelData.id
                                visible: rail.orderConfigurable
                                enabled: rail.canDrag(choiceRow.modelData.id)
                                Layout.preferredWidth: 18; Layout.preferredHeight: 28
                                Accessible.ignored: true // adjacent arrow buttons are the keyboard alternative
                                Grid {
                                    anchors.centerIn: parent
                                    columns: 2; spacing: 3
                                    Repeater {
                                        model: 6
                                        Rectangle {
                                            width: 2; height: 2; radius: 1
                                            color: Look.quiet
                                            opacity: grip.enabled ? 1 : 0.35
                                        }
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton
                                    preventStealing: true
                                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                    onPressed: mouse => rail.beginDrag(choiceRow.modelData.id, mapToItem(options, mouse.x, mouse.y))
                                    onPositionChanged: mouse => { if (pressed) rail.previewDrag(mapToItem(options, mouse.x, mouse.y)) }
                                    onReleased: mouse => rail.finishDrag(mapToItem(options, mouse.x, mouse.y))
                                    onCanceled: rail.cancelDrag()
                                }
                            }
                            CompactCheckBox {
                                id: toggle
                                objectName: "todayToggle_" + choiceRow.modelData.id
                                Layout.fillWidth: true; Layout.minimumWidth: 0
                                text: choiceRow.modelData.label
                                enabled: rail.hiddenCards !== null
                                checked: rail.cardEnabled(choiceRow.modelData.id)
                                onToggled: rail.toggleCard(choiceRow.modelData.id)
                            }
                            PanelButton {
                                id: up
                                objectName: "todayMoveUp_" + choiceRow.modelData.id
                                visible: rail.orderConfigurable
                                enabled: rail.canMove(choiceRow.modelData.id, -1)
                                Layout.preferredWidth: 26; Layout.preferredHeight: 26
                                iconOnly: true; iconSize: 13; symbol: "up"
                                text: Language.text("Yukarı taşı: %1").arg(choiceRow.modelData.label)
                                onClicked: rail.moveCard(choiceRow.modelData.id, -1)
                            }
                            PanelButton {
                                id: down
                                objectName: "todayMoveDown_" + choiceRow.modelData.id
                                visible: rail.orderConfigurable
                                enabled: rail.canMove(choiceRow.modelData.id, 1)
                                Layout.preferredWidth: 26; Layout.preferredHeight: 26
                                iconOnly: true; iconSize: 13; symbol: "down"
                                text: Language.text("Aşağı taşı: %1").arg(choiceRow.modelData.label)
                                onClicked: rail.moveCard(choiceRow.modelData.id, 1)
                            }
                        }
                    }
                }
                PanelButton {
                    objectName: "todayCardReset"
                    Layout.fillWidth: true
                    text: Language.text("Kartları sıfırla")
                    symbol: "back"
                    onClicked: if (rail.configurable && !rail.restricted && rail.editingCards) {
                        rail.cancelDrag()
                        rail.cardSettingsRequested("[]")
                        if (rail.orderConfigurable) rail.orderSettingsRequested("")
                    }
                }
            }
        }
        Card {
            objectName: "todayClock"
            compact: false
            Layout.row: 2; Layout.column: 0
            visible: !rail.editingCards
            heading: rail.clockKnown ? Language.locale().toString(rail.now, "dddd") : Language.text("Saat")
            glyph: "calendar"
            destination: "calendar"
            stain: "rust"
            Line {
                objectName: "todayClockText"
                text: rail.clockReading
                font.pixelSize: Look.type(38)
                font.weight: Font.Light
            }
            Caption { text: rail.clockKnown ? Language.locale().toString(rail.now, "d MMMM yyyy") : Language.text("Kullanılamıyor") }
        }
        Card {
            objectName: "todayWeather"
            Layout.row: 3 + rail.cardOrder.indexOf("weather"); Layout.column: 0
            visible: !rail.editingCards && !rail.restricted && !!rail.weather
            heading: Language.text("Hava durumu")
            glyph: "sun"; destination: "overview"; stain: "navy"
            RowLayout {
                Layout.fillWidth: true
                spacing: Look.gap
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Line {
                        objectName: "todayWeatherValue"
                        text: rail.weather ? rail.weather.temperature + "°" : ""
                        font.pixelSize: Look.type(rail.compactMode ? 21 : 26); font.weight: Font.Light
                    }
                    Caption { objectName: "todayWeatherCity"; text: rail.weather?.city || "" }
                    Caption { visible: !!text; text: rail.weather?.condition || "" }
                }
                WeatherArt {
                    visible: !!rail.weather?.condition
                    Layout.preferredWidth: rail.compactMode ? 32 : 44
                    Layout.preferredHeight: Layout.preferredWidth
                    condition: rail.weather?.condition || ""
                    night: rail.clockKnown && (rail.now.getHours() < 7 || rail.now.getHours() >= 20)
                }
            }
            Caption {
                visible: !rail.compactMode && !!rail.weather && rail.weather.high !== null && rail.weather.low !== null
                text: visible ? Language.text("Yüksek %1° · Düşük %2°").arg(rail.weather.high).arg(rail.weather.low) : ""
            }
            Caption {
                // Source exposes a cached reading, but not an age timestamp.
                objectName: "todayWeatherStatus"
                text: rail.weather ? Language.text("Son bilinen hava") + (rail.weatherStatus ? " · " + rail.weatherStatus : "") : ""
            }
        }
        Card {
            objectName: "todayAgenda"
            Layout.row: 3 + rail.cardOrder.indexOf("agenda"); Layout.column: 0
            visible: !rail.editingCards && rail.plannerReady && rail.cardEnabled("agenda")
            heading: Language.text(rail.agendaWeek ? "Önümüzdeki 7 gün" : "Bugünkü program")
            glyph: "calendar"; destination: "calendar"; stain: "rust"
            RowLayout {
                Layout.fillWidth: true
                visible: rail.agendaAvailable
                spacing: Look.gap
                PanelButton {
                    objectName: "todayAgendaDay"
                    Layout.fillWidth: true; Layout.preferredHeight: 24
                    text: Language.text("Gün")
                    selected: !rail.agendaWeek
                    plain: !selected
                    accent: rail.accent
                    onClicked: rail.selectAgenda(false)
                }
                PanelButton {
                    objectName: "todayAgendaWeek"
                    Layout.fillWidth: true; Layout.preferredHeight: 24
                    text: Language.text("Hafta")
                    selected: rail.agendaWeek
                    plain: !selected
                    accent: rail.accent
                    onClicked: rail.selectAgenda(true)
                }
            }
            Repeater {
                model: rail.weekAgenda
                delegate: RowLayout {
                    id: weekRow
                    required property var modelData
                    required property int index
                    objectName: "todayWeekRow" + index
                    Layout.fillWidth: true
                    spacing: Look.gap
                    Caption {
                        Layout.fillWidth: false
                        Layout.preferredWidth: 38
                        text: weekRow.modelData.date.slice(8) + "." + weekRow.modelData.date.slice(5,7)
                        font.weight: weekRow.index === 0 ? Font.Bold : Font.Normal
                    }
                    Line {
                        objectName: "todayWeekTitle" + weekRow.index
                        text: !weekRow.modelData.first ? "—" :
                            (weekRow.modelData.first.allDay ? Language.text("Tüm gün")
                                : weekRow.modelData.first.continues ? Language.text("Devam")
                                : weekRow.modelData.first.time) + " · " + weekRow.modelData.first.title
                    }
                    Caption {
                        visible: weekRow.modelData.total > 1
                        Layout.fillWidth: false
                        text: visible ? "+" + (weekRow.modelData.total - 1) : ""
                    }
                }
            }
            Caption {
                visible: !rail.agendaWeek && rail.agenda.total === 0
                text: visible ? Language.text("Kalan etkinlik yok") : ""
            }
            Repeater {
                model: rail.agendaRows
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Look.gap
                    Caption {
                        Layout.fillWidth: false
                        Layout.preferredWidth: 44
                        text: modelData.allDay ? Language.text("Tüm gün") : modelData.time
                    }
                    Line { text: modelData.title }
                }
            }
            Caption {
                objectName: "todayAgendaRemaining"
                visible: !rail.agendaWeek && rail.agenda.total > rail.agendaRows.length
                text: visible ? Language.text("+%1 etkinlik").arg(rail.agenda.total - rail.agendaRows.length) : ""
            }
        }
        Card {
            objectName: "todayTasks"
            Layout.row: 3 + rail.cardOrder.indexOf("tasks"); Layout.column: 0
            visible: !rail.editingCards && rail.plannerReady && rail.cardEnabled("tasks")
            heading: Language.text("Açık görevler") + (rail.plannerReady ? " · " + rail.tasks.total : "")
            glyph: "check"; destination: "dashboard"; stain: "teal"
            Caption { visible: rail.tasks.total === 0; text: visible ? Language.text("Açık görev yok") : "" }
            Repeater {
                model: rail.taskRows
                delegate: RowLayout {
                    required property var modelData
                    spacing: Look.gap
                    Layout.fillWidth: true
                    Rectangle { Layout.preferredWidth: 6; Layout.preferredHeight: 6; radius: 3; color: rail.readingInk }
                    Line { text: modelData.title }
                }
            }
            Caption {
                objectName: "todayTasksRemaining"
                visible: rail.tasks.total > rail.taskRows.length
                text: visible ? Language.text("+%1 görev").arg(rail.tasks.total - rail.taskRows.length) : ""
            }
        }
        Card {
            objectName: "todayFocus"
            Layout.row: 3 + rail.cardOrder.indexOf("focus"); Layout.column: 0
            visible: !rail.editingCards && rail.focusKnown
            heading: Language.text("Odak")
            glyph: "timer"; destination: "focus"; stain: "ochre"
            RowLayout {
                Layout.fillWidth: true
                Line {
                    objectName: "todayFocusValue"
                    text: !rail.focusKnown ? "" : rail.focusFinished ? Language.text("Süre doldu")
                        : rail.focusActive ? (Today.text(rail.panel.timerText, 16) || "—")
                        : Language.text("Hazır")
                    font.pixelSize: Look.type(rail.compactMode ? 20 : 24); font.weight: Font.Light
                }
                Caption {
                    Layout.fillWidth: false
                    text: !rail.focusKnown || !rail.focusActive ? ""
                        : rail.panel.timerRunning ? Language.text("Odaklanıyor") : Language.text("Duraklatıldı")
                }
            }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 5; radius: 3
                visible: rail.focusActive && rail.panel.timerMinutes > 0 && Number.isFinite(rail.panel.remainingSeconds)
                color: Look.raised
                Rectangle {
                    height: parent.height; radius: 3; color: rail.readingInk
                    width: parent.visible ? parent.width * Math.max(0, Math.min(1, rail.panel.remainingSeconds / (rail.panel.timerMinutes * 60))) : 0
                }
            }
            PanelButton {
                objectName: "todayFocusToggle"
                readonly property string actionId: rail.focusControlAction
                visible: !!actionId
                enabled: visible
                Layout.fillWidth: true
                Layout.preferredHeight: Look.controlHeight
                symbol: actionId === "pause" ? "pause" : "play"
                text: actionId === "pause" ? Language.text("Duraklat")
                    : actionId === "resume" ? Language.text("Devam et")
                    : Language.text("Başlat") + " · " + rail.panel.timerMinutes + Language.text(" dk")
                selected: true
                accent: rail.accent
                onClicked: rail.requestFocusAction(actionId)
            }
        }
        Card {
            objectName: "todayMedia"
            Layout.row: 3 + rail.cardOrder.indexOf("media"); Layout.column: 0
            visible: !rail.editingCards && !!rail.media
            heading: Language.text("Medya")
            glyph: "music"; destination: "activity"; stain: "rose"
            RowLayout {
                Layout.fillWidth: true
                spacing: Look.gap
                PanelCard {
                    Layout.preferredWidth: rail.compactMode ? 30 : 40
                    Layout.preferredHeight: Layout.preferredWidth
                    lit: rail.media?.playing === true
                    SymbolIcon { anchors.centerIn: parent; width: 20; height: 20; name: rail.media?.playing ? "play" : "music"; ink: Look.ink }
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Line { objectName: "todayMediaTitle"; text: rail.media?.title || rail.media?.artist || "" }
                    Caption { objectName: "todayMediaArtist"; text: rail.media?.title ? rail.media.artist : ""; visible: !!text }
                    Caption { text: rail.media ? Language.text(rail.media.playing ? "Çalıyor" : "Duraklatıldı") : "" }
                }
            }
        }
        Card {
            objectName: "todaySystem"
            Layout.row: 3 + rail.cardOrder.indexOf("system"); Layout.column: 0
            visible: !rail.editingCards && rail.cardEnabled("system") && rail.systemReadingPresent
            heading: rail.restricted ? Language.text("Pil") : Language.text("Sistem")
            glyph: rail.restricted ? "battery" : "cpu"
            destination: rail.systemDestination
            stain: "green"
            Meter { objectName: "todayCpuMeter"; visible: !rail.compactMode && reading >= 0; label: "CPU"; glyph: "cpu"; reading: rail.cpu }
            Meter { visible: !rail.compactMode && reading >= 0; label: "RAM"; glyph: "memory"; reading: rail.ram }
            Meter { visible: !rail.compactMode && reading >= 0; label: Language.text("Pil"); glyph: "battery"; reading: rail.battery }
            Caption {
                objectName: "todaySystemSummary"
                visible: rail.compactMode && !!text
                text: !rail.compactMode ? "" : [rail.cpu < 0 ? "" : "CPU " + rail.cpu + "%",
                    rail.ram < 0 ? "" : "RAM " + rail.ram + "%",
                    rail.battery < 0 ? "" : Language.text("Pil") + " " + rail.battery + "%"].filter(Boolean).join(" · ")
                wrapMode: Text.WordWrap; elide: Text.ElideNone; maximumLineCount: 2
            }
            RowLayout {
                objectName: "todayScreenTime"
                visible: !!rail.screenTimeText
                Layout.fillWidth: true
                spacing: rail.compactMode ? Look.unit : Look.gap
                SymbolIcon { Layout.preferredWidth: 14; Layout.preferredHeight: 14; name: "timer"; ink: Look.quiet }
                Caption {
                    objectName: "todayScreenTimeLabel"
                    Layout.minimumWidth: 0
                    text: rail.screenTimeText ? Language.text("Bugünkü etkin ekran süresi") : ""
                    wrapMode: Text.WordWrap; elide: Text.ElideNone; maximumLineCount: 2
                }
                Line {
                    objectName: "todayScreenTimeValue"
                    Layout.fillWidth: false
                    horizontalAlignment: Text.AlignRight
                    text: rail.screenTimeText
                }
            }
            ColumnLayout {
                objectName: "todayNetwork"
                visible: !!rail.network
                Layout.fillWidth: true
                spacing: rail.compactMode ? 1 : Look.unit
                Caption {
                    text: rail.network ? Language.text("İnternet hızı") : ""
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Look.unit
                    Line {
                        objectName: "todayNetworkDown"
                        text: rail.network ? "↓ " + rail.networkText(rail.network.down) : ""
                        Accessible.name: rail.network ? Language.text("İndirme") + ": " + rail.networkText(rail.network.down) : ""
                    }
                    Line {
                        objectName: "todayNetworkUp"
                        horizontalAlignment: Text.AlignRight
                        text: rail.network ? "↑ " + rail.networkText(rail.network.up) : ""
                        Accessible.name: rail.network ? Language.text("Yükleme") + ": " + rail.networkText(rail.network.up) : ""
                    }
                }
            }
            RowLayout {
                objectName: "todayQuickSettings"
                visible: rail.quickRoutes.length > 0
                Layout.fillWidth: true
                spacing: Look.unit
                Repeater {
                    model: rail.quickRoutes
                    delegate: PanelButton {
                        required property string modelData
                        objectName: "todayQuick_" + modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: rail.compactMode ? 22 : 28
                        symbol: modelData === "controls" ? "sliders" : modelData === "mixer" ? "volume" : "battery"
                        iconOnly: rail.compactMode
                        text: Language.text(modelData === "controls" ? "Hızlı" : modelData === "mixer" ? "Ses" : "Pil")
                        tipText: Language.text(modelData === "controls" ? "Hızlı ayarlar" : modelData === "mixer" ? "Ses karıştırıcısı" : "Pil")
                        tipEnabled: true
                        Accessible.name: tipText
                        iconSize: 13
                        fontSize: Look.captionSize
                        onClicked: rail.requestQuick(modelData)
                    }
                }
            }
            Caption {
                visible: rail.battery >= 0 && (rail.panel.charging === true || rail.panel.metrics?.charging === true)
                text: visible ? Language.text("Şarj oluyor") : ""
            }
        }
    }
}
