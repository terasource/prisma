.pragma library

// A provider listens while any of its views is alive. An island can fade out
// while a dock popup fades in, and mirrored docks may share the same provider.
// Only the final view to release a lease stops the provider.
var leases = []

function acquire(source, flag) {
    if (!source) return
    const existing = leases.find(row => row.source === source && row.flag === flag)
    if (existing) {
        existing.count++
        return
    }
    leases.push({source, flag, count: 1})
    source[flag] = true
}

function release(source, flag) {
    if (!source) return
    const index = leases.findIndex(row => row.source === source && row.flag === flag)
    if (index < 0) return
    if (--leases[index].count > 0) return
    leases.splice(index, 1)
    source[flag] = false
}
