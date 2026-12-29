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

// Refract has one media island and one visual surface for each contiguous
// run of other readings. A user's explicit ordering can put status on both
// sides of media; no reading is moved or covered merely to paint a surface.
function statusSpans(order, entries, spacing) {
    const spans = []
    let current = null
    for (const entry of positions(order, entries, spacing)) {
        if (entry.id === "music") { current = null; continue }
        if (!current) {
            current = { x: entry.x, width: entry.width }
            spans.push(current)
        } else current.width = entry.x + entry.width - current.x
    }
    return spans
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

// Group ordering is opt-in. Legacy side preference remains the exact fallback.
const groups = Object.freeze(["apps", "status", "tray", "clock"])
function validGroupOrder(saved) {
    if (typeof saved !== "string") return false
    const values = saved.split(",")
    return values.length === groups.length && groups.every(id => values.includes(id))
}
function groupOrder(saved, legacySide) {
    if (validGroupOrder(saved)) return saved.split(",")
    return legacySide === "left" ? ["status", "tray", "clock", "apps"] : groups.slice()
}
function moveGroup(order, id, step) {
    const next = order.slice(), index = next.indexOf(id), target = index + step
    if (index < 0 || Math.abs(step) !== 1 || target < 0 || target >= next.length) return next
    next.splice(target, 0, next.splice(index, 1)[0])
    return next
}
// A side request concerns the Apps lane, not connector coordinates. It moves
// only the clock across Apps, keeping the other groups' relative arrangement.
function clockSideOrder(saved, legacySide, side) {
    if ((saved !== "" && !validGroupOrder(saved)) || !["left","right"].includes(legacySide)
        || !["left","right"].includes(side)) return null
    const current = groupOrder(saved,legacySide)
    if ((current.indexOf("clock") < current.indexOf("apps")) === (side === "left")) return null
    const next = current.filter(id => id !== "clock")
    next.splice(next.indexOf("apps") + (side === "right" ? 1 : 0),0,"clock")
    return next.join(",")
}
function groupLanes(order, widths, spacing, startPad, endPad, islandGap) {
    const apps = order.indexOf("apps")
    function lane(ids) {
        const shown = ids.filter(id => Number.isFinite(widths[id]) && widths[id] > 0)
        const measured = {}
        for (const id of shown) measured[id] = widths[id]
        const width = shown.length ? Math.ceil(shown.reduce((sum,id) => sum + measured[id], 0)
            + (shown.length - 1) * spacing + startPad + endPad + islandGap) : 0
        return {ids: shown, measured, width}
    }
    return {left:lane(order.slice(0, apps)), right:lane(order.slice(apps + 1))}
}
function groupTargets(lanes, trayWidth, spacing, startPad, islandGap) {
    const result = {}
    function place(lane, x) {
        for (const id of lane.ids) {
            result[id] = x
            x += lane.measured[id] + spacing
        }
    }
    place(lanes.left, startPad)
    place(lanes.right, trayWidth - lanes.right.width + islandGap + startPad)
    return result
}
