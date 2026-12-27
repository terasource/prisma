.pragma library
.import "TodayData.js" as Today

// Widget manifest v1 is deliberately declarative data, not a plugin loader.
// There are no labels from the host, paths, URLs, code, scripts or permissions.
const prefix = "PrizmaWidget/1 "
const maxCode = 1024
const maximum = 3
const maxStore = maximum * maxCode * 2
const fields = ["format", "version", "id", "metric", "style"]
const percentageMetrics = ["cpu", "memory", "battery"]

function networkMetric(metric) { return metric === "networkDown" || metric === "networkUp" }

function valid(pack) {
    return !!pack && typeof pack === "object" && !Array.isArray(pack)
        && Object.keys(pack).length === fields.length && fields.every(key => Object.prototype.hasOwnProperty.call(pack,key))
        && pack.format === "prizma-widget" && pack.version === 1
        && typeof pack.id === "string" && /^community\.widget\.[a-z0-9][a-z0-9-]{0,31}$/.test(pack.id)
        && ([...percentageMetrics, "focus", "homeDiskFree"].includes(pack.metric) && ["number", "bar"].includes(pack.style)
            || (pack.metric === "clock" || networkMetric(pack.metric)) && pack.style === "number")
}
// A candidate describes exactly one fixed host reading. This is explanatory
// preflight, not a permission request, grant, provider registration or read.
function preflight(pack) {
    if (!valid(pack)) return null
    const reading = ({
        cpu:"cpuPercent", memory:"memoryPercent", battery:"batteryPercent", clock:"localClock",
        focus:"countdownRemaining", homeDiskFree:"homeAvailablePercent",
        networkDown:"downloadRate", networkUp:"uploadRate"
    })[pack.metric]
    return {reading, requiresExistingNetworkOptIn:networkMetric(pack.metric)}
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
const examples = [
    ["cpu-bar", "cpu", "bar"], ["memory-bar", "memory", "bar"], ["battery-bar", "battery", "bar"],
    ["clock", "clock", "number"], ["focus", "focus", "bar"],
    ["home-disk-free", "homeDiskFree", "bar"],
    ["network-down", "networkDown", "number"], ["network-up", "networkUp", "number"]
].map(row => encode({format:"prizma-widget", version:1, id:"community.widget." + row[0], metric:row[1], style:row[2]}))
const example = examples[0]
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
// Reorder only the installed manifests; no style or metric changes. A
// malformed/ambiguous store or a boundary move leaves the raw input intact.
function move(raw, id, delta) {
    const store = decodeStore(raw)
    if (!store.ok || typeof id !== "string" || (delta !== -1 && delta !== 1)) return null
    const from = store.packs.findIndex(pack => pack.id === id), to = from + delta
    if (from < 0 || to < 0 || to >= store.packs.length) return null
    const packs = store.packs.slice()
    const moved = packs[from]
    packs[from] = packs[to]
    packs[to] = moved
    return JSON.stringify(packs)
}
function exportCode(raw, id) {
    const store = decodeStore(raw)
    return store.ok ? encode(store.packs.find(pack => pack.id === id)) : ""
}
function metricValue(pack, metrics) {
    if (!valid(pack) || !percentageMetrics.includes(pack.metric)) return null
    const value = metrics?.[pack.metric]
    return typeof value === "number" && Number.isFinite(value) && value >= 0 && value <= 100 ? Math.round(value) : null
}

function digits(value) { return String(value).padStart(2, "0") }
function sampleReading(pack) {
    if (!valid(pack)) return null
    if (pack.metric === "clock") return {text:"09:41",progress:null}
    if (pack.metric === "focus") return {text:"12:30",progress:50}
    if (networkMetric(pack.metric)) return {bytesPerSecond:pack.metric === "networkDown" ? 1048576 : 65536,progress:null}
    return {text:"42%",progress:42}
}
// Share Today's exact validity and age contract. Only a single aggregate
// directional byte rate is returned; no interface or other snapshot fields.
function networkReading(pack, snapshot, now, optedIn) {
    if (!valid(pack) || !networkMetric(pack.metric) || optedIn !== true) return null
    const rates = Today.networkRates(snapshot, now)
    return rates ? {bytesPerSecond:pack.metric === "networkDown" ? rates.down : rates.up,progress:null} : null
}
// Callers supply only the selected pre-existing local value. No new provider,
// timer or personal context is involved.
function widgetReading(pack, value) {
    if (!valid(pack)) return null
    if (pack.metric === "clock") {
        if (!(value instanceof Date) || !Number.isFinite(value.getTime())) return null
        return {text:digits(value.getHours()) + ":" + digits(value.getMinutes()),progress:null}
    }
    if (pack.metric === "focus") {
        const seconds = value?.seconds, minutes = value?.minutes
        if (value?.active !== true || !Number.isSafeInteger(minutes) || minutes < 1 || minutes > 180
            || !Number.isSafeInteger(seconds) || seconds < 0 || seconds > minutes * 60) return null
        return {text:digits(Math.floor(seconds / 60)) + ":" + digits(seconds % 60),
            progress:seconds / (minutes * 60) * 100}
    }
    if (pack.metric === "homeDiskFree") {
        const total = value?.total, free = value?.free
        if (!Number.isSafeInteger(total) || total <= 0 || !Number.isSafeInteger(free) || free < 0 || free > total) return null
        const available = Math.round(free / total * 100)
        return {text:available + "%", progress:available}
    }
    const n = metricValue(pack, {[pack.metric]:value})
    return n === null ? null : {text:n + "%",progress:n}
}
function symbol(metric) { return metric === "focus" ? "timer" : metric === "homeDiskFree" ? "folder" : metric === "networkDown" ? "download" : metric === "networkUp" ? "up" : metric }
