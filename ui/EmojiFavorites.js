.pragma library

const maximumFavorites = 32
const maximumUnits = 64
const maximumStore = 4096
// ZWJ, variation selectors and existing multi-character signs are allowed.
// Independent controls and bidi overrides are not favorite text.
function eligibleText(text) {
    return typeof text === "string" && text.length > 0 && text.length <= maximumUnits
        && !/[\u0000-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]/.test(text)
}
function decode(raw) {
    if (typeof raw !== "string" || raw.length > maximumStore) return null
    let list
    try { list = JSON.parse(raw) } catch (_) { return null }
    if (!Array.isArray(list) || list.length > maximumFavorites || !list.every(eligibleText)
        || new Set(list).size !== list.length) return null
    return list
}
// A persisted string or an item in Recent is not trusted by itself. Every
// favorite must still resolve to the exact current built-in palette catalog.
function catalogEntry(text, lookup) {
    if (!eligibleText(text) || typeof lookup !== "function") return null
    const row = lookup(text)
    if (row?.text !== text || typeof row.name !== "string" || !row.name || row.name.length > 256) return null
    return {text,name:row.name}
}
function entries(raw, lookup) {
    const list = decode(raw)
    return list === null ? null : list.map(text => catalogEntry(text,lookup)).filter(Boolean)
}
function toggle(raw, text, lookup) {
    const chosen = catalogEntry(text,lookup), current = entries(raw,lookup)
    if (!chosen || current === null) return null
    const symbols = current.map(row => row.text)
    if (symbols.includes(text)) return JSON.stringify(symbols.filter(value => value !== text))
    if (symbols.length >= maximumFavorites) return null
    return JSON.stringify(symbols.concat([text]))
}

// Recents keep their existing order/limit; a corrupt legacy preference is
// never grounds to display or activate an arbitrary non-catalog string.
function recentEntries(values, lookup) {
    if (!values || typeof values === "string" || !Number.isInteger(values.length) || values.length < 0) return []
    const result = [], seen = new Set()
    for (let i=0; i<Math.min(values.length,27); ++i) {
        const text=values[i]
        const row=typeof lookup === "function" ? catalogEntry(text,lookup)
            : eligibleText(text) ? {text,name:text} : null
        if (!row || seen.has(row.text)) continue
        seen.add(row.text)
        result.push({text:row.text,name:row.text})
    }
    return result
}
