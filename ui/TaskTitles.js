.pragma library

// Bounded, single-line local title edits. The expected value stays exact;
// only a deliberately submitted draft is trimmed before persistence.
function identifier(id) { return typeof id === "string" && /^[A-Za-z0-9_-]{1,64}$/.test(id) }
function limit(itemId) { return itemId === "" ? 2048 : 160 }
function normalize(value, itemId) {
    if ((itemId !== "" && !identifier(itemId)) || typeof value !== "string" || value.length > limit(itemId) ||
        /[\u0000-\u001f\u007f-\u009f\u2028-\u202e\u2066-\u2069]/.test(value)) return null
    const name = value.trim()
    return name.length ? name : null
}
function expectedTitle(record, itemId) {
    return record && normalize(record.title, itemId) !== null ? record.title : null
}
function target(rows, taskId, itemId) {
    if (!Array.isArray(rows) || !identifier(taskId) || (itemId !== "" && !identifier(itemId))) return null
    const tasks = rows.filter(row => row?.id === taskId)
    if (tasks.length !== 1) return null
    const task = tasks[0]
    if (itemId === "") return task
    const raw = task.checklist
    if (task.checklistUnavailable || !raw || typeof raw !== "object" || !Number.isInteger(raw.length) ||
            raw.length < 1 || raw.length > 24) return null
    const items = Array.from(raw).filter(row => row?.id === itemId)
    return items.length === 1 ? items[0] : null
}
