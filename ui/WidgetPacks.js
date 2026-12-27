.pragma library

// Widget manifest v1 is deliberately declarative data, not a plugin loader.
// There are no labels from the host, paths, URLs, code, scripts or permissions.
const prefix = "PrizmaWidget/1 "
const maxCode = 1024
const maximum = 3
const maxStore = maximum * maxCode * 2
const fields = ["format", "version", "id", "metric", "style"]

function valid(pack) {
    return !!pack && typeof pack === "object" && !Array.isArray(pack)
        && Object.keys(pack).length === fields.length && fields.every(key => Object.prototype.hasOwnProperty.call(pack,key))
        && pack.format === "prizma-widget" && pack.version === 1
        && typeof pack.id === "string" && /^community\.widget\.[a-z0-9][a-z0-9-]{0,31}$/.test(pack.id)
        && ["cpu", "memory", "battery"].includes(pack.metric) && ["number", "bar"].includes(pack.style)
}
function canonical(pack) {
    return {format:"prizma-widget", version:1, id:pack.id, metric:pack.metric, style:pack.style}
}
// Valid v1 records are flat and their restricted values contain no colons or
// embedded quotes. Counting raw property tokens prevents JSON.parse's last-key
// wins behavior from accepting duplicated keys (including escaped spellings).
function propertyCount(raw) { return (raw.match(/"(?:\\.|[^"\\])*"\s*:/g) ?? []).length }
function parse(code) {
    if (typeof code !== "string" || code.length > maxCode) return null
    const trimmed = code.trim()
    const raw = trimmed.startsWith(prefix) ? trimmed.slice(prefix.length) : trimmed
    try {
        const pack = JSON.parse(raw)
        return valid(pack) && propertyCount(raw) === fields.length ? canonical(pack) : null
    } catch (_) { return null }
}
function encode(pack) { return valid(pack) ? prefix + JSON.stringify(canonical(pack)) : "" }
const example = encode({format:"prizma-widget",version:1,id:"community.widget.cpu-bar",metric:"cpu",style:"bar"})
function decodeStore(raw) {
    const invalid = {ok:false,packs:[]}
    if (typeof raw !== "string" || raw.length > maxStore) return invalid
    try {
        const packs = JSON.parse(raw)
        if (!Array.isArray(packs) || packs.length > maximum || !packs.every(valid)
            || propertyCount(raw) !== packs.length * fields.length
            || new Set(packs.map(pack => pack.id)).size !== packs.length) return invalid
        return {ok:true,packs:packs.map(canonical)}
    } catch (_) { return invalid }
}
function install(raw, code) {
    const store = decodeStore(raw), pack = parse(code)
    if (!store.ok || !pack || store.packs.length >= maximum || store.packs.some(row => row.id === pack.id)) return null
    return JSON.stringify(store.packs.concat([pack]))
}
function remove(raw, id) {
    const store = decodeStore(raw)
    if (!store.ok || !store.packs.some(pack => pack.id === id)) return null
    return JSON.stringify(store.packs.filter(pack => pack.id !== id))
}
function exportCode(raw, id) {
    const store = decodeStore(raw)
    return store.ok ? encode(store.packs.find(pack => pack.id === id)) : ""
}
function metricValue(pack, metrics) {
    if (!valid(pack)) return null
    const value = metrics?.[pack.metric]
    return typeof value === "number" && Number.isFinite(value) && value >= 0 && value <= 100 ? Math.round(value) : null
}
