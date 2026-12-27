.pragma library

// Local calendar days are not always 24 hours (DST). Construct both actual
// local boundaries instead of adding a fixed number of milliseconds.
function dayBounds(dateKey) {
    if (typeof dateKey !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(dateKey)) return null
    const [year,month,day] = dateKey.split('-').map(Number)
    const start = new Date(0)
    start.setHours(0,0,0,0)
    start.setFullYear(year,month-1,day)
    if (start.getFullYear() !== year || start.getMonth() !== month-1 || start.getDate() !== day) return null
    const end = new Date(start.getTime())
    end.setDate(end.getDate()+1)
    end.setHours(0,0,0,0)
    return {start:start.getTime(),end:end.getTime()}
}

function interval(event) {
    // All-day events and reminders are not busy timed intervals. Legacy
    // local events and ICS without DTEND have no known duration.
    if (!event || event.allDay === true || event.kind === 'reminder'
        || !Number.isSafeInteger(event.at) || !Number.isSafeInteger(event.endsAt)
        || event.endsAt <= event.at || Math.abs(event.at) > 8640000000000000
        || Math.abs(event.endsAt) > 8640000000000000) return null
    return {start:event.at,end:event.endsAt}
}

function occursOn(event,dateKey,day) {
    const timed = interval(event)
    if (timed && day) return timed.start < day.end && timed.end > day.start
    return event.date === dateKey || (event.allDay && event.endDate && event.date < dateKey && dateKey < event.endDate)
}

// Sweep clipped half-open intervals: O(n log n), no quadratic pair list.
// Every intersecting pair has both participants marked by the longest active
// predecessor or a previous intersection. Exact adjacency is not overlap.
function conflicts(rows,day) {
    const result = new Set()
    if (!day) return result
    const candidates = []
    for (const event of rows) {
        const timed = interval(event)
        if (!timed || typeof event.id !== 'string' || !event.id) continue
        const start = Math.max(timed.start,day.start), end = Math.min(timed.end,day.end)
        if (start < end) candidates.push({id:event.id,start,end})
    }
    candidates.sort((a,b)=>a.start-b.start || b.end-a.end)
    let longest = null
    for (const row of candidates) {
        if (longest && row.start < longest.end && row.id !== longest.id) {
            result.add(row.id)
            result.add(longest.id)
        }
        if (!longest || row.end > longest.end) longest = row
    }
    return result
}

function wallClock(epoch) {
    const date = new Date(epoch)
    return String(date.getHours()).padStart(2,'0')+':'+String(date.getMinutes()).padStart(2,'0')
}

function timeLabel(event,day) {
    const timed = interval(event)
    if (!timed || !day) return {start:event.time ?? '',end:'',continues:false,continuesAfter:false}
    const continues = timed.start < day.start, continuesAfter = timed.end > day.end
    return {start:continues ? '' : wallClock(timed.start),
            end:continuesAfter ? '' : timed.end === day.end ? '24:00' : wallClock(timed.end),
            continues,continuesAfter}
}

// Empty means a deliberately durationless point. Any nonempty optional end
// must be a full, later HH:mm on the same date. Backend separately rejects
// ambiguous/nonexistent local timezone endpoints.
function manualEndError(start,end) {
    if (end === '') return ''
    const clock = /^(?:[01][0-9]|2[0-3]):[0-5][0-9]$/
    if (typeof start !== 'string' || typeof end !== 'string' || !clock.test(start) || !clock.test(end)) return 'format'
    return end <= start ? 'order' : ''
}
