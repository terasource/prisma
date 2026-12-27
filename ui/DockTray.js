.pragma library

const valid = /^[A-Za-z0-9][A-Za-z0-9_.-]{0,95}$/

function normalized(saved) {
    const result = []
    for (const key of String(saved ?? "").split(",").slice(0, 64))
        if (valid.test(key) && !result.includes(key)) result.push(key)
    return result
}

function pinnable(items, item) {
    return typeof item?.pinKey === "string" && valid.test(item.pinKey)
        && items.filter(other => other.pinKey === item.pinKey).length === 1
        && items.some(other => other.id === item.id && other.pinKey === item.pinKey)
}

function shown(items, pins, capacity) {
    return pins.map(key => items.find(item => item.pinKey === key))
        .filter(item => pinnable(items, item)).slice(0, capacity)
}

function toggled(pins, key) {
    if (!valid.test(key)) return pins
    return pins.includes(key) ? pins.filter(other => other !== key) : pins.concat([key]).slice(0, 64)
}

function icon(item) {
    return item.picture || "image://desktop-icons/app/" + (item.icon || "application-x-executable")
}

function fold(value) {
    return String(value ?? "").toLowerCase().replace(/ı/g, "i").normalize("NFD").replace(/[\u0300-\u036f]/g, "")
}

function search(items, query) {
    const words = fold(query).slice(0, 120).trim().split(/\s+/).filter(Boolean).slice(0, 12)
    return items.filter(item => {
        // Include the stable pin key, not the transient DBus address.
        const label = fold(item.name) + " " + fold(valid.test(item.pinKey ?? "") ? item.pinKey : "")
        return words.every(word => label.includes(word))
    })
}

function current(items, id) {
    if (!id) return null
    const matches = items.filter(item => item.id === id)
    return matches.length === 1 ? matches[0] : null
}

function visibility(item, pins, shown) {
    if (!pins.includes(item.pinKey)) return "unpinned"
    return shown.some(row => row.id === item.id && row.pinKey === item.pinKey) ? "visible" : "overflow"
}
