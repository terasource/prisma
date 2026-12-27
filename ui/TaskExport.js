.pragma library

// Export only the selected task's visible title/check states. No identifiers,
// paths, timestamps or unknown fields are rendered into the clipboard text.
const itemLimit = 24
const taskTitleLimit = 2048
const stepTitleLimit = 160
const invalidText = /[\u0000-\u001f\u007f-\u009f\u2028-\u202e\u2066-\u2069]/
function identifier(id) {
    return typeof id === "string" && /^[A-Za-z0-9_-]{1,64}$/.test(id)
}
function title(value, limit) {
    return typeof value === "string" && value.length <= limit && !!value.trim() && !invalidText.test(value)
}
function line(record, indent) {
    return indent + "- [" + (record.completed ? "x" : " ") + "] " + record.title
}
function prepare(task) {
    if (!task || !identifier(task.id) || !title(task.title, taskTitleLimit) || typeof task.completed !== "boolean"
        || task.checklistUnavailable === true) return null
    const items = task.checklist === undefined ? [] : task.checklist
    if (!Array.isArray(items) || items.length > itemLimit) return null
    const ids = new Set(), lines = [line(task, "")]
    for (const item of items) {
        if (!item || !identifier(item.id) || ids.has(item.id) || !title(item.title, stepTitleLimit)
            || typeof item.completed !== "boolean") return null
        ids.add(item.id)
        lines.push(line(item, "  "))
    }
    // The bounded identity list is transient and is used only to detect a
    // changed/replaced selection, never included in the exported text.
    return {id:task.id, identity:JSON.stringify([...ids]), text:lines.join("\n")}
}
function matches(review, task) {
    const current = prepare(task)
    return !!review && !!current && review.id === current.id
        && review.identity === current.identity && review.text === current.text
}
