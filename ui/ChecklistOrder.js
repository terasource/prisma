.pragma library

// UI order proposals hold only bounded step identifiers, not mutable records.
// The planner performs the authoritative compare against its synchronized store.
function snapshot(items, limit) {
    if (!Number.isInteger(limit) || limit < 1 || limit > 24 || !Array.isArray(items) || items.length > limit) return null
    const ids = [], seen = new Set()
    for (const item of items) {
        const id = item?.id
        if (typeof id !== "string" || !/^[A-Za-z0-9_-]{1,64}$/.test(id) || seen.has(id)) return null
        seen.add(id)
        ids.push(id)
    }
    return ids
}
function matches(items, expected, limit) {
    const actual = snapshot(items, limit)
    return actual !== null && Array.isArray(expected) && actual.length === expected.length &&
        actual.every((id, index) => id === expected[index])
}
function plan(items, id, direction, limit) {
    if (direction !== -1 && direction !== 1) return null
    const before = snapshot(items, limit)
    if (!before) return null
    const origin = before.indexOf(id), index = origin + direction
    if (origin < 0 || index < 0 || index >= before.length) return null
    const after = before.slice()
    after[origin] = after[index]
    after[index] = id
    return {id, direction, before, after, index}
}
