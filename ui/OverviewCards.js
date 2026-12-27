.pragma library

// Only decorative built-in overview tiles. Notification/approval routes,
// settings and launcher are intentionally outside this allow-list.
const ids = ["date", "focus", "weather", "load"]
function parse(raw) {
    if (typeof raw !== "string" || raw.length > 128) return null
    let hidden
    try { hidden = JSON.parse(raw) } catch (_) { return null }
    if (!Array.isArray(hidden) || hidden.length > ids.length || new Set(hidden).size !== hidden.length
            || !hidden.every(id => ids.includes(id))) return null
    return ids.filter(id => hidden.includes(id))
}
function shown(hidden) {
    return ids.filter(id => !hidden?.includes(id))
}
function setShown(raw, id, visible) {
    const hidden = parse(raw)
    if (hidden === null || !ids.includes(id) || typeof visible !== "boolean") return null
    return JSON.stringify(ids.filter(key => key === id ? !visible : hidden.includes(key)))
}
function slot(visible, id) {
    const index = visible.indexOf(id)
    if (index < 0) return null
    return { row: Math.floor(index / 2), column: index % 2,
        span: index === visible.length - 1 && index % 2 === 0 ? 2 : 1 }
}
