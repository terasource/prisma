.pragma library

const maxTags = 8
const maxTagLength = 24
const controls = /[\u0000-\u001f\u007f-\u009f\u00ad\u061c\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff]/

function fold(value) {
    return String(value ?? "").toLowerCase().replace(/ı/g, "i").normalize("NFD").replace(/[\u0300-\u036f]/g, "")
}

function cleanTag(raw) {
    if (typeof raw !== "string" || controls.test(raw) || raw.includes(",")) return ""
    const tag = raw.trim().replace(/\s+/g, " ")
    return tag.length <= maxTagLength && fold(tag) !== "" ? tag : ""
}

function parseTags(text) {
    if (typeof text !== "string" || controls.test(text)) return null
    const parts = text.split(",").map(value => value.trim()).filter(Boolean)
    if (parts.length > maxTags) return null
    const tags = [], seen = new Set()
    for (const part of parts) {
        const tag = cleanTag(part), key = fold(tag)
        if (!tag) return null
        if (!seen.has(key)) { seen.add(key); tags.push(tag) }
    }
    return tags
}

function tagsFor(row) {
    const tags = [], seen = new Set()
    const values = row?.tags
    if (!values || typeof values === "string" || !Number.isInteger(values.length) || values.length < 0) return tags
    for (let i = 0; i < Math.min(values.length, maxTags); ++i) {
        const tag = cleanTag(values[i]), key = fold(tag)
        if (tag && !seen.has(key)) { seen.add(key); tags.push(tag) }
    }
    return tags
}

function allTags(rows) {
    const all = new Map()
    for (const row of rows)
        for (const tag of tagsFor(row))
            if (!all.has(fold(tag))) all.set(fold(tag), tag)
    return Array.from(all.entries()).sort((a,b) => a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0).map(entry => entry[1])
}

function filter(rows, query, selectedTag) {
    const tokens = fold(query).slice(0, 120).trim().split(/\s+/).filter(Boolean).slice(0, 12)
    const wanted = fold(selectedTag)
    if (!tokens.length && !wanted) return rows
    return rows.filter(row => {
        const tags = tagsFor(row).map(fold)
        if (wanted && !tags.includes(wanted)) return false
        if (!tokens.length) return true
        const hay = fold(row?.text) + " " + tags.join(" ")
        return tokens.every(token => hay.includes(token))
    })
}

// The backend revalidates a canonical directory at link time. An inferred
// foreground context alone is not enough: it must exactly match a project
// explicitly bound to the active profile. Duplicate names cannot be
// distinguished in this compact, path-free UI, so they are not offered.
function verifiedProjectPath(context, profiles, activeId) {
    const path = context?.path
    if (typeof activeId !== "string" || !activeId || typeof path !== "string"
        || !path || path.length > 4096 || controls.test(path)
        || !/^(?:\/(?!\/)|[A-Za-z]:\/)/.test(path) || path.includes("\\")) return ""
    if (!profiles || typeof profiles === "string" || !Number.isInteger(profiles.length)
        || profiles.length < 1 || profiles.length > 1000) return ""
    const matched = Array.from(profiles).filter(row => row?.id === activeId)
    if (matched.length !== 1) return ""
    const linked = matched[0].projects
    if (typeof linked === "string" || !linked || !Number.isInteger(linked.length)
        || linked.length < 1 || linked.length > 1000) return ""
    const label = path.split("/").pop()
    const paths = Array.from(linked)
    if (!label || paths.filter(value => value === path).length !== 1
        || paths.filter(value => typeof value === "string" && value.split("/").pop() === label).length !== 1) return ""
    return path
}
function validProjectKey(key) {
    return typeof key === "string" && key.length === 64 && /^[0-9a-f]{64}$/.test(key)
}
function projectKeyFor(row) {
    return validProjectKey(row?.projectKey) ? row.projectKey : ""
}
function projectScope(rows, key) {
    if (key === "") return rows
    return validProjectKey(key) ? rows.filter(row => projectKeyFor(row) === key) : []
}
