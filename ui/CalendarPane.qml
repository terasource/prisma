pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "CalendarIntervals.js" as Intervals
import "TaskExport.js" as TaskExport
import "TaskDates.js" as TaskDates
import "ChecklistOrder.js" as ChecklistOrder
import "TaskTitles.js" as TaskTitles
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
    readonly property bool tasksPrivate: panel.presentationMode === true || panel.safeMode === true
        || panel.tools?.presentationMode === true || panel.tools?.clipboardPrivate === true
    readonly property bool checklistCapable: typeof planner?.addChecklistItem === "function"
        && typeof planner?.setChecklistItemCompleted === "function" && typeof planner?.removeChecklistItem === "function"
    readonly property var taskRows: page === "tasks" && !tasksPrivate ? Array.from(planner?.tasks ?? []) : []
    readonly property var taskUndo: page === "tasks" && !tasksPrivate ? (planner?.taskUndo ?? ({})) : ({})
    readonly property bool dueDateCapable: typeof planner?.addTaskWithDueDate === "function"
        && typeof planner?.setTaskDueDate === "function"
    readonly property string localToday: Qt.formatDate(panel.clock, "yyyy-MM-dd")
    property string taskDateFilter: "all"
    readonly property var taskDateFilters: [
        {id:"all", label:Language.text("Tüm görevler")},
        {id:"overdue", label:Language.text("Gecikmiş")},
        {id:"today", label:Language.text("Bugün son")},
        {id:"upcoming", label:Language.text("Yaklaşan")},
        {id:"none", label:Language.text("Son tarihsiz")}
    ]
    // Keep the unfiltered records for editor identity/undo checks. Changing a
    // view or crossing midnight never changes a task or closes a valid editor.
    readonly property var visibleTaskRows: !tasksPrivate && page === "tasks"
        ? TaskDates.filterRows(taskRows, dueDateCapable ? taskDateFilter : "all", localToday) : []
    function setTaskDateFilter(mode) {
        if (tasksPrivate || page !== "tasks" || !dueDateCapable ||
                !taskDateFilters.some(option => option.id === mode)) return
        taskDateFilter = mode
        entries.positionViewAtBeginning()
    }

    property string dueTaskId: ""
    property var dueTaskBefore: null
    readonly property var selectedDueTask: !tasksPrivate && dueTaskId
        ? taskRows.find(task => task.id === dueTaskId) ?? null : null
    function openDueEditor(taskId) {
        if (tasksPrivate || page !== "tasks" || !dueDateCapable) return
        const task = taskRows.find(row => row.id === taskId)
        const previous = TaskDates.current(task)
        if (previous === null) return
        dueTaskId = taskId
        dueTaskBefore = previous
        dueEdit.text = previous
        dueEditError.text = ""
        dueDialog.open()
    }
    function clearDueDraft() {
        dueTaskId = ""
        dueTaskBefore = null
        dueEdit?.clear()
        if (dueEditError) dueEditError.text = ""
    }
    function closeDueEditor() {
        dueDialog?.close()
        clearDueDraft()
    }
    function saveDueDate() {
        if (tasksPrivate || page !== "tasks" || !dueDateCapable || !dueDialog.visible ||
                !dueTaskId || !TaskDates.isOptionalDate(dueEdit.text)) return
        // Re-read even without a change signal. A stale draft cannot overwrite
        // a changed date or a deleted task. Backend also compares the old value.
        const task = Array.from(planner.tasks ?? []).find(row => row.id === dueTaskId)
        if (TaskDates.current(task) !== dueTaskBefore || dueTaskBefore === null) {
            closeDueEditor()
            panel.report(Language.text("Görev değişti. Tarihi yeniden düzenle."))
            return
        }
        if (planner.setTaskDueDate(dueTaskId, dueEdit.text, dueTaskBefore)) closeDueEditor()
        else dueEditError.text = Language.text("Son tarih kaydedilemedi.")
    }
    onSelectedDueTaskChanged: if (dueDialog?.visible && dueTaskId &&
        TaskDates.current(selectedDueTask) !== dueTaskBefore) closeDueEditor()

    readonly property bool taskRenameCapable: typeof planner?.renameTask === "function"
    readonly property bool stepRenameCapable: checklistCapable && typeof planner?.renameChecklistItem === "function"
    property string renameTaskId: ""
    property string renameStepId: ""
    property var renameExpected: null
    readonly property var selectedRenameRecord: !tasksPrivate && renameTaskId
        ? TaskTitles.target(taskRows, renameTaskId, renameStepId) : null
    function openTitleEditor(taskId, itemId) {
        if (tasksPrivate || page !== "tasks" || titleDialog.visible) return
        if (itemId === "" ? !taskRenameCapable : !stepRenameCapable ||
                !checklistDialog.visible || exportingTask || checklistTaskId !== taskId) return
        const record = TaskTitles.target(taskRows, taskId, itemId)
        const previous = TaskTitles.expectedTitle(record, itemId)
        if (previous === null) return
        renameTaskId = taskId
        renameStepId = itemId
        renameExpected = previous
        titleDraft.text = previous
        titleError.text = ""
        titleDialog.open()
    }
    function clearTitleDraft() {
        renameTaskId = ""
        renameStepId = ""
        renameExpected = null
        titleDraft?.clear()
        if (titleError) titleError.text = ""
    }
    function closeTitleEditor() {
        titleDialog?.close()
        clearTitleDraft()
    }
    function saveTitle() {
        if (tasksPrivate || page !== "tasks" || !titleDialog.visible || !renameTaskId ||
                renameExpected === null || TaskTitles.normalize(titleDraft.text, renameStepId) === null) return
        const taskId = renameTaskId, itemId = renameStepId, previous = renameExpected
        if (itemId === "" ? !taskRenameCapable : !stepRenameCapable ||
                !checklistDialog.visible || exportingTask || checklistTaskId !== taskId) return
        // Compare the currently provided exact record even without a signal.
        // The backend refreshes its store and performs the same title CAS.
        const record = TaskTitles.target(Array.from(planner.tasks ?? []), taskId, itemId)
        if (TaskTitles.expectedTitle(record, itemId) !== previous) {
            closeTitleEditor()
            panel.report(Language.text("Başlık değişti. Yeniden düzenle."))
            return
        }
        const ok = itemId === "" ? planner.renameTask(taskId, titleDraft.text, previous)
            : planner.renameChecklistItem(taskId, itemId, titleDraft.text, previous)
        if (ok) closeTitleEditor()
        else titleError.text = Language.text("Başlık kaydedilemedi.")
    }
    onSelectedRenameRecordChanged: if (titleDialog?.visible && renameTaskId &&
        TaskTitles.expectedTitle(selectedRenameRecord, renameStepId) !== renameExpected) closeTitleEditor()

    property string checklistTaskId: ""
    readonly property var selectedChecklistTask: !tasksPrivate && checklistTaskId
        ? taskRows.find(task => task.id === checklistTaskId) ?? null : null
    readonly property var selectedChecklist: selectedChecklistTask && !selectedChecklistTask.checklistUnavailable
        ? Array.from(selectedChecklistTask.checklist ?? []) : []
    readonly property int checklistDone: selectedChecklist.filter(item => item.completed === true).length
    readonly property int checklistLimit: planner?.checklistLimit ?? 24
    readonly property bool checklistMoveCapable: checklistCapable && typeof planner?.moveChecklistItem === "function"
    property int checklistFocusGeneration: 0
    function canMoveChecklistStep(itemId, direction) {
        return !tasksPrivate && page === "tasks" && checklistMoveCapable && !exportingTask &&
            ChecklistOrder.plan(selectedChecklist, itemId, direction, checklistLimit) !== null
    }
    function focusMovedChecklist(taskId, proposal, generation) {
        if (tasksPrivate || page !== "tasks" || exportingTask || !checklistDialog.visible ||
                checklistTaskId !== taskId || checklistFocusGeneration !== generation ||
                !ChecklistOrder.matches(selectedChecklist, proposal.after, checklistLimit)) return
        steps.positionViewAtIndex(proposal.index, ListView.Contain)
        steps.forceLayout()
        const row = steps.itemAtIndex(proposal.index)
        if (row && row.modelData?.id === proposal.id) row.focusMove(proposal.direction)
    }
    function moveChecklistStep(itemId, direction) {
        if (tasksPrivate || page !== "tasks" || !checklistDialog.visible || exportingTask ||
                !selectedChecklistTask || !checklistMoveCapable) return
        const proposal = ChecklistOrder.plan(selectedChecklist, itemId, direction, checklistLimit)
        if (!proposal) return
        const taskId = checklistTaskId
        // Guard the actual task even if a producer changed without notification.
        // The backend repeats the same exact-order check after settings sync.
        const liveTask = Array.from(planner.tasks ?? []).find(task => task.id === taskId)
        const raw = liveTask?.checklist
        if (!liveTask || liveTask.checklistUnavailable || !raw || typeof raw !== "object" ||
                !Number.isInteger(raw.length) || raw.length < 0 || raw.length > checklistLimit ||
                !ChecklistOrder.matches(Array.from(raw), proposal.before, checklistLimit)) {
            checklistError.text = Language.text("Kontrol listesi değişti. Görevleri yeniden aç.")
            return
        }
        checklistError.text = ""
        if (!planner.moveChecklistItem(taskId, proposal.id, proposal.direction, proposal.before)) {
            checklistError.text = Language.text("Alt görev sırası kaydedilemedi.")
            return
        }
        const generation = ++checklistFocusGeneration
        Qt.callLater(() => calendar.focusMovedChecklist(taskId, proposal, generation))
    }

    property bool exportingTask: false
    property var taskExportReview: null
    property bool taskCopyRequested: false
    // Qt exposes QVariantList as a sequence, not necessarily a JS Array. Adapt
    // only the selected task's known fields; the projection still validates them.
    function exportCandidate(task) {
        if (!task || task.checklistUnavailable) return null
        const raw = task.checklist
        if (raw !== undefined && (!raw || typeof raw !== "object" || !Number.isInteger(raw.length)
                || raw.length < 0 || raw.length > checklistLimit)) return null
        return {id: task.id, title: task.title, completed: task.completed,
            checklist: raw === undefined ? [] : Array.from(raw)}
    }
    readonly property var taskExportCandidate: exportCandidate(selectedChecklistTask)
    function currentExportCandidate() {
        if (tasksPrivate || page !== "tasks" || !checklistTaskId || !checklistDialog.visible) return null
        const task = Array.from(planner?.tasks ?? []).find(row => row.id === checklistTaskId)
        return exportCandidate(task)
    }
    readonly property bool taskExportFresh: exportingTask && !tasksPrivate && page === "tasks"
        && TaskExport.matches(taskExportReview, taskExportCandidate)
    onTaskExportFreshChanged: if (exportingTask && !taskExportFresh) {
        taskExportReview = null
        taskCopyRequested = false
    }
    function clearTaskExport() {
        exportingTask = false
        taskExportReview = null
        taskCopyRequested = false
    }
    function beginTaskExport() {
        if (tasksPrivate || page !== "tasks" || !checklistDialog.visible || !selectedChecklistTask) return
        const preview = TaskExport.prepare(currentExportCandidate())
        if (!preview || !TaskExport.matches(preview, taskExportCandidate)) {
            checklistError.text = Language.text("Görev dışa aktarılamıyor.")
            return
        }
        taskExportReview = preview
        taskCopyRequested = false
        exportingTask = true
    }
    function copyTaskExport() {
        if (tasksPrivate || page !== "tasks" || !checklistDialog.visible || !taskExportFresh
            || typeof panel.clips?.copy !== "function") return
        if (!TaskExport.matches(taskExportReview, currentExportCandidate())) {
            taskExportReview = null
            taskCopyRequested = false
            return
        }
        panel.clips.copy(taskExportReview.text)
        taskCopyRequested = true
    }
    function openChecklist(taskId) {
        if (page !== "tasks" || tasksPrivate || !checklistCapable ||
            !taskRows.some(task => task.id === taskId && !task.checklistUnavailable)) return
        ++checklistFocusGeneration
        checklistTaskId = taskId
        checklistDialog.open()
    }
    function undoTaskRemoval() {
        const token = taskUndo.token
        if (tasksPrivate || page !== "tasks" || !token || typeof planner?.undoTaskDeletion !== "function") return
        if (!planner.undoTaskDeletion(token))
            panel.report(Language.text("Silme geri alınamadı. Kayıt değişmiş olabilir."))
    }
    function addChecklistStep() {
        if (tasksPrivate || page !== "tasks" || !selectedChecklistTask || !checklistCapable
            || selectedChecklist.length >= checklistLimit || !checklistDraft.text.trim()) return
        if (planner.addChecklistItem(checklistTaskId, checklistDraft.text)) {
            checklistDraft.clear()
            checklistDraft.forceActiveFocus()
        } else checklistError.text = Language.text("Alt görev eklenemedi.")
    }
    onSelectedChecklistTaskChanged: if (!selectedChecklistTask && checklistDialog?.visible) checklistDialog.close()
    onTasksPrivateChanged: if (tasksPrivate) {
        closeEventEditor()
        closeTitleEditor()
        ++checklistFocusGeneration
        clearTaskExport()
        checklistDialog?.close()
        closeDueEditor()
        newDueDate?.clear()
        checklistTaskId = ""
        checklistDraft?.clear()
        titleInput?.clear()
        linkInput?.clear()
        endInput?.clear()
        if (timeInput) timeInput.text = "09:00"
        sourceFilter = "all"
        taskDateFilterBox?.popup?.close()
        taskDateFilter = "all"
        clearImport()
        calendarFile.close()
    }
    readonly property bool eventEditCapable: typeof planner?.reviewLocalEvent === "function"
        && typeof planner?.updateLocalEvent === "function" && typeof planner?.cancelLocalEventEdit === "function"
    property var eventEditReview: null
    property string eventEditExpected: ""
    readonly property var selectedEventEdit: !tasksPrivate && eventEditReview
        ? allEvents.find(event => event.id === eventEditReview.id) ?? null : null
    function eventSnapshot(event) { return event ? JSON.stringify(event) : "" }
    function canEditEvent(event) {
        return eventEditCapable && page === "day" && !tasksPrivate && event?.sourceKind === "local"
            && !event.kind && !event.allDay
    }
    function openEventEditor(eventId) {
        if (!canEditEvent(allEvents.find(row => row.id === eventId))) return
        closeEventEditor()
        const review = planner.reviewLocalEvent(eventId)
        if (!review?.token || review.id !== eventId) {
            if (review?.token) planner.cancelLocalEventEdit(review.token)
            panel.report(Language.text("Bu yerel etkinlik düzenlenemiyor."))
            return
        }
        const event = Array.from(planner.events ?? []).find(row => row.id === eventId)
        if (!canEditEvent(event)) { planner.cancelLocalEventEdit(review.token); return }
        eventEditExpected = eventSnapshot(event)
        eventEditReview = review
        eventEditDialog.titleText = review.title
        eventEditDialog.dateText = review.date
        eventEditDialog.startText = review.time
        eventEditDialog.endText = review.endTime
        eventEditDialog.linkText = review.link
        eventEditDialog.failureText = ""
        eventEditDialog.open()
    }
    function clearEventEditor() {
        const review = eventEditReview
        eventEditReview = null
        eventEditExpected = ""
        if (review?.token) planner?.cancelLocalEventEdit(review.token)
        eventEditDialog?.clearFields()
    }
    function closeEventEditor() { eventEditDialog?.close(); clearEventEditor() }
    onSelectedEventEditChanged: if (eventEditDialog?.visible && eventEditExpected
        && eventSnapshot(selectedEventEdit) !== eventEditExpected) closeEventEditor()
    readonly property string eventEditValidation: {
        if (!eventEditReview || tasksPrivate) return ""
        if (!TaskTitles.normalize(eventEditDialog.titleText,"")) return "title"
        if (!eventEditDialog.dateText || !TaskDates.isOptionalDate(eventEditDialog.dateText)
            || !/^(?:[01][0-9]|2[0-3]):[0-5][0-9]$/.test(eventEditDialog.startText)) return "format"
        if (eventEditReview.timed) {
            if (!eventEditDialog.endText) return "type"
            return Intervals.manualEndError(eventEditDialog.startText,eventEditDialog.endText)
                || (typeof planner?.timedEventTimeError === "function"
                    ? planner.timedEventTimeError(eventEditDialog.dateText,eventEditDialog.startText,eventEditDialog.endText) : "format")
        }
        return ""
    }
    function eventEditErrorText(error) {
        return Language.text(({title:"Geçerli bir başlık gir.", format:"Tarih YYYY-MM-DD ve saat SS:DD biçiminde olmalı.",
            type:"Süreli etkinlikte bitiş saati zorunludur.", order:"Bitiş, aynı gün başlangıçtan sonra olmalı.",
            zone:"Bu saat diliminde saat yok veya iki kez oluşuyor. Başka bir saat seç.", duration:"Geçerli süre 25 saati aşamaz.",
            link:"Geçerli bir toplantı bağlantısı gir.", write:"Etkinlik kaydedilemedi."})[error] ?? "")
    }
    function saveEventEditor() {
        const review = eventEditReview
        if (tasksPrivate || page !== "day" || !eventEditDialog.visible || !review?.token || eventEditValidation) return
        const current = Array.from(planner.events ?? []).find(event => event.id === review.id)
        if (!canEditEvent(current) || eventSnapshot(current) !== eventEditExpected) {
            closeEventEditor()
            panel.report(Language.text("Etkinlik değişti. Yeniden düzenle."))
            return
        }
        const error = planner.updateLocalEvent(review.token,eventEditDialog.dateText,eventEditDialog.startText,
            review.timed ? eventEditDialog.endText : "",eventEditDialog.titleText,eventEditDialog.linkText)
        if (error === "") closeEventEditor()
        else if (error === "stale" || error === "write") {
            closeEventEditor()
            panel.report(Language.text(error === "stale" ? "Etkinlik değişti. Yeniden düzenle." : "Etkinlik kaydedilemedi."))
        } else eventEditDialog.failureText = eventEditErrorText(error)
    }

    property var importPreview: null
    property string importMessage: ""
    readonly property bool canImport: typeof planner?.previewIcs === "function" && !tasksPrivate
    readonly property bool canLabelImport: canImport && typeof planner?.previewLabeledIcs === "function"

    FileDialog {
        id: calendarFile
        title: Language.text("Yerel takvim dosyasını seç")
        fileMode: FileDialog.OpenFile
        nameFilters: ["iCalendar (*.ics)"]
        onAccepted: calendar.beginImport(selectedFile)
        onRejected: calendarImportLabel.clear()
    }
    function beginImport(file) {
        if (!canImport) return
        const label = canLabelImport ? calendarImportLabel.text : ""
        clearImport()
        const preview = label !== "" ? planner.previewLabeledIcs(file, label) : planner.previewIcs(file)
        if (preview.error) {
            importMessage = preview.error === "size" ? Language.text("Takvim dosyası sınırı aşıyor")
                : preview.error === "format" ? Language.text("Takvim biçimi desteklenmiyor")
                : preview.error === "label" ? Language.text("Takvim etiketi geçersiz. En çok 40 harf, rakam, boşluk, tire veya alt çizgi kullan.")
                : preview.error === "labels" ? Language.text("En çok 32 farklı takvim etiketi kullanılabilir.")
                : Language.text("Takvim dosyası okunamadı")
        } else importPreview = preview
    }
    function clearImport() {
        if (importPreview?.token) planner?.cancelIcs(importPreview.token)
        importPreview = null
        importMessage = ""
        calendarImportLabel.clear()
    }
    function applyImport() {
        if (!canImport || !importPreview?.token) return
        const added = planner.confirmIcs(importPreview.token)
        importPreview = null
        importMessage = added >= 0 ? Language.text("%1 etkinlik içe aktarıldı").arg(added)
            : Language.text("Takvim içe aktarılamadı")
    }
    Component.onDestruction: {
        if (importPreview?.token) planner?.cancelIcs(importPreview.token)
        if (eventEditReview?.token) planner?.cancelLocalEventEdit(eventEditReview.token)
    }
    property int selectedDay: 1
    Component.onCompleted: if (panel.dashboardDay) { selectedDay = panel.dashboardDay; panel.dashboardDay = 0; changePage("day") }
    readonly property string selectedDate: dateKey(selectedDay)
    readonly property int firstDay: (new Date(panel.calendarYear, panel.calendarMonth, 1).getDay() + 6) % 7
    readonly property int days: new Date(panel.calendarYear, panel.calendarMonth + 1, 0).getDate()
    readonly property bool currentMonth: panel.calendarMonth === panel.clock.getMonth()
        && panel.calendarYear === panel.clock.getFullYear()
    property string sourceFilter: "all"
    property string labelFilter: "all"
    onSourceFilterChanged: labelFilter = "all"
    readonly property var allEvents: tasksPrivate ? [] : (planner?.events ?? [])
    function eventCalendarLabel(event) {
        return event.sourceKind === "ics" && typeof event.calendarLabel === "string"
            && event.calendarLabel.length <= 40 ? event.calendarLabel : ""
    }
    readonly property var labelOptions: {
        const options = [{id:"all", label:Language.text("Tüm ICS takvimleri")}]
        const labels = new Set()
        let unlabelled = false
        for (const event of allEvents) {
            if (event.sourceKind !== "ics") continue
            const label = eventCalendarLabel(event)
            if (!label) unlabelled = true
            else if (labels.size < 32) labels.add(label)
        }
        // Legacy entries stay accessible even though no filename/account is
        // retained. Distinct labels are explicit local grouping values only.
        if (labels.size && unlabelled) options.push({id:"unlabelled", label:Language.text("Etiketsiz ICS")})
        for (const label of Array.from(labels).sort((a,b) => a.localeCompare(b)))
            options.push({id:"label:" + label, label:label})
        return options
    }
    onLabelOptionsChanged: if (!labelOptions.some(option => option.id === labelFilter)) labelFilter = "all"
    function setLabelFilter(mode) {
        if (tasksPrivate || sourceFilter !== "ics" || page === "tasks" || !labelOptions.some(option => option.id === mode)) return
        labelFilter = mode
        entries.positionViewAtBeginning()
    }
    readonly property var filteredEvents: sourceFilter === "all" ? allEvents : allEvents.filter(event => {
        if ((event.sourceKind === "ics" ? "ics" : "local") !== sourceFilter) return false
        if (sourceFilter !== "ics" || labelFilter === "all") return true
        const label = eventCalendarLabel(event)
        return labelFilter === (label ? "label:" + label : "unlabelled")
    })
    // Check only the visible month: a long all-day event requires no expansion
    // into thousands of persistent or in-memory event records.
    readonly property var eventDates: {
        const dates = new Set()
        for (let day = 1; day <= days; ++day) {
            const date = dateKey(day)
            const bounds = Intervals.dayBounds(date)
            if (filteredEvents.some(event => Intervals.occursOn(event, date, bounds))) dates.add(date)
        }
        return dates
    }
    readonly property bool timedEventCapable: typeof planner?.addTimedEvent === "function"
        && typeof planner?.timedEventTimeError === "function"
    readonly property string endError: page === "day" && !tasksPrivate && timedEventCapable && endInput.text !== ""
        ? Intervals.manualEndError(timeInput.text,endInput.text)
            || planner.timedEventTimeError(selectedDate,timeInput.text,endInput.text) : ""
    readonly property var selectedDayBounds: Intervals.dayBounds(selectedDate)
    readonly property var dayEvents: filteredEvents.filter(event => Intervals.occursOn(event, selectedDate, selectedDayBounds))
    readonly property var conflictIds: page === "day" && !tasksPrivate ? Intervals.conflicts(dayEvents, selectedDayBounds) : new Set()
    spacing: 6

    function dateKey(day) {
        return Qt.formatDate(new Date(panel.calendarYear, panel.calendarMonth, day), "yyyy-MM-dd")
    }
    function changePage(next) {
        if (next === "tasks" && tasksPrivate) return
        closeEventEditor()
        closeTitleEditor()
        if (checklistDialog.visible) checklistDialog.close()
        closeDueEditor()
        newDueDate.clear()
        taskDateFilterBox?.popup?.close()
        if (next !== page) taskDateFilter = "all"
        clearImport()
        page = next
        titleInput.clear()
        linkInput.clear()
        endInput.clear()
        timeInput.text = "09:00"
    }
    function submit() {
        if (!addButton.enabled || tasksPrivate)
            return
        const ok = page === "tasks" ? (dueDateCapable && newDueDate.text !== ""
            ? planner.addTaskWithDueDate(titleInput.text,newDueDate.text) : planner.addTask(titleInput.text))
            : timedEventCapable && endInput.text !== ""
                ? planner.addTimedEvent(selectedDate,timeInput.text,endInput.text,titleInput.text,linkInput.text)
                : planner.addEvent(selectedDate, timeInput.text, titleInput.text, linkInput.text)
        if (ok) {
            titleInput.clear()
            newDueDate.clear()
            linkInput.clear()
            endInput.clear()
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
    component TaskCheck: CheckBox {
        id: checkControl
        padding: 0
        implicitHeight: 28
        hoverEnabled: true
        background: Item {}
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        indicator: Rectangle {
            implicitWidth: 18; implicitHeight: 18
            x: 3; anchors.verticalCenter: parent.verticalCenter
            radius: Look.corner(4)
            color: checkControl.checked ? calendar.panel.accent : Look.raised
            border.width: checkControl.visualFocus ? 2 : 1
            border.color: checkControl.visualFocus ? calendar.panel.accent : Look.hairline
            SymbolIcon {
                anchors.centerIn: parent
                width: 12; height: 12
                visible: checkControl.checked
                name: "check"; ink: Look.foregroundFor(calendar.panel.accent)
            }
        }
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
        visible: calendar.page !== "tasks" && !calendar.tasksPrivate && !calendar.importPreview
        Layout.fillWidth: true
        spacing: Look.unit
        Repeater {
            model: [{id:"all",label:Language.text("Tümü"),name:"calendarSourceAll"},
                    {id:"local",label:Language.text("Yerel"),name:"calendarSourceLocal"},
                    {id:"ics",label:Language.text("ICS"),name:"calendarSourceIcs"}]
            delegate: PanelButton {
                required property var modelData
                objectName: modelData.name
                Layout.fillWidth: true
                Layout.minimumWidth: 30
                Layout.preferredHeight: 25
                text: modelData.label
                selected: calendar.sourceFilter === modelData.id
                accent: calendar.panel.accent
                Accessible.description: modelData.id === "ics" ? Language.text("İçe aktarılmış takvim kayıtları")
                    : modelData.id === "local" ? Language.text("Prisma yerel kayıtları") : Language.text("Tüm takvim kayıtları")
                onClicked: if (!calendar.tasksPrivate) calendar.sourceFilter = modelData.id
            }
        }
    }
    PanelComboBox {
        objectName: "calendarLabelFilter"
        visible: calendar.page !== "tasks" && !calendar.tasksPrivate && !calendar.importPreview
            && calendar.sourceFilter === "ics" && calendar.labelOptions.length > 1
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredHeight: 27
        model: calendar.labelOptions
        textRole: "label"; valueRole: "id"
        currentIndex: Math.max(0, model.findIndex(option => option.id === calendar.labelFilter))
        Accessible.name: Language.text("İçe aktarılan takvimi filtrele")
        accent: calendar.panel.accent
        onActivated: index => calendar.setLabelFilter(model[index].id)
    }
    RowLayout {
        visible: calendar.page === "month" && !calendar.importPreview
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
        visible: calendar.page === "month" && !calendar.importPreview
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
                        objectName: cell.activeDay ? "calendarDot-" + cell.day : ""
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
        visible: calendar.page !== "month" && !calendar.tasksPrivate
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
            onAccepted: {
                if (endInput.visible) endInput.forceActiveFocus()
                else titleInput.forceActiveFocus()
            }
        }
        Field {
            id: endInput
            objectName: "plannerEndTime"
            visible: calendar.page === "day" && calendar.timedEventCapable
            Layout.preferredWidth: 88
            maximumLength: 5
            placeholderText: Language.text("Bitiş (ops.)")
            validator: RegularExpressionValidator { regularExpression: /([01][0-9]|2[0-3]):[0-5][0-9]/ }
            Accessible.name: Language.text("Bitiş saati (isteğe bağlı, aynı gün)")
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
        Field {
            id: newDueDate
            objectName: "plannerNewDueDate"
            visible: calendar.page === "tasks" && calendar.dueDateCapable
            Layout.preferredWidth: 122
            Layout.minimumWidth: 96
            maximumLength: 10
            placeholderText: Language.text("Son tarih")
            Accessible.name: Language.text("Son tarih (ops.)")
            Accessible.description: Language.text("Geçerli tarihi YYYY-MM-DD biçiminde gir.")
            PanelToolTip {
                visible: newDueDate.hovered && !newDueDate.activeFocus
                text: Language.text("Son tarih (ops.)") + " · YYYY-MM-DD"
            }
            onAccepted: calendar.submit()
        }
        PanelButton {
            id: addButton
            objectName: "plannerAdd"
            Layout.preferredWidth: 34; Layout.preferredHeight: 34
            iconOnly: true; glyph: "list-add"; text: Language.text("Ekle")
            enabled: !!calendar.planner && !calendar.tasksPrivate && titleInput.text.trim() !== ""
                && (calendar.page === "tasks" ? (!calendar.dueDateCapable || TaskDates.isOptionalDate(newDueDate.text))
                    : timeInput.acceptableInput && !calendar.endError)
            onClicked: calendar.submit()
        }
    }
    Text {
        objectName: "plannerNewDueDateError"
        visible: calendar.page === "tasks" && !calendar.tasksPrivate && calendar.dueDateCapable
            && !TaskDates.isOptionalDate(newDueDate.text)
        Layout.fillWidth: true
        text: Language.text("Geçerli tarihi YYYY-MM-DD biçiminde gir.")
        color: Look.light ? "#963c25" : "#ffad9d"
        wrapMode: Text.WordWrap
        font { family: calendar.panel.typeface; pixelSize: Look.captionSize }
    }
    Field {
        id: linkInput
        objectName: "plannerLink"
        visible: calendar.page === "day" && !calendar.tasksPrivate
        Layout.fillWidth: true
        placeholderText: Language.text("Toplantı bağlantısı (isteğe bağlı)")
        Accessible.name: placeholderText
        onAccepted: calendar.submit()
    }
    Text {
        objectName: "plannerEndError"
        visible: calendar.page === "day" && !calendar.tasksPrivate && calendar.endError !== ""
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: Language.text(({format:"Bitiş saati SS:DD biçiminde olmalı.",
            order:"Bitiş, aynı gün başlangıçtan sonra olmalı.",
            zone:"Bu saat diliminde saat yok veya iki kez oluşuyor. Başka bir saat seç.",
            duration:"Geçerli süre 25 saati aşamaz."})[calendar.endError] ?? "")
        color: Look.light ? "#963c25" : "#ffad9d"
        font { family: calendar.panel.typeface; pixelSize: Look.captionSize }
    }
    Text {
        objectName: "calendarConflictSummary"
        visible: calendar.page === "day" && !calendar.tasksPrivate && calendar.conflictIds.size > 0
        Layout.fillWidth: true
        text: Language.text("%1 etkinliğin saati çakışıyor · seçili kaynak").arg(calendar.conflictIds.size)
        color: Look.light ? "#963c25" : "#ffad9d"
        elide: Text.ElideRight
        textFormat: Text.PlainText
        font { family: calendar.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
        Accessible.name: text
    }
    RowLayout {
        visible: calendar.page === "tasks" && !calendar.tasksPrivate && calendar.dueDateCapable
        Layout.fillWidth: true
        spacing: Look.gap
        PanelComboBox {
            id: taskDateFilterBox
            objectName: "plannerTaskDateFilter"
            Layout.preferredWidth: 155
            Layout.minimumWidth: 118
            Layout.preferredHeight: 27
            model: calendar.taskDateFilters
            textRole: "label"; valueRole: "id"
            currentIndex: Math.max(0, model.findIndex(option => option.id === calendar.taskDateFilter))
            Accessible.name: Language.text("Son tarihe göre filtrele")
            Accessible.description: Language.text("Tarihli filtreler yalnız tamamlanmamış görevleri, son tarihsiz filtre ise tarihi olmayan görevleri gösterir.")
            accent: calendar.panel.accent
            onActivated: index => calendar.setTaskDateFilter(model[index].id)
        }
        Text {
            objectName: "plannerTaskDateCount"
            Layout.fillWidth: true; Layout.minimumWidth: 0
            horizontalAlignment: Text.AlignRight
            text: !calendar.tasksPrivate && calendar.page === "tasks" && calendar.dueDateCapable
                ? Language.text("%1 / %2 görev").arg(calendar.visibleTaskRows.length).arg(calendar.taskRows.length) : ""
            textFormat: Text.PlainText; elide: Text.ElideRight
            color: calendar.panel.muted
            font { family: calendar.panel.typeface; pixelSize: Look.captionSize }
            Accessible.name: text
        }
    }
    ListView {
        id: entries
        objectName: "calendarEntries"
        visible: calendar.page !== "month"
        Layout.fillHeight: true
        Layout.fillWidth: true
        clip: true
        spacing: 3
        model: calendar.page === "tasks" ? calendar.visibleTaskRows : calendar.dayEvents
        ScrollBar.vertical: ScrollBar {}
        EmptyState {
            objectName: "plannerTaskEmpty"
            anchors.centerIn: parent
            visible: entries.count === 0
            symbol: calendar.page === "tasks" ? "check" : "calendar"
            title: calendar.page === "tasks" ? Language.text(calendar.tasksPrivate ? "Görevler özel modda gizli."
                : calendar.dueDateCapable && calendar.taskDateFilter !== "all" && calendar.taskRows.length > 0
                    ? "Bu filtrede görev yok." : "Henüz görev yok.") : Language.text(calendar.tasksPrivate ? "Etkinlikler özel modda gizli." : calendar.sourceFilter === "all" ? "Bu gün için etkinlik yok." : "Bu kaynakta etkinlik yok.")
        }
        delegate: RowLayout {
            id: entry
            required property var modelData
            required property int index
            readonly property var items: calendar.page === "tasks" ? Array.from(modelData.checklist ?? []) : []
            readonly property int checkedItems: items.filter(item => item.completed === true).length
            readonly property var timing: calendar.page === "day" ? Intervals.timeLabel(modelData,calendar.selectedDayBounds) : ({})
            readonly property string dueStatus: calendar.page === "tasks" && !calendar.tasksPrivate
                ? TaskDates.status(modelData, calendar.localToday) : "none"
            readonly property bool overlaps: calendar.page === "day" && !calendar.tasksPrivate && calendar.conflictIds.has(modelData.id)
            width: entries.width - 6
            spacing: 5
            TaskCheck {
                id: taskCheck
                objectName: "plannerTaskToggle" + entry.index
                Layout.preferredWidth: 26
                visible: calendar.page === "tasks" && !calendar.tasksPrivate
                checked: entry.modelData.completed ?? false
                Accessible.name: entry.modelData.title
                onClicked: {
                    if (calendar.tasksPrivate || !calendar.planner.setCompleted(entry.modelData.id, checked)) {
                        checked = Qt.binding(() => entry.modelData.completed ?? false)
                        calendar.panel.report(Language.text("Görev güncellenemedi."))
                    }
                }
            }
            ColumnLayout {
                visible: calendar.page === "day"
                spacing: 0
                Text {
                    objectName: "calendarEventTime" + entry.index
                    text: entry.modelData.allDay ? Language.text("Tüm gün")
                        : entry.timing.continues ? Language.text("Devam") : entry.timing.start ?? ""
                    color: calendar.panel.accent
                    font { family: calendar.panel.typeface; pixelSize: Look.bodySize }
                }
                Text {
                    objectName: "calendarEventEnd" + entry.index
                    visible: !!entry.timing.end || entry.timing.continuesAfter === true
                    text: entry.timing.continuesAfter ? "→ …" : "→ " + (entry.timing.end ?? "")
                    color: calendar.panel.muted
                    font { family: calendar.panel.typeface; pixelSize: Look.captionSize }
                    Accessible.name: entry.timing.continuesAfter ? Language.text("Sonraki güne devam eder")
                        : Language.text("Bitiş saati: %1").arg(entry.timing.end ?? "")
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 0
                Text {
                    Layout.fillWidth: true
                    text: entry.modelData.title
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: entry.modelData.completed ? calendar.panel.muted : calendar.panel.ink
                    font { family: calendar.panel.typeface; pixelSize: Look.type(13); strikeout: entry.modelData.completed ?? false }
                }
                Text {
                    objectName: "calendarEventLabel" + entry.index
                    visible: calendar.page === "day" && !calendar.tasksPrivate && text !== ""
                    Layout.fillWidth: true
                    text: !calendar.tasksPrivate ? calendar.eventCalendarLabel(entry.modelData) : ""
                    textFormat: Text.PlainText; elide: Text.ElideRight
                    color: calendar.panel.muted
                    font { family: calendar.panel.typeface; pixelSize: Look.captionSize }
                    Accessible.name: Language.text("Takvim etiketi: %1").arg(text)
                }
                Text {
                    objectName: "plannerTaskDueText" + entry.index
                    visible: calendar.page === "tasks" && !calendar.tasksPrivate && entry.dueStatus !== "none"
                    Layout.fillWidth: true
                    text: entry.dueStatus === "none" ? "" : entry.dueStatus === "unavailable"
                        ? Language.text("Son tarih kullanılamıyor.")
                        : Language.text(({overdue:"Gecikmiş · %1",today:"Bugün son · %1",
                            upcoming:"Yaklaşan · %1",dated:"Son tarih · %1"})[entry.dueStatus] ?? "Son tarih · %1")
                            .arg(entry.modelData.dueDate ?? "")
                    color: entry.dueStatus === "overdue" ? (Look.light ? "#963c25" : "#ffad9d")
                        : entry.dueStatus === "today" ? calendar.panel.accent : calendar.panel.muted
                    textFormat: Text.PlainText; elide: Text.ElideRight
                    font { family: calendar.panel.typeface; pixelSize: Look.captionSize }
                    Accessible.name: text
                }
                Text {
                    objectName: "calendarEventConflict" + entry.index
                    visible: entry.overlaps
                    text: Language.text("Saat çakışması")
                    color: Look.light ? "#963c25" : "#ffad9d"
                    font { family: calendar.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
                    Accessible.name: text
                }
            }
            Text {
                objectName: "calendarEventSource" + entry.index
                visible: calendar.page === "day" && entry.modelData.sourceKind === "ics"
                text: "ICS"
                color: calendar.panel.muted
                font { family: calendar.panel.typeface; pixelSize: Look.captionSize }
                Accessible.name: Language.text("İçe aktarılmış takvim kaydı")
            }
            PanelButton {
                objectName: "plannerTaskRename" + entry.index
                visible: calendar.page === "tasks" && !calendar.tasksPrivate && calendar.taskRenameCapable
                enabled: TaskTitles.expectedTitle(entry.modelData, "") !== null
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                iconOnly: true; symbol: "pencil"; iconSize: 14
                text: enabled ? Language.text("Görev adını değiştir: %1").arg(entry.modelData.title)
                    : Language.text("Görev adını değiştir")
                onClicked: calendar.openTitleEditor(entry.modelData.id, "")
            }
            PanelButton {
                objectName: "calendarEventEditor" + entry.index
                visible: calendar.canEditEvent(entry.modelData)
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                iconOnly: true; symbol: "editor"; text: Language.text("Etkinliği düzenle")
                Accessible.name: text + " · " + entry.modelData.title
                accent: calendar.panel.accent
                onClicked: calendar.openEventEditor(entry.modelData.id)
            }
            PanelButton {
                objectName: "plannerTaskDueEditor" + entry.index
                visible: calendar.page === "tasks" && !calendar.tasksPrivate && calendar.dueDateCapable
                enabled: entry.dueStatus !== "unavailable"
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                iconOnly: true; symbol: "calendar"; text: Language.text("Son tarihi düzenle")
                Accessible.name: text + " · " + entry.modelData.title
                accent: calendar.panel.accent
                onClicked: calendar.openDueEditor(entry.modelData.id)
            }
            PanelButton {
                objectName: "plannerChecklist" + entry.index
                visible: calendar.page === "tasks" && !calendar.tasksPrivate && calendar.checklistCapable
                enabled: !entry.modelData.checklistUnavailable
                Layout.preferredWidth: entry.items.length ? 52 : 30
                Layout.preferredHeight: 28
                iconOnly: !entry.items.length
                symbol: entry.items.length ? "" : "editor"
                text: entry.items.length ? entry.checkedItems + "/" + entry.items.length : Language.text("Kontrol listesi")
                tipText: Language.text(entry.modelData.checklistUnavailable ? "Kontrol listesi kullanılamıyor." : "Kontrol listesi")
                Accessible.name: Language.text("Kontrol listesi") + (entry.items.length ? " · " + text : "")
                accent: calendar.panel.accent
                onClicked: calendar.openChecklist(entry.modelData.id)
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
                objectName: calendar.page === "tasks" ? "plannerTaskDelete" + entry.index : ""
                Layout.preferredWidth: 28; Layout.preferredHeight: 30
                iconOnly: true; glyph: "edit-delete"; text: Language.text("Sil")
                onClicked: {
                    if (calendar.tasksPrivate) return
                    const ok = calendar.page === "tasks" ? calendar.planner.removeTask(entry.modelData.id)
                        : calendar.planner.removeEvent(entry.modelData.id)
                    if (!ok) calendar.panel.report(Language.text("Kayıt silinemedi."))
                }
            }
        }
    }
    ManualEventEditDialog {
        id: eventEditDialog
        parent: calendar
        review: calendar.eventEditReview
        restricted: calendar.tasksPrivate
        accent: calendar.panel.accent
        validationMessage: calendar.eventEditErrorText(calendar.eventEditValidation)
        canSave: !calendar.tasksPrivate && !!calendar.eventEditReview?.token && !calendar.eventEditValidation
        onSaveRequested: calendar.saveEventEditor()
        onCancelRequested: calendar.closeEventEditor()
        onClosed: calendar.clearEventEditor()
    }
    Dialog {
        id: titleDialog
        objectName: "plannerRenameDialog"
        parent: calendar
        x: Math.max(0, Math.round((calendar.width - width) / 2))
        y: Math.max(0, Math.round((calendar.height - height) / 2))
        width: Math.min(344, calendar.width)
        modal: true
        padding: Look.inset
        title: Language.text(calendar.renameStepId ? "Alt görevin adını değiştir" : "Görev adını değiştir")
        header: Item {
            implicitHeight: 36
            Text {
                anchors { fill: parent; leftMargin: Look.inset; rightMargin: Look.inset }
                verticalAlignment: Text.AlignVCenter
                text: titleDialog.title; color: Look.ink; elide: Text.ElideRight
                font { family: Look.family; pixelSize: Look.headingSize; weight: Font.DemiBold }
            }
        }
        background: PanelCard { radius: Look.outer(12); border.color: Look.hairline; border.width: 1 }
        onOpened: { titleDraft.forceActiveFocus(); titleDraft.selectAll() }
        onClosed: calendar.clearTitleDraft()
        contentItem: ColumnLayout {
            spacing: Look.gap
            Field {
                id: titleDraft
                objectName: "plannerRenameTitle"
                Layout.fillWidth: true
                maximumLength: TaskTitles.limit(calendar.renameStepId)
                placeholderText: Language.text("Başlık")
                Accessible.name: placeholderText
                Accessible.description: Language.text("Başlık tek satır ve en fazla %1 karakter olmalı.").arg(maximumLength)
                onAccepted: calendar.saveTitle()
            }
            Text {
                Layout.fillWidth: true
                text: Language.text("Başlık tek satır ve en fazla %1 karakter olmalı.").arg(titleDraft.maximumLength)
                color: TaskTitles.normalize(titleDraft.text, calendar.renameStepId) === null
                    ? (Look.light ? "#963c25" : "#ffad9d") : Look.quiet
                wrapMode: Text.WordWrap; textFormat: Text.PlainText
                font { family: Look.family; pixelSize: Look.captionSize }
            }
            Text {
                id: titleError
                Layout.fillWidth: true; visible: text !== ""
                color: Look.light ? "#963c25" : "#ffad9d"
                wrapMode: Text.WordWrap; textFormat: Text.PlainText
                font { family: Look.family; pixelSize: Look.captionSize }
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                PanelButton {
                    objectName: "plannerRenameCancel"
                    text: Language.text("Vazgeç")
                    onClicked: calendar.closeTitleEditor()
                }
                PanelButton {
                    objectName: "plannerRenameSave"
                    text: Language.text("Kaydet"); accent: calendar.panel.accent
                    enabled: !calendar.tasksPrivate && !!calendar.renameTaskId && calendar.renameExpected !== null
                        && TaskTitles.normalize(titleDraft.text, calendar.renameStepId) !== null
                    onClicked: calendar.saveTitle()
                }
            }
        }
    }
    Dialog {
        id: dueDialog
        objectName: "plannerTaskDueDialog"
        parent: calendar
        x: Math.max(0, Math.round((calendar.width - width) / 2))
        y: Math.max(0, Math.round((calendar.height - height) / 2))
        width: Math.min(344, calendar.width)
        modal: true
        padding: Look.inset
        title: Language.text("Son tarihi düzenle")
        header: Item {
            implicitHeight: 36
            Text {
                anchors { fill: parent; leftMargin: Look.inset; rightMargin: Look.inset }
                verticalAlignment: Text.AlignVCenter
                text: dueDialog.title; color: Look.ink
                font { family: Look.family; pixelSize: Look.headingSize; weight: Font.DemiBold }
            }
        }
        background: PanelCard { radius: Look.outer(12); border.color: Look.hairline; border.width: 1 }
        onOpened: dueEdit.forceActiveFocus()
        onClosed: calendar.clearDueDraft()
        contentItem: ColumnLayout {
            spacing: Look.gap
            Text {
                Layout.fillWidth: true
                text: calendar.selectedDueTask?.title ?? ""
                textFormat: Text.PlainText; elide: Text.ElideRight
                color: Look.ink
                font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
            }
            Field {
                id: dueEdit
                objectName: "plannerTaskDueEdit"
                Layout.fillWidth: true
                maximumLength: 10
                placeholderText: "YYYY-MM-DD"
                Accessible.name: Language.text("Son tarih")
                Accessible.description: Language.text("Geçerli tarihi YYYY-MM-DD biçiminde gir.")
                onAccepted: calendar.saveDueDate()
            }
            Text {
                Layout.fillWidth: true
                text: TaskDates.isOptionalDate(dueEdit.text) ? Language.text("Boş bırakılırsa son tarih olmaz. Hatırlatıcı oluşturulmaz.")
                    : Language.text("Geçerli tarihi YYYY-MM-DD biçiminde gir.")
                color: TaskDates.isOptionalDate(dueEdit.text) ? Look.quiet : (Look.light ? "#963c25" : "#ffad9d")
                wrapMode: Text.WordWrap
                font { family: Look.family; pixelSize: Look.captionSize }
            }
            Text {
                id: dueEditError
                Layout.fillWidth: true; visible: text !== ""
                color: Look.light ? "#963c25" : "#ffad9d"
                wrapMode: Text.WordWrap
                font { family: Look.family; pixelSize: Look.captionSize }
            }
            RowLayout {
                Layout.fillWidth: true
                PanelButton {
                    objectName: "plannerTaskDueClear"
                    Layout.preferredWidth: 30; Layout.preferredHeight: 30
                    iconOnly: true; symbol: "close"; text: Language.text("Son tarihi temizle")
                    enabled: dueEdit.text !== "" && !calendar.tasksPrivate
                    onClicked: { dueEdit.clear(); dueEdit.forceActiveFocus() }
                }
                Item { Layout.fillWidth: true }
                PanelButton {
                    objectName: "plannerTaskDueCancel"
                    text: Language.text("Vazgeç")
                    onClicked: calendar.closeDueEditor()
                }
                PanelButton {
                    objectName: "plannerTaskDueSave"
                    text: Language.text("Kaydet"); accent: calendar.panel.accent
                    enabled: !calendar.tasksPrivate && !!calendar.dueTaskId && TaskDates.isOptionalDate(dueEdit.text)
                    onClicked: calendar.saveDueDate()
                }
            }
        }
    }
    Dialog {
        id: checklistDialog
        objectName: "plannerChecklistDialog"
        // Keep the popup within the panel's actual input region rather than
        // centering over the entire screen-sized transparent host window.
        parent: calendar
        x: Math.max(0, Math.round((calendar.width - width) / 2))
        y: Math.max(0, Math.round((calendar.height - height) / 2))
        width: Math.min(344, calendar.width)
        height: Math.max(1, Math.min(326, calendar.height - 4))
        modal: true
        padding: Look.inset
        title: Language.text(calendar.exportingTask ? "Görev dışa aktarma" : "Kontrol listesi")
        header: Item {
            implicitHeight: 36
            Text {
                anchors { fill: parent; leftMargin: Look.inset; rightMargin: Look.inset }
                verticalAlignment: Text.AlignVCenter
                text: checklistDialog.title
                color: Look.ink
                font { family: Look.family; pixelSize: Look.headingSize; weight: Font.DemiBold }
            }
        }
        background: PanelCard { radius: Look.outer(12); border.color: Look.hairline; border.width: 1 }
        onOpened: { checklistError.text = ""; checklistDraft.forceActiveFocus() }
        onClosed: {
            if (calendar.renameStepId) calendar.closeTitleEditor()
            ++calendar.checklistFocusGeneration
            calendar.clearTaskExport()
            calendar.checklistTaskId = ""
            checklistDraft.clear()
            checklistError.text = ""
        }
        contentItem: ColumnLayout {
            spacing: Look.gap
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !calendar.exportingTask
                spacing: Look.gap
                RowLayout {
                    Layout.fillWidth: true; spacing: Look.gap
                    Text {
                        objectName: "plannerChecklistTaskTitle"
                        Layout.fillWidth: true
                        text: calendar.selectedChecklistTask?.title ?? ""
                        textFormat: Text.PlainText; elide: Text.ElideRight
                        color: Look.ink; font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
                    }
                    Text {
                        objectName: "plannerChecklistProgress"
                        text: calendar.checklistDone + "/" + calendar.selectedChecklist.length
                        color: Look.quiet; font { family: Look.family; pixelSize: Look.captionSize }
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 4
                    radius: 2; color: Look.raised
                    Rectangle {
                        height: parent.height; radius: 2; color: calendar.panel.accent
                        width: calendar.selectedChecklist.length ? parent.width * calendar.checklistDone / calendar.selectedChecklist.length : 0
                    }
                }
                ListView {
                    id: steps
                    objectName: "plannerChecklistItems"
                    Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumHeight: 62
                    clip: true; spacing: Look.unit
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    model: calendar.selectedChecklist
                    EmptyState {
                        anchors.centerIn: parent; visible: steps.count === 0
                        symbol: "check"; title: Language.text("Henüz alt görev yok.")
                    }
                    delegate: RowLayout {
                        id: step
                        required property var modelData
                        required property int index
                        width: Math.max(0,steps.width - 8)
                        spacing: Look.gap
                        function focusMove(direction) {
                            const preferred = direction < 0 ? moveUp : moveDown
                            const alternative = direction < 0 ? moveDown : moveUp
                            if (preferred.enabled) preferred.forceActiveFocus(Qt.TabFocusReason)
                            else if (alternative.enabled) alternative.forceActiveFocus(Qt.TabFocusReason)
                        }
                        TaskCheck {
                            objectName: "plannerChecklistToggle" + step.index
                            Layout.fillWidth: true
                            checked: step.modelData.completed === true
                            text: step.modelData.title
                            Accessible.name: text
                            contentItem: Text {
                                leftPadding: 29; rightPadding: 2
                                verticalAlignment: Text.AlignVCenter
                                color: step.modelData.completed ? Look.quiet : Look.ink
                                text: step.modelData.title; textFormat: Text.PlainText; elide: Text.ElideRight
                                font { family: Look.family; pixelSize: Look.bodySize; strikeout: step.modelData.completed === true }
                            }
                            onClicked: {
                                if (calendar.tasksPrivate || !calendar.selectedChecklistTask ||
                                        !calendar.planner.setChecklistItemCompleted(calendar.checklistTaskId, step.modelData.id, checked)) {
                                    checked = Qt.binding(() => step.modelData.completed === true)
                                    checklistError.text = Language.text("Görev güncellenemedi.")
                                }
                            }
                        }
                        PanelButton {
                            objectName: "plannerChecklistRename" + step.index
                            visible: calendar.stepRenameCapable
                            enabled: !calendar.tasksPrivate && !calendar.exportingTask
                                && TaskTitles.expectedTitle(step.modelData, step.modelData.id) !== null
                            iconOnly: true; symbol: "pencil"; iconSize: 14
                            text: enabled ? Language.text("Alt görevin adını değiştir: %1").arg(step.modelData.title)
                                : Language.text("Alt görevin adını değiştir")
                            Layout.preferredWidth: 28; Layout.preferredHeight: 28
                            onClicked: calendar.openTitleEditor(calendar.checklistTaskId, step.modelData.id)
                        }
                        PanelButton {
                            id: moveUp
                            objectName: "plannerChecklistMoveUp" + step.index
                            visible: calendar.checklistMoveCapable
                            enabled: calendar.canMoveChecklistStep(step.modelData.id, -1)
                            iconOnly: true; symbol: "up"; iconSize: 14
                            text: Language.text("Yukarı taşı: %1").arg(step.modelData.title)
                            Layout.preferredWidth: 28; Layout.preferredHeight: 28
                            onClicked: calendar.moveChecklistStep(step.modelData.id, -1)
                        }
                        PanelButton {
                            id: moveDown
                            objectName: "plannerChecklistMoveDown" + step.index
                            visible: calendar.checklistMoveCapable
                            enabled: calendar.canMoveChecklistStep(step.modelData.id, 1)
                            iconOnly: true; symbol: "down"; iconSize: 14
                            text: Language.text("Aşağı taşı: %1").arg(step.modelData.title)
                            Layout.preferredWidth: 28; Layout.preferredHeight: 28
                            onClicked: calendar.moveChecklistStep(step.modelData.id, 1)
                        }
                        PanelButton {
                            objectName: "plannerChecklistDelete" + step.index
                            iconOnly: true; symbol: "trash"; iconSize: 14
                            text: Language.text("Alt görevi sil")
                            Layout.preferredWidth: 28; Layout.preferredHeight: 28
                            onClicked: {
                                if (!calendar.tasksPrivate && calendar.selectedChecklistTask &&
                                        !calendar.planner.removeChecklistItem(calendar.checklistTaskId, step.modelData.id))
                                    checklistError.text = Language.text("Kayıt silinemedi.")
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true; spacing: Look.gap
                    PanelTextField {
                        id: checklistDraft
                        objectName: "plannerChecklistDraft"
                        Layout.fillWidth: true; Layout.preferredHeight: 32
                        placeholderText: Language.text("Yeni alt görev")
                        Accessible.name: placeholderText
                        enabled: !calendar.tasksPrivate && calendar.selectedChecklist.length < calendar.checklistLimit
                        maximumLength: 160
                        onAccepted: calendar.addChecklistStep()
                    }
                    PanelButton {
                        objectName: "plannerChecklistAdd"
                        iconOnly: true; symbol: "plus"; text: Language.text("Ekle")
                        Layout.preferredWidth: 32; Layout.preferredHeight: 32
                        enabled: checklistDraft.enabled && !!checklistDraft.text.trim()
                        selected: true; accent: calendar.panel.accent
                        onClicked: calendar.addChecklistStep()
                    }
                }
                Text {
                    id: checklistError
                    objectName: "plannerChecklistError"
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: ""; wrapMode: Text.WordWrap; textFormat: Text.PlainText
                    color: "#ffad9d"; font.pixelSize: Look.captionSize
                }
                Text {
                    Layout.fillWidth: true
                    text: calendar.selectedChecklist.length >= calendar.checklistLimit
                        ? Language.text("Alt görev sınırına ulaşıldı.")
                        : Language.text("Ana görev ayrıca tamamlanır.")
                    color: Look.quiet; wrapMode: Text.WordWrap; font.pixelSize: Look.captionSize
                }
                RowLayout {
                    Layout.fillWidth: true
                    PanelButton {
                        objectName: "plannerChecklistUndo"
                        visible: calendar.taskUndo.kind === "checklist" && calendar.taskUndo.taskId === calendar.checklistTaskId
                        enabled: visible
                        symbol: "refresh"; text: Language.text("Silineni geri al")
                        Layout.preferredHeight: 28
                        onClicked: calendar.undoTaskRemoval()
                    }
                    Item { Layout.fillWidth: true }
                    PanelButton {
                        objectName: "plannerTaskExport"
                        enabled: !calendar.tasksPrivate && !!calendar.selectedChecklistTask
                        symbol: "copy"
                        text: Language.text("Dışa aktar")
                        Layout.preferredHeight: 28
                        onClicked: calendar.beginTaskExport()
                    }
                    PanelButton {
                        objectName: "plannerChecklistClose"
                        text: Language.text("Kapat")
                        Layout.preferredHeight: 28
                        onClicked: checklistDialog.close()
                    }
                }
            }
            ColumnLayout {
                visible: calendar.exportingTask
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Look.gap
                Text {
                    Layout.fillWidth: true
                    text: calendar.taskExportFresh ? Language.text("Düz metin · yalnızca bu görev ve alt görevleri")
                        : Language.text("Görev değişti. Yeni bir önizleme aç.")
                    color: Look.quiet
                    wrapMode: Text.WordWrap
                    font.pixelSize: Look.captionSize
                }
                PanelCard {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 60
                    ScrollView {
                        anchors.fill: parent
                        anchors.margins: Look.gap
                        clip: true
                        contentWidth: availableWidth
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                        TextArea {
                            objectName: "plannerTaskExportText"
                            text: calendar.taskExportFresh ? calendar.taskExportReview.text : ""
                            textFormat: TextEdit.PlainText
                            readOnly: true
                            wrapMode: TextEdit.Wrap
                            color: Look.ink
                            font { family: Look.family; pixelSize: Look.bodySize }
                            background: null
                            selectByMouse: true
                            Accessible.name: Language.text("Dışa aktarma önizlemesi")
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: calendar.taskCopyRequested ? Language.text("Kopyalama istendi")
                        : Language.text("Dosya oluşturulmaz, hiçbir yere gönderilmez.")
                    wrapMode: Text.WordWrap
                    color: Look.quiet
                    font.pixelSize: Look.captionSize
                }
                RowLayout {
                    Layout.fillWidth: true
                    PanelButton {
                        objectName: "plannerTaskExportBack"
                        text: Language.text("Geri")
                        symbol: "back"
                        Layout.preferredHeight: 30
                        onClicked: { calendar.clearTaskExport(); checklistDraft.forceActiveFocus() }
                    }
                    Item { Layout.fillWidth: true }
                    PanelButton {
                        objectName: "plannerTaskExportCopy"
                        text: Language.text("Kopyala")
                        symbol: "copy"
                        enabled: calendar.taskExportFresh && typeof calendar.panel.clips?.copy === "function"
                        selected: enabled
                        Layout.preferredHeight: 30
                        onClicked: calendar.copyTaskExport()
                    }
                }
            }
        }
    }

    PanelCard {
        objectName: "calendarImportPreview"
        visible: calendar.page === "month" && !calendar.tasksPrivate && !!calendar.importPreview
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
                objectName: "calendarImportLabelPreview"
                Layout.fillWidth: true
                visible: !calendar.tasksPrivate && !!calendar.importPreview?.calendarLabel
                text: !calendar.tasksPrivate && calendar.importPreview?.calendarLabel
                    ? Language.text("Takvim etiketi: %1").arg(calendar.importPreview.calendarLabel) : ""
                textFormat: Text.PlainText; elide: Text.ElideRight
                color: calendar.panel.ink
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
    // A review replaces the month grid rather than squeezing 42 calendar
    // cells into the small space above the confirmation card.
    Item {
        visible: calendar.page === "month" && !!calendar.importPreview
        Layout.fillHeight: true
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
        Field {
            id: calendarImportLabel
            objectName: "calendarImportLabel"
            visible: calendar.page === "month" && calendar.canLabelImport && !calendar.importPreview
            Layout.fillWidth: true
            Layout.minimumWidth: 70
            Layout.preferredHeight: 30
            maximumLength: 40
            placeholderText: Language.text("Etiket (ops.)")
            Accessible.name: Language.text("Takvim etiketi (isteğe bağlı)")
            Accessible.description: Language.text("Yalnız yeni ICS etkinliklerini yerel takvim etiketiyle gruplar.")
            onAccepted: calendarFile.open()
        }
        PanelButton {
            objectName: "calendarImport"
            visible: calendar.page === "month" && calendar.canImport && !calendar.importPreview
            Layout.preferredHeight: 30
            symbol: "folder"; text: Language.text("ICS içe aktar")
            onClicked: calendarFile.open()
        }
        Item { Layout.fillWidth: true; visible: !calendarImportLabel.visible }
        PanelButton {
            objectName: "plannerTaskUndo"
            visible: calendar.page === "tasks" && !calendar.tasksPrivate && !!calendar.taskUndo.token
            symbol: "refresh"; text: Language.text("Silineni geri al")
            Layout.preferredHeight: 30
            onClicked: calendar.undoTaskRemoval()
        }
        PanelButton {
            objectName: "plannerTasks"
            visible: calendar.page !== "tasks" && !calendar.tasksPrivate
            Layout.preferredHeight: 30
            glyph: "view-task"; text: Language.text("Yapılacaklar")
            onClicked: calendar.changePage("tasks")
        }
    }
}
