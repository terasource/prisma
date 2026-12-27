.pragma library

// Date-only task metadata never resolves to an instant, midnight, or a reminder.
// Validate the calendar day before comparing canonical ISO strings. The UI
// supplies its existing local-day clock rather than deriving UTC from a date.
function isIsoDay(value) {
    if (typeof value !== "string" || !/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(value)) return false
    const [year, month, day] = value.split("-").map(Number)
    if (year < 1 || month < 1 || month > 12 || day < 1) return false
    const leap = year % 4 === 0 && (year % 100 !== 0 || year % 400 === 0)
    const days = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    return day <= days[month - 1]
}
function isOptionalDate(value) { return value === "" || isIsoDay(value) }
function current(row) {
    if (!row || row.dueDateUnavailable === true) return null
    const date = row.dueDate === undefined ? "" : row.dueDate
    return isOptionalDate(date) ? date : null
}
function status(row, today) {
    const due = current(row)
    if (due === null) return "unavailable"
    if (due === "") return "none"
    if (row.completed === true || !isIsoDay(today)) return "dated"
    return due < today ? "overdue" : due === today ? "today" : "upcoming"
}

// Filters are a read-only view of the local task sequence. Completed dated
// tasks have "dated" status so never become overdue/today/upcoming. Unknown
// or malformed dates stay in All, not the No due date facet.
function filterRows(rows, mode, today) {
    if (!Array.isArray(rows)) return []
    if (!["overdue", "today", "upcoming", "none"].includes(mode)) return rows.slice()
    return rows.filter(row => status(row, today) === mode)
}
