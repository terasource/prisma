pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "Reminders.js" as Reminders
import "CalendarIntervals.js" as Intervals
import QtQuick.Controls
import QtQuick.Layouts

// A month stays a month on a wide surface; a selected date has its own small
// agenda and a deliberate entry point into CalendarPane's full editor.
GridLayout {
    id: month
    objectName: "calendarMonthView"
    required property var calendar
    readonly property var panel: calendar.panel
    readonly property bool wide: width >= 470
    readonly property bool workspaceReference: wide && Look.workspaceLayout
    // ISO-8601 week, computed in UTC calendar coordinates to avoid DST jumps.
    function weekNumber(date) {
        const day = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()))
        day.setUTCDate(day.getUTCDate() + 4 - (day.getUTCDay() || 7))
        return Math.ceil((((day.getTime() - Date.UTC(day.getUTCFullYear(), 0, 1)) / 86400000) + 1) / 7)
    }
    // Refract only swaps the two columns, never the direction of the week.
    readonly property bool reversed: wide && Look.refractLayout === true
    readonly property date selected: new Date(panel.calendarYear, panel.calendarMonth, calendar.selectedDay)
    readonly property bool selectedToday: calendar.currentMonth && calendar.selectedDay === panel.clock.getDate()
    readonly property int relativeDay: Math.round((new Date(selected).setHours(0,0,0,0)
        - new Date(panel.clock).setHours(0,0,0,0)) / 86400000)
    readonly property bool canRemind: !calendar.tasksPrivate && typeof calendar.planner?.addReminder === "function"
    readonly property var summaryRows: calendar.tasksPrivate ? [] : calendar.dayEvents.slice(0, 4)
    property double reminderReference: 0
    readonly property var reminderDraft: canRemind && reminderReference > 0
        ? Reminders.appointment(quick.text, reminderReference) : null
    readonly property bool reminderReady: !!reminderDraft && reminderDraft.at > panel.clock.getTime()
    property string reminderStatus: ""

    columns: wide ? 2 : 1
    columnSpacing: Look.gap + 6
    rowSpacing: 3

    // Resolve once per edit so relative expressions do not move under the
    // user's cursor. Enter confirms exactly the timestamp shown in the preview.
    function clearReminder() {
        quick?.clear()
        reminderReference = 0
        reminderStatus = ""
    }
    function submitReminder() {
        if (!visible || !canRemind || !reminderReady) return
        const draft = reminderDraft
        if (!calendar.planner.addReminder(draft.at, draft.text)) {
            reminderStatus = Language.text("Kaydedilemedi.")
            return
        }
        clearReminder()
        reminderStatus = Language.text("Hatırlatma eklendi")
        if (calendar.sourceFilter === "ics") calendar.sourceFilter = "all"
        calendar.showDate(new Date(draft.at))
    }
    onCanRemindChanged: if (!canRemind) clearReminder()
    onVisibleChanged: if (!visible) clearReminder()

    ColumnLayout {
        id: selectedColumn
        objectName: "calendarSelectedColumn"
        Layout.row: month.wide ? 0 : 1
        Layout.column: month.reversed ? 1 : 0
        Layout.fillWidth: !month.wide
        Layout.fillHeight: month.wide
        Layout.preferredWidth: month.wide ? Math.max(186, Math.min(month.workspaceReference ? 296 : 228, month.width * 0.40)) : month.width
        Layout.minimumWidth: month.wide ? 180 : 0
        spacing: Look.unit

        RowLayout {
            visible: month.wide
            Layout.fillWidth: true
            spacing: 10
            Text {
                objectName: "calendarSelectedNumber"
                text: String(month.calendar.selectedDay)
                color: Look.ink
                font { family: Look.family; pixelSize: Look.type(month.workspaceReference ? 60 : 43); weight: Font.DemiBold; letterSpacing: -1.6 }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text {
                    Layout.fillWidth: true
                    text: Language.locale().toString(month.selected, "dddd")
                    elide: Text.ElideRight
                    color: month.panel.accent
                    font { family: Look.family; pixelSize: Look.type(15); weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    text: month.selectedToday ? Language.text("Bugün") + (month.workspaceReference ? " · W" + month.weekNumber(month.selected) : "")
                        : (month.relativeDay === 1 ? Language.text("Yarın") + " · " : month.relativeDay === -1 ? Language.text("Dün") + " · " : "")
                            + Language.locale().toString(month.selected, "d MMM")
                    color: Look.quiet; elide: Text.ElideRight
                    font { family: Look.family; pixelSize: Look.captionSize }
                }
                Text {
                    visible: month.selectedToday
                    text: month.panel.timeText()
                    color: Look.soft
                    font { family: Look.family; pixelSize: Look.bodySize; weight: Font.Medium }
                }
            }
        }

        ColumnLayout {
            visible: month.wide
            Layout.fillWidth: true
            spacing: 4
            Text {
                Layout.fillWidth: true
                visible: !month.summaryRows.length
                color: Look.quiet
                elide: Text.ElideRight
                text: Language.text(month.calendar.tasksPrivate ? "Etkinlikler özel modda gizli."
                    : month.calendar.sourceFilter === "all" ? "Bu gün için etkinlik yok." : "Bu kaynakta etkinlik yok.")
                font { family: Look.family; pixelSize: Look.captionSize }
            }
            Repeater {
                model: month.wide ? month.summaryRows : []
                delegate: RowLayout {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property var timing: Intervals.timeLabel(modelData, month.calendar.selectedDayBounds)
                    Layout.fillWidth: true
                    spacing: 7
                    Rectangle {
                        Layout.preferredWidth: 5; Layout.preferredHeight: 5; radius: 2.5
                        color: month.panel.accent
                    }
                    Text {
                        text: entry.modelData.allDay ? Language.text("Tüm gün")
                            : entry.timing.continues ? Language.text("Devam") : entry.timing.start ?? ""
                        color: Look.soft
                        font { family: Look.family; pixelSize: Look.captionSize }
                    }
                    Text {
                        objectName: "calendarSummaryTitle" + entry.index
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: entry.modelData.title ?? ""
                        color: Look.ink; textFormat: Text.PlainText; elide: Text.ElideRight
                        font { family: Look.family; pixelSize: Look.bodySize; weight: Font.Medium }
                    }
                }
            }
            Text {
                visible: month.calendar.dayEvents.length > month.summaryRows.length
                text: "+" + (month.calendar.dayEvents.length - month.summaryRows.length)
                color: Look.quiet
                font.pixelSize: Look.captionSize
            }
            PanelButton {
                objectName: "calendarOpenSelectedDay"
                Layout.fillWidth: !month.workspaceReference
                Layout.preferredHeight: month.workspaceReference ? 24 : 28
                quiet: month.workspaceReference
                symbol: "calendar"
                text: Language.text("Günü aç")
                accent: month.panel.accent
                enabled: !month.calendar.tasksPrivate
                onClicked: month.calendar.changePage("day")
            }
        }
        Item { visible: month.wide; Layout.fillHeight: true }
    }

    Rectangle {
        id: monthCard
        objectName: "calendarMonthGrid"
        Layout.row: 0
        Layout.column: month.wide && !month.reversed ? 1 : 0
        Layout.fillWidth: true; Layout.fillHeight: true
        Layout.minimumWidth: 0
        color: month.reversed ? Look.card : "transparent"
        radius: Look.cardRadius
        readonly property int inset: month.reversed ? Look.gap : 0
        implicitWidth: monthGrid.implicitWidth + inset * 2
        implicitHeight: monthGrid.implicitHeight + inset * 2
        ColumnLayout {
            id: monthGrid
            anchors.fill: parent
            anchors.margins: monthCard.inset
            spacing: 4
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                Text {
                    Layout.fillWidth: true; Layout.minimumWidth: 0
                    text: Language.locale().toString(new Date(month.panel.calendarYear, month.panel.calendarMonth, 1), "MMMM yyyy")
                    color: Look.ink; elide: Text.ElideRight
                    font { family: Look.family; pixelSize: Look.type(15); weight: Font.DemiBold }
                }
                PanelButton {
                    objectName: "calendarWorkspaceExtras"
                    visible: month.workspaceReference && !month.calendar.tasksPrivate
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28
                    text: Language.text("Takvim seçenekleri")
                    symbol: "dots"; iconOnly: true
                    selected: month.calendar.workspaceExtras
                    onClicked: month.calendar.workspaceExtras = !month.calendar.workspaceExtras
                }
                PanelButton {
                    objectName: "calendarToday"
                    visible: !month.selectedToday
                    Layout.preferredHeight: 26
                    text: Language.text("Bugün")
                    onClicked: month.calendar.showDate(month.panel.clock)
                }
                PanelButton {
                    objectName: "previousMonth"
                    Layout.preferredHeight: 28; Layout.preferredWidth: 28
                    text: Language.text("Önceki ay"); glyph: "go-previous"; iconOnly: true
                    onClicked: month.panel.changeMonth(-1)
                }
                PanelButton {
                    objectName: "nextMonth"
                    Layout.preferredHeight: 28; Layout.preferredWidth: 28
                    text: Language.text("Sonraki ay"); glyph: "go-next"; iconOnly: true
                    onClicked: month.panel.changeMonth(1)
                }
            }
            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 7; columnSpacing: 3; rowSpacing: 3
                Repeater {
                    model: [Language.text("Pt"), Language.text("Sa"), Language.text("Ça"), Language.text("Pe"), Language.text("Cu"), Language.text("Ct"), Language.text("Pa")]
                    delegate: Text {
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 27; Layout.preferredHeight: 16
                        text: modelData
                        color: Look.quiet; horizontalAlignment: Text.AlignHCenter
                        font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium }
                    }
                }
                Repeater {
                    model: 42
                    delegate: Button {
                        id: cell
                        required property int index
                        readonly property int day: index - month.calendar.firstDay + 1
                        readonly property bool activeDay: day >= 1 && day <= month.calendar.days
                        readonly property bool today: activeDay && month.calendar.currentMonth && day === month.panel.clock.getDate()
                        readonly property bool selected: activeDay && day === month.calendar.selectedDay
                        objectName: activeDay ? "calendarDay-" + day : ""
                        Layout.fillWidth: true; Layout.fillHeight: true
                        Layout.preferredWidth: 27; Layout.preferredHeight: 22
                        enabled: activeDay; padding: 0; hoverEnabled: true
                        text: activeDay ? String(day) : String(new Date(month.panel.calendarYear, month.panel.calendarMonth, day).getDate())
                        Accessible.name: activeDay ? Language.locale().toString(new Date(month.panel.calendarYear, month.panel.calendarMonth, day), "d MMMM yyyy") : ""
                        Accessible.selected: selected
                        Accessible.description: today ? Language.text("Bugün") : ""
                        background: Rectangle {
                            width: month.workspaceReference ? Math.min(cell.width, cell.height) : cell.width
                            height: cell.height
                            x: (cell.width - width) / 2
                            radius: month.workspaceReference && !Look.ownCorners ? height / 2 : Math.min(width / 2, Look.corner(9))
                            color: cell.today ? month.panel.accent : cell.selected ? Qt.alpha(month.panel.accent, 0.18)
                                : cell.hovered || cell.activeFocus ? Look.raised : "transparent"
                            border.width: cell.visualFocus || cell.selected && !cell.today ? 1 : 0
                            border.color: month.panel.accent
                            Rectangle {
                                objectName: cell.activeDay ? "calendarDot-" + cell.day : ""
                                anchors { bottom: parent.bottom; bottomMargin: 1; horizontalCenter: parent.horizontalCenter }
                                visible: cell.activeDay && month.calendar.eventDates.has(month.calendar.dateKey(cell.day))
                                width: 4; height: 3; radius: 2
                                color: cell.today ? Look.foregroundFor(month.panel.accent) : month.panel.accent
                            }
                        }
                        contentItem: Text {
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: cell.text
                            color: !cell.activeDay ? Qt.alpha(Look.quiet, 0.45)
                                : cell.today ? Look.foregroundFor(month.panel.accent) : Look.ink
                            font { family: Look.family; pixelSize: Look.bodySize; weight: cell.today || cell.selected ? Font.Bold : Font.Medium }
                        }
                        onClicked: {
                            month.calendar.selectedDay = day
                            if (!month.wide) month.calendar.changePage("day")
                        }
                        onDoubleClicked: if (month.wide && !month.calendar.tasksPrivate) {
                            month.calendar.selectedDay = day
                            month.calendar.changePage("day")
                        }
                    }
                }
            }
        }
    }
    ColumnLayout {
        // In the Refract calendar the month is its own card, including quick
        // reminder entry. A single editor instance retains its draft
        // while a small screen or another layout moves it back to the agenda.
        parent: month.reversed ? monthGrid : selectedColumn
        Layout.fillWidth: true
        spacing: 2
        visible: month.canRemind
        Text {
            id: preview
            objectName: "calendarReminderPreview"
            visible: month.canRemind
            Layout.fillWidth: true
            elide: Text.ElideRight; textFormat: Text.PlainText
            text: month.reminderReady
                ? Language.locale().toString(new Date(month.reminderDraft.at), "d MMM · HH:mm") + " · " + month.reminderDraft.text
                : month.reminderStatus || Language.text("Örn. yarın 09:30 toplantı")
            color: month.reminderReady ? month.panel.accent : Look.quiet
            font { family: Look.family; pixelSize: Look.captionSize; weight: month.reminderReady ? Font.DemiBold : Font.Normal }
            Accessible.name: text
        }
        RowLayout {
            visible: month.canRemind
            Layout.fillWidth: true
            spacing: 4
            PanelTextField {
                id: quick
                objectName: "calendarQuickReminder"
                Layout.fillWidth: true
                Layout.minimumWidth: 30
                Layout.preferredHeight: 32
                maximumLength: 240
                placeholderText: Language.text("Hatırlatma ekle")
                Accessible.name: placeholderText
                onTextChanged: {
                    month.reminderReference = month.panel.clock.getTime()
                    month.reminderStatus = ""
                }
                onAccepted: month.submitReminder()
            }
            PanelButton {
                objectName: "calendarReminderConfirm"
                Layout.preferredWidth: 32; Layout.preferredHeight: 32
                symbol: "plus"; iconOnly: true
                text: Language.text("Hatırlatma ekle")
                selected: month.reminderReady
                accent: month.panel.accent
                enabled: month.canRemind && month.reminderReady
                onClicked: month.submitReminder()
            }
        }
    }
}
