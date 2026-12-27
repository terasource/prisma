.pragma library

function fold(text) {
    return String(text ?? "").toLocaleLowerCase().replace(/ı/g,"i").normalize("NFD").replace(/[\u0300-\u036f]/g,"")
}
function matching(rows, query, category, unread, seenBefore = -1) {
    const terms = fold(query).trim().split(/\s+/).filter(Boolean).slice(0,12)
    return Array.from(rows ?? []).filter(row => {
        if (category === "desktop" && !row.desktop || category === "ai" && row.desktop
            || category === "approval" && (row.desktop || row.approval !== true)
            || category === "recent" && !(seenBefore >= 0 && row.at > seenBefore)
            || category === "unread" && !Array.from(unread ?? []).some(entry => sameNotice(row, entry))) return false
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


// PromptNotifications owns at most 200 historical events with deduplicated
// IDs. Desktop daemon IDs cannot establish equivalent durable read identity.
// Track this session's explicit local decisions, not provider or OS read state.
const maxRead = 200
function knownReplies(history) {
    const known = new Map()
    for (const row of Array.from(history ?? [])) {
        if (!row || row.desktop || typeof row.id !== "string") continue
        if (known.has(row.id)) known.set(row.id,null)
        else known.set(row.id,completionEligible(row) ? row : null)
    }
    return known
}
function readEligible(row, history) {
    return completionEligible(row) && sameNotice(knownReplies(history).get(row.id),row)
}
function pruneRead(entries, history) {
    const known = knownReplies(history), seen = new Set(), result = []
    for (const entry of Array.from(entries ?? []).slice(0,maxRead)) {
        if (!entry || seen.has(entry.id) || !sameNotice(known.get(entry.id),entry)) continue
        seen.add(entry.id); result.push({id:entry.id,at:entry.at})
    }
    return result
}
function unreadReplies(history, entries, snoozes) {
    const known = knownReplies(history), read = new Map(pruneRead(entries,history).map(entry=>[entry.id,entry]))
    return Array.from(history ?? []).filter(row => completionEligible(row) && sameNotice(known.get(row.id),row)
        && !sameNotice(row,read.get(row.id) ?? {}) && !snoozedEntry(row,snoozes))
}
function markRead(entries, history, requested, snoozes) {
    if (!Array.isArray(requested) || !requested.length || requested.length > maxRead) return null
    const active = pruneRead(entries,history)
    const remaining = new Map(unreadReplies(history,active,snoozes).map(row=>[row.id,row]))
    const additions = new Map()
    for (const row of requested) {
        if (!completionEligible(row) || !sameNotice(remaining.get(row.id),row)) return null
        additions.set(row.id,{id:row.id,at:row.at})
    }
    return active.length + additions.size <= maxRead ? active.concat(Array.from(additions.values())) : null
}

// One atomic, local wall-clock preference. Disabled is ""; malformed settings
// or equal endpoints never create an all-day silence. Endpoints are [start,end).
function quietMinute(text) {
    if (typeof text !== "string" || text.length !== 5 || !/^(?:[01][0-9]|2[0-3]):[0-5][0-9]$/.test(text))
        return null
    return Number(text.slice(0,2)) * 60 + Number(text.slice(3))
}
function completionQuietSchedule(start, end) {
    const a = quietMinute(start), b = quietMinute(end)
    return a !== null && b !== null && a !== b ? start + "-" + end : null
}
function completionQuietRange(raw) {
    if (typeof raw !== "string" || raw.length !== 11 || raw[5] !== "-") return null
    const start = raw.slice(0,5), end = raw.slice(6)
    return completionQuietSchedule(start,end) === raw ? {start,end} : null
}
function completionQuietActive(raw, clock) {
    const range = completionQuietRange(raw)
    if (!range || typeof clock?.getHours !== "function" || typeof clock?.getMinutes !== "function") return false
    const hour = clock.getHours(), minute = clock.getMinutes()
    if (!Number.isInteger(hour) || hour < 0 || hour > 23 || !Number.isInteger(minute) || minute < 0 || minute > 59) return false
    const current = hour * 60 + minute, start = quietMinute(range.start), end = quietMinute(range.end)
    return start < end ? current >= start && current < end : current >= start || current < end
}
