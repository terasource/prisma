.pragma library

// Geometry metadata only, deliberately separate from the local reference data.
const version = 1
const maxEntries = 12
const maxStore = 8192
const margin = 12
const minCanvasWidth = 344 // large card + two margins, one-column fallback
const gap = 12
const sizes = ({ compact: [200, 124], regular: [240, 176], large: [320, 236] })
const sizeNames = ["compact", "regular", "large"]
const collapsedHeight = 42
const viewNames = ["list", "grid"]

function empty() { return { version, entries: [] } }
function exact(obj, keys) {
    return !!obj && typeof obj === "object" && !Array.isArray(obj)
        && Object.keys(obj).length === keys.length
        && keys.every(key => Object.prototype.hasOwnProperty.call(obj, key))
}
function validId(id) { return typeof id === "string" && /^g[1-9][0-9]{0,8}$/.test(id) }
function validIds(ids) {
    return Array.isArray(ids) && ids.length <= maxEntries && ids.every(validId)
        && new Set(ids).size === ids.length
}
function fraction(value) { return Number.isFinite(value) && value >= 0 && value <= 1 }
function validEntry(entry) {
    // Legacy v1 entries omit view and hidden (list, visible). Only the
    // two allowlisted optional metadata fields may be added.
    const keys = ["id", "x", "y", "size", "collapsed"]
    if (entry && Object.prototype.hasOwnProperty.call(entry, "view")) keys.push("view")
    if (entry && Object.prototype.hasOwnProperty.call(entry, "hidden")) keys.push("hidden")
    return exact(entry, keys) && (!keys.includes("view") || viewNames.includes(entry.view))
        && (!keys.includes("hidden") || entry.hidden === true) && validId(entry.id)
        && ((entry.x === null && entry.y === null) || (fraction(entry.x) && fraction(entry.y)))
        && sizeNames.includes(entry.size) && typeof entry.collapsed === "boolean"
}
function valid(state) {
    return exact(state, ["version", "entries"]) && state.version === version
        && Array.isArray(state.entries) && state.entries.length <= maxEntries
        && state.entries.every(validEntry)
        && new Set(state.entries.map(entry => entry.id)).size === state.entries.length
}
function encode(state) {
    if (!valid(state)) return null
    const raw = JSON.stringify(state)
    return raw.length <= maxStore ? raw : null
}
function parse(raw) {
    if (raw === "") return empty()
    if (typeof raw !== "string" || raw.length > maxStore) return null
    let state
    try { state = JSON.parse(raw) } catch (_) { return null }
    return encode(state) !== null ? state : null
}
function entryFor(state, id) {
    return state?.entries.find(entry => entry.id === id)
        ?? { id, x: null, y: null, size: "regular", collapsed: false }
}
function clamp(value, low, high) { return Math.max(low, Math.min(high, value)) }
function dimension(value, fallback, high) {
    return Number.isFinite(value) ? clamp(Math.round(value), 1, high) : fallback
}
function canvasMetrics(count, viewportWidth, viewportHeight) {
    const groups = clamp(Number.isInteger(count) ? count : 0, 0, maxEntries)
    // A small screen scrolls rather than shrinking the interactive cards.
    const width = Math.max(minCanvasWidth, dimension(viewportWidth, minCanvasWidth, 8192))
    const columns = clamp(Math.floor((width - 2 * margin + gap) / (sizes.regular[0] + gap)), 1, 6)
    const cellWidth = (width - 2 * margin - (columns - 1) * gap) / columns
    const rows = Math.max(1, Math.ceil(groups / columns))
    const minimumHeight = 2 * margin + rows * sizes.regular[1] + (rows - 1) * gap
    const height = Math.max(minimumHeight, dimension(viewportHeight, minimumHeight, 8192))
    return { width, height, columns, cellWidth }
}
function validMetrics(metrics) {
    return !!metrics && Number.isFinite(metrics.width) && metrics.width >= minCanvasWidth && metrics.width <= 8192
        && Number.isFinite(metrics.height) && metrics.height >= 200 && metrics.height <= 8192
        && Number.isInteger(metrics.columns) && metrics.columns >= 1 && metrics.columns <= 6
        && Number.isFinite(metrics.cellWidth) && metrics.cellWidth >= sizes.regular[0]
}
function cardGeometry(state, ids, id, metrics) {
    if (!valid(state) || !validIds(ids) || !ids.includes(id) || !validMetrics(metrics)) return null
    const entry = entryFor(state, id)
    const w = Math.min(sizes[entry.size][0], metrics.width - 2 * margin)
    const h = Math.min(entry.collapsed ? collapsedHeight : sizes[entry.size][1], metrics.height - 2 * margin)
    const roomX = Math.max(0, metrics.width - w - 2 * margin)
    const roomY = Math.max(0, metrics.height - h - 2 * margin)
    const index = ids.indexOf(id)
    const defaultX = index % metrics.columns * (metrics.cellWidth + gap)
    const defaultY = Math.floor(index / metrics.columns) * (sizes.regular[1] + gap)
    return { x: margin + (entry.x === null ? clamp(defaultX, 0, roomX) : entry.x * roomX),
        y: margin + (entry.y === null ? clamp(defaultY, 0, roomY) : entry.y * roomY),
        width: w, height: h, size: entry.size, collapsed: entry.collapsed, view: entry.view ?? "list" }
}
function changed(state, ids, id, update) {
    if (!valid(state) || !validIds(ids) || !ids.includes(id)) return null
    const next = update(entryFor(state, id))
    const entries = state.entries.filter(entry => ids.includes(entry.id) && entry.id !== id)
    if (next !== null) entries.push(next)
    const result = { version, entries }
    return encode(result) !== null ? result : null
}
function move(state, ids, id, metrics, x, y) {
    const card = cardGeometry(state, ids, id, metrics)
    if (!card || !Number.isFinite(x) || !Number.isFinite(y)) return null
    const nx = Math.round(clamp((x - margin) / Math.max(1, metrics.width - card.width - 2 * margin), 0, 1) * 10000) / 10000
    const ny = Math.round(clamp((y - margin) / Math.max(1, metrics.height - card.height - 2 * margin), 0, 1) * 10000) / 10000
    return changed(state, ids, id, entry => Object.assign({}, entry, { x: nx, y: ny }))
}
function setSize(state, ids, id, size) {
    return sizeNames.includes(size) ? changed(state, ids, id, entry => Object.assign({}, entry, { size })) : null
}
function setCollapsed(state, ids, id, collapsed) {
    return typeof collapsed === "boolean" ? changed(state, ids, id, entry => Object.assign({}, entry, { collapsed })) : null
}
function setView(state, ids, id, view) {
    return viewNames.includes(view) ? changed(state, ids, id, entry => Object.assign({}, entry, { view })) : null
}
function hiddenIds(state, ids) {
    if (!valid(state) || !validIds(ids)) return []
    return ids.filter(id => entryFor(state, id).hidden === true)
}
function defaultHidden(id) { return { id, x:null, y:null, size:"regular", collapsed:false, hidden:true } }
function withoutHidden(entry) {
    const next = Object.assign({}, entry)
    delete next.hidden
    return next
}
function setHidden(state, ids, id, hidden) {
    if (!valid(state) || !validIds(ids) || !ids.includes(id) || typeof hidden !== "boolean"
            || (entryFor(state, id).hidden === true) === hidden) return null
    return changed(state, ids, id, entry => hidden ? Object.assign({}, entry, {hidden:true}) : withoutHidden(entry))
}
function resetGroup(state, ids, id) {
    return changed(state, ids, id, entry => entry.hidden === true ? defaultHidden(id) : null)
}
// Geometry/view resets are independent of visibility. Invalid storage can only
// be discarded by an explicit reset; no hidden IDs can be inferred from it.
function resetLayout(state, ids) {
    if (!validIds(ids)) return null
    return { version, entries: hiddenIds(state, ids).map(defaultHidden) }
}
function restoreAll(state, ids) {
    if (!valid(state) || !validIds(ids) || !hiddenIds(state, ids).length) return null
    return { version, entries: state.entries.filter(entry => ids.includes(entry.id)).map(withoutHidden) }
}
