.pragma library
.import "DockReadings.js" as Readings

// Local visual overrides for a connector slot, never a physical-display serial
// identity. Only local visual preferences; no arbitrary geometry, output assignment, launcher or window actions.
const version = 1
const maximum = 16
const maxStore = 8192
const maxName = 128
const controls = /[\u0000-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]/
function empty() { return { version, entries: [] } }
function exact(obj, keys) {
    return !!obj && typeof obj === "object" && !Array.isArray(obj)
        && Object.keys(obj).length === keys.length
        && keys.every(key => Object.prototype.hasOwnProperty.call(obj, key))
}
function name(value) {
    return typeof value === "string" && value.length > 0 && value.length <= maxName
        && value.trim() === value && !controls.test(value)
}
function metadata(value) {
    if (value === undefined || value === null) return ""
    if (typeof value !== "string" || controls.test(value)) return null
    const clean = value.trim()
    return clean.length <= maxName ? clean : null
}
function validTarget(target) {
    return exact(target, ["name", "manufacturer", "model"]) && name(target.name)
        && metadata(target.manufacturer) === target.manufacturer && metadata(target.model) === target.model
}
function identity(entry) { return { name: entry.name, manufacturer: entry.manufacturer, model: entry.model } }
function sameTarget(a, b) {
    return validTarget(a) && validTarget(b) && a.name === b.name
        && a.manufacturer === b.manufacturer && a.model === b.model
}
function displayName(target) {
    return validTarget(target) ? target.name + (target.model || target.manufacturer ? " · " + (target.model || target.manufacturer) : "") : ""
}
function targets(screens, reported) {
    if (!Array.isArray(screens) || !Array.isArray(reported) || screens.length > 64 || reported.length > 64) return []
    const result = []
    for (const screen of screens) {
        if (!name(screen?.name) || screens.filter(row => row?.name === screen.name).length !== 1
            || reported.filter(value => value === screen.name).length !== 1) continue
        const target = { name: screen.name, manufacturer: metadata(screen.manufacturer), model: metadata(screen.model) }
        if (validTarget(target)) result.push(target)
    }
    return result
}
function validSize(value) { return Number.isInteger(value) && value >= 60 && value <= 130 }
function validGap(value) { return Number.isInteger(value) && value >= 0 && value <= 16 }
function validAlignment(value) { return ["left", "centre", "right"].includes(value) }
function validEdge(value) { return ["top", "bottom"].includes(value) }
function validVisibility(value) { return value === "hide" }
function validEntry(entry) {
    const fields = ["name", "manufacturer", "model", "size", "gap"]
    if (!entry || typeof entry !== "object") return false
    // Optional independent overrides; old v1 records retain their exact shape.
    if (Object.prototype.hasOwnProperty.call(entry, "groupOrder")) {
        if (!Readings.validGroupOrder(entry.groupOrder)) return false
        fields.push("groupOrder")
    }
    if (Object.prototype.hasOwnProperty.call(entry, "alignment")) {
        if (!validAlignment(entry.alignment)) return false
        fields.push("alignment")
    }
    if (Object.prototype.hasOwnProperty.call(entry, "edge")) {
        if (!validEdge(entry.edge)) return false
        fields.push("edge")
    }
    if (Object.prototype.hasOwnProperty.call(entry, "visibility")) {
        if (!validVisibility(entry.visibility)) return false
        fields.push("visibility")
    }
    return exact(entry, fields) && validTarget(identity(entry))
        && (entry.size === null || validSize(entry.size)) && (entry.gap === null || validGap(entry.gap))
        && (entry.size !== null || entry.gap !== null || fields.length > 5)
}
function valid(state) {
    return exact(state, ["version", "entries"]) && state.version === version
        && Array.isArray(state.entries) && state.entries.length <= maximum
        && state.entries.every(validEntry)
        && new Set(state.entries.map(entry => entry.name)).size === state.entries.length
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
function find(state, target) {
    if (!valid(state) || !validTarget(target)) return null
    return state.entries.find(entry => sameTarget(identity(entry), target)) ?? null
}
function bounded(value, low, high, fallback) {
    return Number.isFinite(value) ? Math.max(low, Math.min(high, Math.round(value))) : fallback
}
function effective(state, target, globals) {
    const current = find(state, target)
    return { size: current?.size ?? bounded(globals?.size, 60, 130, 80),
        gap: current?.gap ?? bounded(globals?.gap, 0, 16, 2),
        localSize: current?.size !== null && current?.size !== undefined,
        localGap: current?.gap !== null && current?.gap !== undefined,
        groupOrder: current?.groupOrder ?? (Readings.validGroupOrder(globals?.groupOrder) ? globals.groupOrder : ""),
        localGroupOrder: current?.groupOrder !== undefined,
        alignment: current?.alignment ?? (validAlignment(globals?.alignment) ? globals.alignment : "centre"),
        localAlignment: current?.alignment !== undefined,
        edge: current?.edge ?? (validEdge(globals?.edge) ? globals.edge : "bottom"),
        localEdge: current?.edge !== undefined,
        localVisibility: current?.visibility === "hide" }
}
// A hide is dormant unless the global policy creates separate docks and
// another uniquely identified connector still inherits a visible dock.
// Re-evaluate on every topology change, including untrusted all-hidden stores.
function canHide(state, target, current, allOutputs) {
    if (allOutputs !== true || !valid(state) || !validTarget(target)
        || !Array.isArray(current) || current.length > 64 || !current.every(validTarget)
        || new Set(current.map(row => row.name)).size !== current.length
        || !current.some(row => sameTarget(row, target))) return false
    return current.some(row => !sameTarget(row, target) && find(state, row)?.visibility !== "hide")
}
function clearTarget(state, target) {
    if (!find(state, target)) return null
    return { version, entries: state.entries.filter(entry => !sameTarget(identity(entry), target)) }
}
function setPreference(state, target, field, value) {
    if (!valid(state) || !validTarget(target) || !["size", "gap", "groupOrder", "alignment", "edge", "visibility"].includes(field)
        || (value !== null && !(field === "size" ? validSize(value) : field === "gap" ? validGap(value)
            : field === "groupOrder" ? Readings.validGroupOrder(value) : field === "alignment" ? validAlignment(value)
            : field === "edge" ? validEdge(value) : validVisibility(value)))) return null
    const current = find(state, target)
    if (!current && value === null) return null
    const next = Object.assign({}, current ?? target, { size: current?.size ?? null, gap: current?.gap ?? null })
    if (["groupOrder", "alignment", "edge", "visibility"].includes(field) && value === null) delete next[field]
    else next[field] = value
    const entries = state.entries.filter(entry => entry.name !== target.name)
    // An explicitly changed connector descriptor replaces its old slot entry;
    // a missing/replaced display never receives an old setting automatically.
    if (next.size !== null || next.gap !== null || next.groupOrder !== undefined || next.alignment !== undefined || next.edge !== undefined || next.visibility !== undefined) entries.push(next)
    const result = { version, entries }
    return encode(result) !== null ? result : null
}
