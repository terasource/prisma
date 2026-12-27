.pragma library

function fold(text) {
    return String(text ?? "").toLocaleLowerCase().replace(/ı/g,"i").normalize("NFD").replace(/[\u0300-\u036f]/g,"")
}
function matching(rows, query, category, seenBefore) {
    const terms = fold(query).trim().split(/\s+/).filter(Boolean).slice(0,12)
    return Array.from(rows ?? []).filter(row => {
        if (category === "desktop" && !row.desktop || category === "ai" && row.desktop
            || category === "approval" && (row.desktop || row.approval !== true)
            || category === "unread" && !(seenBefore >= 0 && row.at > seenBefore)) return false
        // Only fields already presented in the notification surface. Do not
        // inspect raw project paths, file contents, or provider logs.
        const fields = row.desktop ? [row.source,row.summary,row.body] : [row.source,row.project,row.model,(row.session ?? "").slice(-8)]
        const indexed = fold(fields.join(" "))
        return terms.every(term => indexed.includes(term))
    })
}

// PromptNotifications emits approval:false only for completed responses. Desktop
// urgency is not reliably represented across native/KDE sources, so all desktop
// items (including unknown priority), approvals, and status-only agents stay out.
const snoozeDurationMs = 10 * 60 * 1000
const maxSnoozes = 32
function completionEligible(row) {
    return !!row && (row.desktop === undefined || row.desktop === false) && row.approval === false
        && !row.agentFeed && row.critical !== true && row.urgency !== 2
        && typeof row.id === "string" && row.id.length > 0 && row.id.length <= 256 && !/[\u0000-\u001f\u007f]/.test(row.id)
        && Number.isSafeInteger(row.at) && row.at > 0
}
function sameNotice(row, entry) { return completionEligible(row) && row.id === entry.id && row.at === entry.at }
function snoozedEntry(row, entries) { return Array.from(entries ?? []).find(entry => sameNotice(row, entry)) ?? null }
function activeSnoozes(entries, history, now) {
    if (!Number.isSafeInteger(now) || !Array.isArray(entries) || !entries.length) return []
    const current = Array.from(history ?? []).filter(completionEligible)
    const result = []
    for (const entry of entries.slice(0, maxSnoozes)) {
        if (!entry || !Number.isSafeInteger(entry.createdAt) || entry.expiresAt !== entry.createdAt + snoozeDurationMs
            || now < entry.createdAt || now >= entry.expiresAt || !current.some(row => sameNotice(row, entry))
            || result.some(old => old.id === entry.id && old.at === entry.at)) continue
        result.push({id:entry.id, at:entry.at, createdAt:entry.createdAt, expiresAt:entry.expiresAt})
    }
    return result
}
function snoozeCompletion(entries, history, row, now) {
    if (!completionEligible(row) || !Number.isSafeInteger(now) || !Number.isSafeInteger(now + snoozeDurationMs)
        || !Array.from(history ?? []).some(current => sameNotice(current, row))) return null
    const active = activeSnoozes(entries, history, now)
    if (active.length >= maxSnoozes || snoozedEntry(row, active)) return null
    return active.concat([{id:row.id, at:row.at, createdAt:now, expiresAt:now+snoozeDurationMs}])
}
function restoreCompletion(entries, history, row, now) {
    const active = activeSnoozes(entries, history, now)
    if (!snoozedEntry(row, active)) return null
    return active.filter(entry => !sameNotice(row, entry))
}
function historySlice(rows, active, showSnoozed) {
    return Array.from(rows ?? []).filter(row => !!snoozedEntry(row, active) === showSnoozed)
}
