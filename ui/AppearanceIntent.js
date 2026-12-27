.pragma library

// A tiny local intent vocabulary. Exact normalized phrases only; no inference,
// model calls, arbitrary commands, or partial/compound instruction matching.
const vocabulary = [
    { id: "aksam", intent: "Daha sıcak", phrases: ["daha sicak yap", "daha sicak olsun", "make it feel warmer", "make it warmer", "warmer"] },
    { id: "tayf", intent: "Daha koyu", phrases: ["daha koyu yap", "daha karanlik yap", "make it darker", "make it feel darker", "darker"] },
    { id: "sade", intent: "Daha sakin", phrases: ["daha sakin yap", "daha sade yap", "make it calmer", "make it feel calmer", "calmer"] },
    { id: "inci", intent: "Daha aydınlık", phrases: ["daha aydinlik yap", "daha parlak yap", "make it brighter", "make it feel brighter", "brighter"] }
]

// Separate from theme vocabulary: local board preferences may only be
// requested as a distinct today.place review, never as theme IDs.
const todayVocabulary = [
    { side: "right", intent: "Bugün sağda", phrases: ["gunumu saga ekle", "bugun panelini saga ekle", "add today to the right", "move today to the right"] },
    { side: "left", intent: "Bugün solda", phrases: ["gunumu sola ekle", "bugun panelini sola ekle", "add today to the left", "move today to the left"] },
    { side: "off", intent: "Bugün kapalı", phrases: ["gunumu kapat", "gunumu kaldir", "bugun panelini kapat", "turn off today", "hide today panel"] }
]
function normalizedPhrase(input) {
    if (typeof input !== "string" || input.length > 80 || /[\r\n\t]/.test(input)) return ""
    return input.trim().toLowerCase().replace(/ı/g, "i").normalize("NFD")
        .replace(/[\u0300-\u036f]/g, "").replace(/ +/g, " ").replace(/[.!?]$/, "")
}
function resolve(input) {
    const phrase = normalizedPhrase(input)
    const match = vocabulary.find(entry => entry.phrases.includes(phrase))
    return match ? { id: match.id, intent: match.intent } : null
}
function resolveToday(input) {
    const phrase = normalizedPhrase(input)
    const match = todayVocabulary.find(entry => entry.phrases.includes(phrase))
    return match ? { side: match.side, intent: match.intent } : null
}
function validTodaySide(side) { return todayVocabulary.some(entry => entry.side === side) }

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


// The only permitted local board change is a single placement value. A
// no-op, untrusted external plan, corrupted target or stale side cannot apply.
function todayAllowed(plan, current, blocked, applied, externalAllowed) {
    return !blocked && !!plan && plan.kind === "today" && (plan.external === false || plan.external === true && externalAllowed === true)
        && plan.applied === applied && validTodaySide(plan.beforeSide) && plan.beforeSide !== plan.side
        && todayVocabulary.some(entry => entry.side === plan.side && entry.intent === plan.intent)
        && current?.side === (applied ? plan.side : plan.beforeSide)
        && matches(plan.signature, current)
}
