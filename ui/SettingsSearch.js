.pragma library

const maxQuery = 120
const maxResults = 32
function normalize(value) {
    return String(value ?? "").trim().toLowerCase().replace(/ı/g, "i").normalize("NFD")
        .replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9]+/g, " ").trim()
}
function terms(input) {
    if (typeof input !== "string" || input.length > maxQuery) return []
    const text = normalize(input)
    return text ? text.split(" ").slice(0, 8) : []
}
function rank(entries, input) {
    const words = terms(input)
    if (!words.length) return []
    const phrase = words.join(" ")
    const ranked = []
    for (const [index, entry] of entries.entries()) {
        if (!entry.supported || !entry.target || !entry.aliases?.length) continue
        const labels = entry.aliases.map(normalize)
        const context = [...(entry.sectionAliases ?? []), ...(entry.groupAliases ?? [])].map(normalize)
        const corpus = labels.concat(context).join(" ")
        if (!words.every(word => corpus.includes(word))) continue
        const score = labels.includes(phrase) ? 100 : labels.some(label => label.startsWith(phrase)) ? 80
            : words.every(word => labels.some(label => label.includes(word))) ? 60 : 20
        // Return only static labels plus an in-memory UI reference, never raw
        // control state, hints, file paths, callback functions, or setting values.
        ranked.push({score, index, result: {label: entry.label, section: entry.section,
            group: entry.group, sectionIndex: entry.sectionIndex, target: entry.target}})
    }
    return ranked.sort((a,b) => b.score-a.score || a.index-b.index).slice(0,maxResults).map(item => item.result)
}
