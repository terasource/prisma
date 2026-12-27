.pragma library

// The permanent slots are independent of the current visibility of a reading.
// Clock, live recording and rewind indicators are deliberately fixed.
const defaultOrder = Object.freeze(["limits", "updates", "event", "network", "heat", "load",
    "memory", "weather", "music", "downloads", "notes", "sound", "battery", "desktop", "screenTime", "diskSpace"])

function normalized(saved) {
    const order = []
    const values = Array.isArray(saved) ? saved : typeof saved === "string" ? saved.split(",") : []
    for (const id of values.slice(0, 64).concat(defaultOrder)) {
        if (defaultOrder.includes(id) && !order.includes(id)) order.push(id)
    }
    return order
}

function visibleOrder(order, entries) {
    return normalized(order).filter(id => entries.some(entry => entry.id === id && entry.visible))
}

// Only visible slots are shifted, so unplugging a device or hiding a widget
// does not silently overwrite the position it will return to.
function moved(saved, visible, from, to) {
    const order = normalized(saved)
    const shown = order.filter(id => visible.includes(id))
    const first = shown.indexOf(from)
    const last = shown.indexOf(to)
    if (first < 0 || last < 0 || first === last) return order
    shown.splice(last, 0, shown.splice(first, 1)[0])
    let index = 0
    return order.map(id => visible.includes(id) ? shown[index++] : id)
}

function positions(order, entries, spacing) {
    const shown = visibleOrder(order, entries)
    const selected = shown.map(id => entries.find(entry => entry.id === id))
    if (!selected.length) return []
    let x = Math.min(...selected.map(entry => entry.x))
    return selected.map(entry => {
        const next = { id: entry.id, x, width: entry.width, original: entry.x }
        x += entry.width + spacing
        return next
    })
}

// The underlying Row still controls all widths and application overflow.
// Translation changes only the position, never the width or allocation.
function offsets(order, entries, spacing) {
    const result = {}
    for (const entry of positions(order, entries, spacing)) result[entry.id] = entry.x - entry.original
    return result
}

function targetAt(order, entries, spacing, from, translation) {
    const arranged = positions(order, entries, spacing)
    const source = arranged.find(entry => entry.id === from)
    if (!source || !Number.isFinite(translation)) return from
    const centre = source.x + source.width / 2 + translation
    let closest = source
    for (const entry of arranged) {
        if (Math.abs(entry.x + entry.width / 2 - centre) < Math.abs(closest.x + closest.width / 2 - centre)) closest = entry
    }
    return closest.id
}
