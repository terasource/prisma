.pragma library

// Only compare complete, canonical QKeySequence PortableText values from the
// current registration snapshot. Never guess from defaults, split on plus or
// comma, reorder modifiers, case-fold or attempt an OS-wide collision check.
function summarize(rows) {
    const result = Object.create(null)
    const seen = new Set()
    const owners = new Map()
    for (const row of Array.from(rows ?? [])) {
        if (!row || typeof row.id !== "string" || !/^[a-z][a-z0-9-]*$/.test(row.id)) continue
        if (seen.has(row.id)) { delete result[row.id]; continue }
        seen.add(row.id)
        const values = row.sequences
        if (!values || typeof values === "string" || !Number.isSafeInteger(values.length) || values.length < 0) continue
        const sequences = Array.from(values)
        if (sequences.some(value => typeof value !== "string" || !value || value !== value.trim() || /[\u0000-\u001f\u007f]/.test(value))) continue
        result[row.id] = { state: sequences.length ? "assigned" : "unassigned", sequences: Array.from(new Set(sequences)), duplicates: [] }
    }
    for (const id of Object.keys(result)) {
        for (const sequence of result[id].sequences) {
            if (!owners.has(sequence)) owners.set(sequence, 0)
            owners.set(sequence, owners.get(sequence) + 1)
        }
    }
    for (const id of Object.keys(result)) {
        const row = result[id]
        row.duplicates = row.sequences.filter(sequence => owners.get(sequence) > 1)
        if (row.duplicates.length) row.state = "duplicate"
    }
    return result
}
