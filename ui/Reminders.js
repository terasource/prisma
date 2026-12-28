.pragma library

// "20 dk sonra çayı kapat", "yarın 9:30 toplantı", "cuma 18.00 maç", "in 5 minutes stretch".
// Returns {at, text} with at in milliseconds, or null when the words name no moment.

function fold(text) {
    return String(text).toLowerCase().replace(/ı/g, "i").replace(/i̇/g, "i").normalize("NFD").replace(/[\u0300-\u036f]/g, "")
}

const units = [[/^(?:sn|saniye|sec|second|seconds)$/, 1000], [/^(?:dk|dakika|min|mins|minute|minutes)$/, 60000],
    [/^(?:sa|saat|h|hour|hours)$/, 3600000], [/^(?:gun|day|days)$/, 86400000]]
const weekdays = [["pazar", "sunday"], ["pazartesi", "monday"], ["sali", "tuesday"], ["carsamba", "wednesday"],
    ["persembe", "thursday"], ["cuma", "friday"], ["cumartesi", "saturday"]]

function parse(source, nowMs) {
    // Folding can change the length of the text, so words are matched one by one and the originals are kept.
    const original = String(source ?? "").trim().split(/\s+/).filter(Boolean)
    const words = original.map(fold)
    if (words.length < 2 || words.length > 60) return null
    const rest = used => original.slice(used).join(" ").trim()
    const found = (at, used) => {
        const text = rest(used)
        return text && Number.isFinite(at) && at > nowMs && at - nowMs < 366 * 86400000 ? { at, text } : null
    }

    // A span of time: "1,5 saat sonra …", "yarım saat sonra …", "1 saat 20 dk sonra …", "in 5 minutes …"
    let index = words[0] === "in" ? 1 : 0
    let span = 0
    while (index + 1 < words.length) {
        const joined = /^(\d+(?:[.,]\d+)?)([a-z]+)$/.exec(words[index])
        const amount = joined ? joined[1] : /^\d+(?:[.,]\d+)?$/.test(words[index]) ? words[index]
            : words[index] === "yarim" || words[index] === "half" ? "0.5" : words[index] === "bir" ? "1" : ""
        const unit = amount ? units.find(entry => entry[0].test(joined ? joined[2] : words[index + 1])) : null
        if (!unit) break
        span += Number(amount.replace(",", ".")) * unit[1]
        index += joined ? 1 : 2
    }
    if (span > 0) {
        if (words[index] === "sonra" || words[index] === "icinde" || words[index] === "later") return found(nowMs + span, index + 1)
        if (words[0] === "in") return found(nowMs + span, index)
        return null
    }

    // A time of day, perhaps with a day in front: "yarın 9:30 …", "cuma saat 18.00 …", "18:00'de …"
    index = 0
    const now = new Date(nowMs)
    let day = null
    if (["bugun", "today"].includes(words[0])) day = 0
    else if (["yarin", "tomorrow"].includes(words[0])) day = 1
    else {
        const wanted = weekdays.findIndex(names => names.includes(words[0]))
        if (wanted >= 0) day = (wanted - now.getDay() + 7) % 7
    }
    const weekday = day !== null && !["bugun", "today", "yarin", "tomorrow"].includes(words[0])
    if (day !== null) index = 1
    if (["saat", "at"].includes(words[index])) index++
    const clock = /^([01]?\d|2[0-3])[:.]([0-5]\d)(?:['’]?[dt][ea])?$/.exec(words[index] ?? "")
    if (!clock) return null
    const at = new Date(now.getFullYear(), now.getMonth(), now.getDate() + (day ?? 0), Number(clock[1]), Number(clock[2]))
    // A bare time that has passed means tomorrow; a weekday that has passed means next week.
    if (at.getTime() <= nowMs && day === null) at.setDate(at.getDate() + 1)
    else if (at.getTime() <= nowMs && weekday) at.setDate(at.getDate() + 7)
    return found(at.getTime(), index + 1)
}

// Calendar input also accepts a title followed by an explicit day/time,
// in either order: "Dentist at 3 pm tomorrow" or "Call mum tomorrow 6pm".
function appointment(source, nowMs) {
    const input = String(source ?? "").trim()
    const timeFirst = /^(.+?)\s+(?:at\s+)?(\d{1,2})(?::([0-5]\d))?\s*(am|pm)?\s+(today|tomorrow|bugün|yarın|sunday|monday|tuesday|wednesday|thursday|friday|saturday)$/i.exec(input)
    const dayFirst = !timeFirst && /^(.+?)\s+(today|tomorrow|bugün|yarın|sunday|monday|tuesday|wednesday|thursday|friday|saturday)\s+(?:(?:at|saat)\s+)?(\d{1,2})(?::([0-5]\d))?\s*(am|pm)?$/i.exec(input)
    if (!timeFirst && !dayFirst) return parse(input, nowMs)
    const [title, rawHour, minute, meridiem, day] = timeFirst
        ? timeFirst.slice(1) : [dayFirst[1], dayFirst[3], dayFirst[4], dayFirst[5], dayFirst[2]]
    let hour = Number(rawHour)
    if (meridiem) {
        if (hour < 1 || hour > 12) return null
        hour = hour % 12 + (meridiem.toLowerCase() === "pm" ? 12 : 0)
    } else if (hour > 23 || !minute) return null
    return parse(day + " " + hour + ":" + (minute || "00") + " " + title, nowMs)
}
