.pragma library

// Local references only. This module is deliberately data-only: no filesystem,
// process, URL-opening or desktop API is reachable from it.
const version = 1
const maxGroups = 12
const maxItems = 24
const maxTotal = 120
const maxName = 48
const maxLabel = 80
const maxRef = 2048
const maxStore = 131072
const maxCatalog = 2048
const maxId = 999999999
const controls = /[\u0000-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]/
const executable = /\.(?:app|bundle|desktop|lnk|url|exe|com|scr|msi|pkg|run|command|bat|cmd|ps1|psm1|sh|bash|zsh|fish|vbs|vbe|wsf|wsh|hta|reg|js|jse|jar|py|rb|pl)$/i

function empty() { return { version, nextId: 1, groups: [] } }
function exact(obj, keys) {
    return !!obj && typeof obj === "object" && !Array.isArray(obj)
        && Object.keys(obj).length === keys.length
        && keys.every(key => Object.prototype.hasOwnProperty.call(obj, key))
}
function text(value, limit) {
    if (typeof value !== "string" || controls.test(value)) return ""
    const trimmed = value.trim()
    return trimmed && trimmed.length <= limit ? trimmed : ""
}
function appId(value) { return text(value, maxRef) === value && !!value }
function label(value) {
    if (typeof value !== "string" || controls.test(value)) return ""
    return value.trim().slice(0, maxLabel)
}
function groupName(value) { return text(value, maxName) }

