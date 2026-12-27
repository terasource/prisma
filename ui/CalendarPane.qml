pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

ColumnLayout {
    id: calendar
    objectName: "calendarPane"
    required property var panel
    palette.window: Look.ground
    palette.base: "#0e0e10"
    palette.button: "#303035"
    palette.text: (Look.light ? Look.ink : "#efedf1")
    palette.buttonText: (Look.light ? Look.ink : "#efedf1")
    palette.windowText: (Look.light ? Look.ink : "#efedf1")
    palette.placeholderText: (Look.light ? Look.quiet : "#acaab1")
    palette.highlight: "#595664"
    palette.highlightedText: "#ffffff"

    readonly property var planner: typeof prizmaPlanner === "undefined" ? null : prizmaPlanner
    Connections { target: calendar.panel; function onOpenTasksRequested() { calendar.changePage("tasks") } }
    property string page: "month"
    property var importPreview: null
    property string importMessage: ""
    readonly property bool canImport: typeof planner?.previewIcs === "function" && !panel.presentationMode

    FileDialog {
        id: calendarFile
        title: Language.text("Yerel takvim dosyasını seç")
        fileMode: FileDialog.OpenFile
        nameFilters: ["iCalendar (*.ics)"]
        onAccepted: calendar.beginImport(selectedFile)
    }
    function beginImport(file) {
        if (!canImport) return
        clearImport()
        const preview = planner.previewIcs(file)
        if (preview.error) {
            importMessage = preview.error === "size" ? Language.text("Takvim dosyası sınırı aşıyor")
                : preview.error === "format" ? Language.text("Takvim biçimi desteklenmiyor")
                : Language.text("Takvim dosyası okunamadı")
        } else importPreview = preview
    }
    function clearImport() {
        if (importPreview?.token) planner?.cancelIcs(importPreview.token)
        importPreview = null
        importMessage = ""
    }
    function applyImport() {
        if (!canImport || !importPreview?.token) return
        const added = planner.confirmIcs(importPreview.token)
        importPreview = null
        importMessage = added >= 0 ? Language.text("%1 etkinlik içe aktarıldı").arg(added)
            : Language.text("Takvim içe aktarılamadı")
    }
    Component.onDestruction: if (importPreview?.token) planner?.cancelIcs(importPreview.token)
    property int selectedDay: 1
    Component.onCompleted: if (panel.dashboardDay) { selectedDay = panel.dashboardDay; panel.dashboardDay = 0; changePage("day") }
    readonly property string selectedDate: dateKey(selectedDay)
    readonly property int firstDay: (new Date(panel.calendarYear, panel.calendarMonth, 1).getDay() + 6) % 7
    readonly property int days: new Date(panel.calendarYear, panel.calendarMonth + 1, 0).getDate()
    readonly property bool currentMonth: panel.calendarMonth === panel.clock.getMonth()
        && panel.calendarYear === panel.clock.getFullYear()
    readonly property var allEvents: planner?.events ?? []
    // Check only the visible month: a long all-day event requires no expansion
    // into thousands of persistent or in-memory event records.
    readonly property var eventDates: {
        const dates = new Set()
        for (let day = 1; day <= days; ++day) {
            const date = dateKey(day)
            if (allEvents.some(event => onDate(event, date))) dates.add(date)
        }
        return dates
    }
    readonly property var dayEvents: allEvents.filter(event => onDate(event, selectedDate))
    spacing: 6

    function onDate(event, date) {
        return event.date === date || (event.allDay && event.endDate && event.date < date && date < event.endDate)
    }
    function dateKey(day) {
        return Qt.formatDate(new Date(panel.calendarYear, panel.calendarMonth, day), "yyyy-MM-dd")
    }
    function changePage(next) {
        clearImport()
        page = next
        titleInput.clear()
        linkInput.clear()
        timeInput.text = "09:00"
    }
    function submit() {
        if (!addButton.enabled)
            return
        const ok = page === "tasks" ? planner.addTask(titleInput.text)
            : planner.addEvent(selectedDate, timeInput.text, titleInput.text, linkInput.text)
        if (ok) {
            titleInput.clear()
            linkInput.clear()
            titleInput.forceActiveFocus()
        } else if (page === "day" && linkInput.text.trim()) {
            panel.report(Language.text("Kayıt eklenemedi. Bağlantıyı kontrol et."))
        } else {
            panel.report(Language.text("Kayıt eklenemedi."))
        }
    }

    component Field: PanelTextField {
        Layout.preferredHeight: 34
        font.pixelSize: Look.type(13)
    }

    RowLayout {
        Layout.fillWidth: true
        SectionHeading {
            Layout.fillWidth: true
            panel: calendar.panel
            title: calendar.page === "tasks" ? Language.text("Yapılacaklar") : calendar.page === "day"
                ? Language.locale().toString(new Date(calendar.panel.calendarYear,
                    calendar.panel.calendarMonth, calendar.selectedDay), "d MMMM yyyy") : Language.text("Takvim")
        }
    }
    RowLayout {
        visible: calendar.page === "month"
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            text: Language.locale().toString(new Date(calendar.panel.calendarYear, calendar.panel.calendarMonth, 1), "MMMM yyyy")
            color: calendar.panel.ink
            font { family: calendar.panel.typeface; pixelSize: Look.type(15); weight: Font.DemiBold }
        }
        PanelButton {
            Layout.preferredHeight: 30; Layout.preferredWidth: 32
            text: Language.text("Önceki ay"); glyph: "go-previous"; iconOnly: true
            onClicked: calendar.panel.changeMonth(-1)
        }
        PanelButton {
            objectName: "nextMonth"
            Layout.preferredHeight: 30; Layout.preferredWidth: 32
            text: Language.text("Sonraki ay"); glyph: "go-next"; iconOnly: true
            onClicked: calendar.panel.changeMonth(1)
        }
    }
    GridLayout {
        visible: calendar.page === "month"
        Layout.fillWidth: true
        Layout.fillHeight: true
        columns: 7
        columnSpacing: 3
        rowSpacing: 3
        Repeater {
            model: [Language.text("Pt"), Language.text("Sa"), Language.text("Ça"), Language.text("Pe"), Language.text("Cu"), Language.text("Ct"), Language.text("Pa")]
            delegate: Text {
                required property string modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 32
                Layout.preferredHeight: 16
                text: modelData
                color: calendar.panel.muted
                horizontalAlignment: Text.AlignHCenter
                font { family: calendar.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
            }
        }
        Repeater {
            model: 42
            delegate: Button {
                id: cell
                required property int index
                readonly property int day: index - calendar.firstDay + 1
                readonly property bool activeDay: day >= 1 && day <= calendar.days
                readonly property bool today: calendar.currentMonth && day === calendar.panel.clock.getDate()
                objectName: activeDay ? "calendarDay-" + day : ""
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 32
                Layout.preferredHeight: 22
                enabled: activeDay
                padding: 0
                text: activeDay ? String(day) : ""
                Accessible.name: activeDay ? Language.locale().toString(
                    new Date(calendar.panel.calendarYear, calendar.panel.calendarMonth, day), "d MMMM yyyy") : ""
                background: Rectangle {
                    radius: Look.corner(7)
                    color: cell.today ? calendar.panel.accent : cell.hovered || cell.activeFocus ? "#33e8dfff"
                        : cell.activeDay ? "#10e8dfff" : "transparent"
                    Halo {
                        tone: calendar.panel.glowTone
                        cornerRadius: Look.corner(7)
                        strength: cell.today ? 1.1 * calendar.panel.glow : 0
                        spread: 7
                    }
                    Rectangle {
                        anchors { bottom: parent.bottom; bottomMargin: 1; horizontalCenter: parent.horizontalCenter }
                        visible: cell.activeDay && calendar.eventDates.has(calendar.dateKey(cell.day))
                        width: 4; height: 3; radius: 2
                        color: cell.today ? "#171322" : calendar.panel.accent
                    }
                }
                contentItem: Text {
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: cell.text
                    color: cell.today ? "#171322" : calendar.panel.ink
                    font { family: calendar.panel.typeface; pixelSize: Look.bodySize; weight: cell.today ? Font.Bold : Font.Medium }
                }
                onClicked: {
                    calendar.selectedDay = day
                    calendar.changePage("day")
                }
            }
        }
    }

    RowLayout {
        visible: calendar.page !== "month"
        Layout.fillWidth: true
        Field {
            id: timeInput
            objectName: "plannerTime"
            visible: calendar.page === "day"
            Layout.preferredWidth: 64
            text: "09:00"
            inputMask: "99:99"
            validator: RegularExpressionValidator { regularExpression: /([01][0-9]|2[0-3]):[0-5][0-9]/ }
            Accessible.name: Language.text("Başlangıç saati")
            onAccepted: titleInput.forceActiveFocus()
        }
        Field {
            id: titleInput
            objectName: "plannerTitle"
            Layout.fillWidth: true
            Layout.minimumWidth: 20
            placeholderText: calendar.page === "tasks" ? Language.text("Yeni görev") : Language.text("Etkinlik adı")
            Accessible.name: placeholderText
            onAccepted: calendar.submit()
        }
        PanelButton {
            id: addButton
            objectName: "plannerAdd"
            Layout.preferredWidth: 34; Layout.preferredHeight: 34
            iconOnly: true; glyph: "list-add"; text: Language.text("Ekle")
            enabled: !!calendar.planner && titleInput.text.trim() !== ""
                && (calendar.page === "tasks" || timeInput.acceptableInput)
            onClicked: calendar.submit()
        }
    }
    Field {
        id: linkInput
        objectName: "plannerLink"
        visible: calendar.page === "day"
        Layout.fillWidth: true
        placeholderText: Language.text("Toplantı bağlantısı (isteğe bağlı)")
        Accessible.name: placeholderText
        onAccepted: calendar.submit()
    }
    ListView {
        id: entries
        visible: calendar.page !== "month"
        Layout.fillHeight: true
        Layout.fillWidth: true
        clip: true
        spacing: 3
        model: calendar.page === "tasks" ? (calendar.planner?.tasks ?? []) : calendar.dayEvents
        ScrollBar.vertical: ScrollBar {}
        EmptyState {
            anchors.centerIn: parent
            visible: entries.count === 0
            symbol: calendar.page === "tasks" ? "check" : "calendar"
            title: calendar.page === "tasks" ? Language.text("Henüz görev yok.") : Language.text("Bu gün için etkinlik yok.")
        }
        delegate: RowLayout {
            id: entry
            required property var modelData
            width: entries.width - 6
            spacing: 5
            CheckBox {
                visible: calendar.page === "tasks"
                checked: entry.modelData.completed ?? false
                Accessible.name: entry.modelData.title
                onClicked: if (!calendar.planner.setCompleted(entry.modelData.id, checked))
                    calendar.panel.report(Language.text("Görev güncellenemedi."))
            }
            Text {
                visible: calendar.page === "day"
                text: entry.modelData.allDay ? Language.text("Tüm gün") : entry.modelData.time ?? ""
                color: calendar.panel.accent
                font { family: calendar.panel.typeface; pixelSize: Look.bodySize }
            }
            Text {
                Layout.fillWidth: true
                text: entry.modelData.title
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: entry.modelData.completed ? calendar.panel.muted : calendar.panel.ink
                font { family: calendar.panel.typeface; pixelSize: Look.type(13); strikeout: entry.modelData.completed ?? false }
            }
            PanelButton {
                objectName: "plannerJoin"
                visible: calendar.page === "day" && !!entry.modelData.link
                Layout.preferredHeight: 28
                text: Language.text("Katıl")
                accent: calendar.panel.accent
                onClicked: calendar.panel.joinEvent(entry.modelData.id)
            }
            PanelButton {
                visible: calendar.page === "day"
                Layout.preferredWidth: 28; Layout.preferredHeight: 30
                iconOnly: true; symbol: "calendar"; text: Language.text("Takvim uygulamasında aç")
                onClicked: if (!calendar.planner.openInCalendar(entry.modelData.id))
                    calendar.panel.report(Language.text("Takvim uygulaması açılamadı."))
            }
            PanelButton {
                Layout.preferredWidth: 28; Layout.preferredHeight: 30
                iconOnly: true; glyph: "edit-delete"; text: Language.text("Sil")
                onClicked: {
                    const ok = calendar.page === "tasks" ? calendar.planner.removeTask(entry.modelData.id)
                        : calendar.planner.removeEvent(entry.modelData.id)
                    if (!ok) calendar.panel.report(Language.text("Kayıt silinemedi."))
                }
            }
        }
    }
    PanelCard {
        objectName: "calendarImportPreview"
        visible: calendar.page === "month" && !!calendar.importPreview
        Layout.fillWidth: true
        Layout.preferredHeight: importContents.implicitHeight + Look.gap * 2
        ColumnLayout {
            id: importContents
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: Look.gap
            spacing: Look.unit
            Text {
                Layout.fillWidth: true
                text: Language.text("%1 yeni · %2 mevcut · %3 atlandı")
                    .arg(calendar.importPreview?.count ?? 0).arg(calendar.importPreview?.duplicates ?? 0).arg(calendar.importPreview?.skipped ?? 0)
                textFormat: Text.PlainText
                color: calendar.panel.ink
                font { family: calendar.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
            }
            Text {
                Layout.fillWidth: true
                visible: text !== ""
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: Array.from(calendar.importPreview?.titles ?? []).join(" · ")
                color: calendar.panel.muted
                font { family: calendar.panel.typeface; pixelSize: Look.captionSize }
            }
            Text {
                objectName: "calendarImportAddOnly"
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                text: Language.text("Yalnız yeni etkinlikler eklenir. Mevcut kayıtlar değişmez.")
                color: calendar.panel.muted
                font { family: calendar.panel.typeface; pixelSize: Look.captionSize }
            }
            RowLayout {
                Item { Layout.fillWidth: true }
                PanelButton {
                    objectName: "calendarCancelImport"
                    Layout.preferredHeight: 28
                    text: Language.text("Vazgeç")
                    onClicked: calendar.clearImport()
                }
                PanelButton {
                    objectName: "calendarConfirmImport"
                    Layout.preferredHeight: 28
                    text: Language.text("İçe aktar")
                    enabled: !!calendar.importPreview?.token && calendar.canImport
                    accent: calendar.panel.accent
                    onClicked: calendar.applyImport()
                }
            }
        }
    }
    Text {
        objectName: "calendarImportStatus"
        visible: calendar.page === "month" && calendar.importMessage !== ""
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: calendar.importMessage
        color: calendar.panel.muted
        font { family: calendar.panel.typeface; pixelSize: Look.captionSize }
    }
    RowLayout {
        Layout.fillWidth: true
        PanelButton {
            visible: calendar.page !== "month"
            objectName: "plannerMonth"
            Layout.preferredHeight: 30
            glyph: "go-previous"; text: Language.text("Takvim")
            onClicked: calendar.changePage("month")
        }
        PanelButton {
            objectName: "calendarImport"
            visible: calendar.page === "month" && calendar.canImport && !calendar.importPreview
            Layout.preferredHeight: 30
            symbol: "folder"; text: Language.text("ICS içe aktar")
            onClicked: calendarFile.open()
        }
        Item { Layout.fillWidth: true }
        PanelButton {
            objectName: "plannerTasks"
            visible: calendar.page !== "tasks"
            Layout.preferredHeight: 30
            glyph: "view-task"; text: Language.text("Yapılacaklar")
            onClicked: calendar.changePage("tasks")
        }
    }
}
