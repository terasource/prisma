.pragma library
.import "DockReadings.js" as DockReadings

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
const dockVocabulary = [
    {side:"left", intent:"Saat uygulamaların solunda", phrases:["saat dock'ta sola","saat dockta sola","dock saatini sola tasi","move dock clock left","move dock clock to the left"]},
    {side:"right", intent:"Saat uygulamaların sağında", phrases:["saat dock'ta saga","saat dockta saga","dock saatini saga tasi","move dock clock right","move dock clock to the right"]}
]
function resolveDock(input) {
    const phrase=normalizedPhrase(input)
    const match=dockVocabulary.find(entry=>entry.phrases.includes(phrase))
    return match ? {side:match.side,intent:match.intent} : null
}
function validDockClockState(current) {
    return !!current && typeof current.localStore === "string" && current.localStore.length <= 8192
        && ["left","right"].includes(current.legacySide)
        && (current.groupOrder === "" || DockReadings.validGroupOrder(current.groupOrder))
}
function prepareDockPlan(intent,current,external=false,issuedAt=0) {
    if (external !== false && (external !== true || !Number.isSafeInteger(issuedAt) || issuedAt < 0)
        || !intent || !validDockClockState(current) || !dockVocabulary.some(entry=>entry.side===intent.side && entry.intent===intent.intent)) return null
    const next=DockReadings.clockSideOrder(current.groupOrder,current.legacySide,intent.side)
    if (!next) return null
    return {kind:"dock-clock", external, issuedAt, applied:false, side:intent.side, intent:intent.intent,
        beforeGroupOrder:current.groupOrder, beforeOrder:DockReadings.groupOrder(current.groupOrder,current.legacySide),
        legacySide:current.legacySide, afterGroupOrder:next, afterOrder:next.split(","),
        signature:stable(current)}
}
function dockAllowed(plan,current,blocked,applied,externalAllowed=false,now=0) {
    if (blocked || !plan || !validDockClockState(current) || plan.kind!=="dock-clock" || plan.invalidated || plan.applied!==applied
        || !(plan.external === false || plan.external === true && externalAllowed === true
            && (applied || Number.isSafeInteger(plan.issuedAt) && Number.isSafeInteger(now)
                && now >= plan.issuedAt && now - plan.issuedAt < 60000))
        || !dockVocabulary.some(entry=>entry.side===plan.side && entry.intent===plan.intent)
        || current.legacySide!==plan.legacySide || !matches(plan.signature,current)) return false
    const candidate=DockReadings.clockSideOrder(plan.beforeGroupOrder,plan.legacySide,plan.side)
    return !!candidate && candidate===plan.afterGroupOrder
        && stable(plan.beforeOrder)===stable(DockReadings.groupOrder(plan.beforeGroupOrder,plan.legacySide))
        && stable(plan.afterOrder)===stable(candidate.split(","))
        && current.groupOrder===(applied ? candidate : plan.beforeGroupOrder)
}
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
    return !safe && !presentation && !!plan && !(plan.external === true && plan.invalidated === true)
        && !!plan.applied === !!applied && matches(plan.signature, current)
}


// The only permitted local board change is a single placement value. A
// no-op, untrusted external plan, corrupted target or stale side cannot apply.
function todayAllowed(plan, current, blocked, applied, externalAllowed) {
    return !blocked && !!plan && plan.kind === "today" && (plan.external === false || plan.external === true && externalAllowed === true)
        && !(plan.external === true && plan.invalidated === true)
        && plan.applied === applied && validTodaySide(plan.beforeSide) && plan.beforeSide !== plan.side
        && todayVocabulary.some(entry => entry.side === plan.side && entry.intent === plan.intent)
        && current?.side === (applied ? plan.side : plan.beforeSide)
        && matches(plan.signature, current)
}