// QUrl dialogs produce file:/// URLs on all supported hosts. Reject authorities
// (including localhost), UNC, encoded separators, relative/traversal segments,
// and known launcher/script types. Store one canonical percent-encoded form.
function localReference(kind, url) {
    if (!["file", "folder"].includes(kind) || typeof url !== "string"
        || url.length > maxRef || !url.startsWith("file:///") || url.startsWith("file:////")
        || /[?#]/.test(url) || /%2f|%5c/i.test(url)) return null
    let path
    try { path = decodeURIComponent(url.slice(7)) } catch (_) { return null }
    if (!path.startsWith("/") || path.startsWith("//") || controls.test(path) || path.includes("\\")) return null
    if (kind === "file" && path.endsWith("/")) return null
    // Preserve drive roots, but otherwise remove the folder picker trailing slash.
    if (path !== "/" && !/^\/[a-z]:\/$/i.test(path)) path = path.replace(/\/+$/, "")
    const parts = path.slice(1).split("/")
    if (parts.some((part, index) => part === "." || part === ".."
            || (part.includes(":") && !(index === 0 && /^[a-z]:$/i.test(part)))
            || (/^\/[a-z]:\//i.test(path) && /[ .]$/.test(part))
            || (!part && !(index === parts.length - 1 && (path === "/" || /^\/[a-z]:\/$/i.test(path)))))) return null
    const basename = parts.filter(Boolean).slice(-1)[0] || "/"
    if (executable.test(basename.replace(/[ .]+$/, ""))) return null
    let ref
    try {
        ref = "file:///" + parts.map((part, index) => index === 0 && /^[a-z]:$/i.test(part)
            ? part : encodeURIComponent(part)).join("/")
    } catch (_) { return null }
    const name = label(basename)
    return name && ref.length <= maxRef ? { kind, ref, label: name } : null
}

function appChoices(rows, query = "") {
    if (!Array.isArray(rows)) return []
    const needle = typeof query === "string" ? query.trim().toLowerCase().slice(0, maxName) : ""
    const seen = new Set(), result = []
    for (const row of rows.slice(0, maxCatalog)) {
        if (!appId(row?.id) || seen.has(row.id)) continue
        const name = label(row.name)
        if (!name) continue
        seen.add(row.id)
        if (needle && !name.toLowerCase().includes(needle)) continue
        result.push({ id: row.id, name })
    }
    return result
}
function resolveApp(item, rows) {
    if (!item || item.kind !== "app" || !appId(item.ref)) return null
    return appChoices(rows).find(row => row.id === item.ref) ?? null
}

function validItem(item) {
    if (!exact(item, ["kind", "ref", "label"])) return false
    if (item.kind === "app") return appId(item.ref) && !!label(item.label) && label(item.label) === item.label
    const local = localReference(item.kind, item.ref)
    return !!local && local.ref === item.ref && local.label === item.label
}
function validState(state) {
    if (!exact(state, ["version", "nextId", "groups"]) || state.version !== version
        || !Number.isInteger(state.nextId) || state.nextId < 1 || state.nextId > maxId
        || !Array.isArray(state.groups) || state.groups.length > maxGroups) return false
    const names = new Set(), ids = new Set()
    let total = 0
    for (const group of state.groups) {
        if (!exact(group, ["id", "name", "items"]) || typeof group.id !== "string"
            || !/^g[1-9][0-9]{0,8}$/.test(group.id) || Number(group.id.slice(1)) >= state.nextId
            || !groupName(group.name) || groupName(group.name) !== group.name
            || ids.has(group.id) || names.has(group.name.toLowerCase())
            || !Array.isArray(group.items) || group.items.length > maxItems) return false
        names.add(group.name.toLowerCase())
        ids.add(group.id)
        total += group.items.length
        if (total > maxTotal) return false
        const keys = new Set()
        for (const item of group.items) {
            if (!validItem(item)) return false
            const key = item.kind + ":" + item.ref
            if (keys.has(key)) return false
            keys.add(key)
        }
    }
    return true
}
function encode(state) {
    if (!validState(state)) return null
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
function checked(state) { return encode(state) !== null ? state : null }
function createGroup(state, name) {
    name = groupName(name)
    if (!validState(state) || !name || state.groups.length >= maxGroups || state.nextId >= maxId) return null
    return checked({ version: state.version, nextId: state.nextId + 1,
        groups: state.groups.concat([{ id: "g" + state.nextId, name, items: [] }]) })
}
function updateGroup(state, id, change) {
    if (!validState(state)) return null
    const at = state.groups.findIndex(group => group.id === id)
    if (at < 0) return null
    const changed = change(state.groups[at])
    if (!changed) return null
    const groups = state.groups.slice()
    groups[at] = changed
    return checked({ version: state.version, nextId: state.nextId, groups })
}
function renameGroup(state, id, name) {
    name = groupName(name)
    return name ? updateGroup(state, id, group => ({ id: group.id, name, items: group.items })) : null
}
function removeGroup(state, id) {
    if (!validState(state) || !state.groups.some(group => group.id === id)) return null
    return checked({ version: state.version, nextId: state.nextId, groups: state.groups.filter(group => group.id !== id) })
}
function addItem(state, id, item) {
    if (!validItem(item)) return null
    return updateGroup(state, id, group => ({ id: group.id, name: group.name, items: group.items.concat([item]) }))
}
function addApp(state, id, reference, rows) {
    const found = appChoices(rows).find(row => row.id === reference)
    return found ? addItem(state, id, { kind: "app", ref: found.id, label: found.name }) : null
}
function addLocal(state, id, kind, url) {
    const item = localReference(kind, url)
    return item ? addItem(state, id, item) : null
}
function removeItem(state, id, kind, ref) {
    return updateGroup(state, id, group => {
        if (!group.items.some(item => item.kind === kind && item.ref === ref)) return null
        return { id: group.id, name: group.name, items: group.items.filter(item => item.kind !== kind || item.ref !== ref) }
    })
}

// Moving an existing reference changes two group arrays in a single valid
// next state. It never resolves, opens or recreates the referenced object.
function moveTargets(state, source, kind, ref) {
    if (!validState(state)) return []
    const origin = state.groups.find(group => group.id === source)
    if (!origin?.items.some(item => item.kind === kind && item.ref === ref)) return []
    return state.groups.filter(group => group.id !== source && group.items.length < maxItems
        && !group.items.some(item => item.kind === kind && item.ref === ref))
        .map(group => ({id:group.id, name:group.name, count:group.items.length}))
}
function moveReference(state, source, target, kind, ref) {
    if (!moveTargets(state, source, kind, ref).some(group => group.id === target)) return null
    const item = state.groups.find(group => group.id === source).items.find(row => row.kind === kind && row.ref === ref)
    const groups = state.groups.map(group => group.id === source
        ? {id:group.id, name:group.name, items:group.items.filter(row => row.kind !== kind || row.ref !== ref)}
        : group.id === target ? {id:group.id, name:group.name, items:group.items.concat([item])} : group)
    return checked({version:state.version, nextId:state.nextId, groups})
}
function previewMove(state, source, target, kind, ref) {
    const next = moveReference(state, source, target, kind, ref)
    return next ? {before:encode(state), after:encode(next), source, target, kind, ref} : null
}
function applyMove(state, plan) {
    if (!exact(plan, ["before","after","source","target","kind","ref"]) || encode(state) !== plan.before) return null
    const next = moveReference(state, plan.source, plan.target, plan.kind, plan.ref)
    return next && encode(next) === plan.after ? next : null
}

// One bounded data-only batch. The caller independently revalidates each
// watcher ID against the live metadata service before supplying its URL.
function autoFileBatch(state, target, folder, extensions, rows) {
    const base = localReference("folder", folder)
    if (!validState(state) || !state.groups.some(group => group.id === target) || !base
            || !Array.isArray(extensions) || !extensions.length || extensions.length > 16
            || extensions.some(ext => typeof ext !== "string" || !/^[a-z0-9]{1,12}$/.test(ext))
            || !Array.isArray(rows) || rows.length > 32) return null
    const prefix = base.ref.endsWith("/") ? base.ref : base.ref + "/"
    let next = state, capacity = false
    const accepted = [], added = [], seen = new Set()
    for (const row of rows) {
        if (typeof row?.id !== "string" || !row.id || seen.has(row.id)) continue
        seen.add(row.id)
        const item = localReference("file", row.ref)
        if (!item || !item.ref.startsWith(prefix) || item.ref.slice(prefix.length).includes("/")) continue
        const basename = decodeURIComponent(item.ref.slice(prefix.length))
        const ext = basename.split(".").slice(-1)[0].toLowerCase()
        if (!basename.includes(".") || !extensions.includes(ext)) continue
        const group = next.groups.find(entry => entry.id === target)
        if (group.items.some(existing => existing.kind === "file" && existing.ref === item.ref)) {
            accepted.push(row.id)
            continue
        }
        const changed = addItem(next, target, item)
        if (!changed) { capacity = true; continue }
        next = changed
        accepted.push(row.id)
        added.push(item)
    }
    return {state: next, accepted, added, capacity}
}
