.pragma library

// A tiny local intent vocabulary. Exact normalized phrases only; no inference,
// model calls, arbitrary commands, or partial/compound instruction matching.
const vocabulary = [
    { id: "aksam", intent: "Daha sıcak", phrases: ["daha sicak yap", "daha sicak olsun", "make it feel warmer", "make it warmer", "warmer"] },
    { id: "tayf", intent: "Daha koyu", phrases: ["daha koyu yap", "daha karanlik yap", "make it darker", "make it feel darker", "darker"] },
    { id: "sade", intent: "Daha sakin", phrases: ["daha sakin yap", "daha sade yap", "make it calmer", "make it feel calmer", "calmer"] },
    { id: "inci", intent: "Daha aydınlık", phrases: ["daha aydinlik yap", "daha parlak yap", "make it brighter", "make it feel brighter", "brighter"] }
]

function resolve(input) {
    if (typeof input !== "string" || input.length > 80 || /[\r\n\t]/.test(input)) return null
    const phrase = input.trim().toLowerCase().replace(/ı/g, "i").normalize("NFD")
        .replace(/[\u0300-\u036f]/g, "").replace(/ +/g, " ").replace(/[.!?]$/, "")
    const match = vocabulary.find(entry => entry.phrases.includes(phrase))
    return match ? { id: match.id, intent: match.intent } : null
}

// A snapshot fingerprint compares concrete preference values rather than merely
// a theme name. Key ordering does not affect whether a preview is stale.
function stable(value) {
    if (!value || typeof value !== "object") return JSON.stringify(value)
    if (Array.isArray(value)) return "[" + value.map(stable).join(",") + "]"
    return "{" + Object.keys(value).sort().map(key => JSON.stringify(key) + ":" + stable(value[key])).join(",") + "}"
}

function matches(review, current) { return !!review && review === stable(current) }
function allowed(plan, current, safe, presentation, applied) {
    return !safe && !presentation && !!plan && !!plan.applied === !!applied && matches(plan.signature, current)
}
