.pragma library
.import "DesktopOrganizer.js" as Organizer

const maxRows = 120
const maxDepth = 12

function fold(value) {
    return String(value ?? "").toLowerCase().replace(/ı/g, "i").normalize("NFD").replace(/[\u0300-\u036f]/g, "")
}

function folderLabel(ref) {
    const local = Organizer.localReference("folder", String(ref ?? ""))
    if (!local) return ""
    try { return decodeURIComponent(local.ref.slice(7).split("/").filter(Boolean).slice(-1)[0] ?? "/") } catch (_) { return "" }
}

// This is only a lexical scope check for references returned by the backend.
// The listing service must still verify a reviewed child and reject unsafe
// volumes, symlinks or replaced folders before the explicit read.
function directChild(parent, ref, kind = "folder") {
    const localParent = Organizer.localReference("folder", parent)
    const local = Organizer.localReference(kind, ref)
    if (!localParent || localParent.ref !== parent || !local || local.ref !== ref)
        return false
    const prefix = parent.endsWith("/") ? parent : parent + "/"
    return ref.startsWith(prefix) && ref.length > prefix.length
        && !ref.slice(prefix.length).includes("/")
}

// Back and Forward are the two sides of a single selected-root ancestry.
// Validate the entire chain rather than accepting a stale or injected route.
function validRoute(root, history, folder, forward) {
    if (!Array.isArray(history) || !Array.isArray(forward)
        || history.length + forward.length > maxDepth) return false
    const local = Organizer.localReference("folder", root)
    if (!local || local.ref !== root) return false
    const route = history.concat([folder], forward)
    return route[0] === root && route.every((ref, index) => !index || directChild(route[index - 1], ref))
}

// Clicking an already visited ancestor is equivalent to repeated Back, but
// starts only one fresh read and keeps all skipped successful visits available
// for explicit Forward. The index and exact reference are both checked.
function ancestorRoute(root, history, folder, forward, index, ref) {
    if (!validRoute(root, history, folder, forward) || !Number.isInteger(index)
        || index < 0 || index >= history.length || history[index] !== ref) return null
    return {folder: ref, history: history.slice(0, index),
            forward: history.slice(index + 1).concat([folder], forward)}
}

function normalized(input) {
    if (!input || !Number.isInteger(input.length) || input.length < 0 || input.length > maxRows)
        return []
    const rows = [], seen = new Set()
    for (let i = 0; i < input.length; ++i) {
        const row = input[i]
        const local = Organizer.localReference(row?.kind, row?.ref)
        if (!local || seen.has(local.ref)) continue
        let name
        try { name = decodeURIComponent(local.ref.split("/").filter(Boolean).slice(-1)[0] ?? "") } catch (_) { continue }
        if (!name || row.name !== undefined && row.name !== name) continue
        seen.add(local.ref)
        const size = local.kind === "file" && Number.isFinite(row.size) && Number.isInteger(row.size) && row.size >= 0 ? row.size : -1
        rows.push({kind: local.kind, ref: local.ref, name, size, openable: local.kind === "file" && row.openable === true})
    }
    return rows
}

// One adaptive column policy for the same reviewed list in either mode.
// Keep enough room for two explicit action buttons; never create an
// unbounded number of cells when the panel is widened.
function viewColumns(mode, width) {
    return mode === "grid" && Number.isFinite(width) && width > 0
        ? Math.max(1, Math.min(4, Math.floor(width / 124))) : 1
}

function reviewRows(rows, review) {
    if (!Array.isArray(rows) || rows.length > maxRows || typeof review !== "string" || !review) return []
    return rows.map(row => Object.assign({}, row, {review}))
}

// The delegate's exact review is part of its rendered identity. A stale
// action or one filtered out of the visible model cannot select another row.
function visibleReference(rows, currentReview, renderedReview, ref) {
    if (!currentReview || renderedReview !== currentReview || !Array.isArray(rows) || rows.length > maxRows) return null
    return rows.find(row => row?.review === currentReview && row.ref === ref) ?? null
}

function compareName(a, b) {
    const left = fold(a.name), right = fold(b.name)
    return left < right ? -1 : left > right ? 1 : a.name < b.name ? -1 : a.name > b.name ? 1 : 0
}

function visible(rows, query, sort) {
    const tokens = fold(query).slice(0, 120).trim().split(/\s+/).filter(Boolean).slice(0, 12)
    const selected = rows.filter(row => tokens.every(token => fold(row.name).includes(token)))
    return selected.sort((a,b) => {
        if (a.kind !== b.kind) return a.kind === "folder" ? -1 : 1
        const name = compareName(a,b)
        if (a.kind === "file" && (sort === "sizeAsc" || sort === "sizeDesc")) {
            if ((a.size < 0) !== (b.size < 0)) return a.size < 0 ? 1 : -1
            if (a.size >= 0 && b.size >= 0 && a.size !== b.size)
                return sort === "sizeAsc" ? a.size - b.size : b.size - a.size
        }
        return sort === "nameDesc" ? -name : name
    })
}
