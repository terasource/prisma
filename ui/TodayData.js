.pragma library
.import "CalendarIntervals.js" as Calendar

// Display-only projections. Never return links, paths, task IDs or provider data.
function text(value, limit = 100) {
    return typeof value === "string"
        ? value.replace(/[\u0000-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]/g, " ").replace(/\s+/g, " ").trim().slice(0, limit)
        : ""
}
function percent(value) {
    return typeof value === "number" && Number.isFinite(value) && value >= 0 && value <= 100
        ? Math.round(value) : null
}
function temperature(value) {
    return typeof value === "number" && Number.isFinite(value) && value >= -100 && value <= 100
        ? Math.round(value) : null
}
function dateKey(date) {
    if (!date || typeof date.getTime !== "function" || !Number.isFinite(date.getTime())) return ""
    return String(date.getFullYear()).padStart(4, "0") + "-" +
        String(date.getMonth() + 1).padStart(2, "0") + "-" + String(date.getDate()).padStart(2, "0")
}
function clockLabel(date) {
    return String(date.getHours()).padStart(2, "0") + ":" + String(date.getMinutes()).padStart(2, "0")
}
function agenda(events, now) {
    const date = dateKey(now)
    if (!date) return { total: 0, rows: [] }
    const firstMinute = Math.floor(now.getTime() / 60000) * 60000 - 600000
    const items = []
    for (const row of events || []) {
        if (!row || !text(row.title) || row.kind === "reminder") continue
        if (row.allDay === true) {
            if (row.date === date) items.push({ title: text(row.title), time: "", allDay: true, order: -1 })
            continue
        }
        const time = typeof row.time === "string" && /^([01]\d|2[0-3]):[0-5]\d$/.test(row.time) ? row.time : ""
        const at = typeof row.at === "number" && row.at > 0 && Number.isFinite(row.at) ? row.at
            : row.date === date && time ? new Date(date + "T" + time + ":00").getTime() : NaN
        const start = new Date(at)
        if (!Number.isFinite(at) || at < firstMinute || dateKey(start) !== date) continue
        items.push({ title: text(row.title), time: clockLabel(start), allDay: false, order: at })
    }
    items.sort((a,b) => a.order - b.order)
    return { total: items.length, rows: items.slice(0,3).map(({title,time,allDay}) => ({title,time,allDay})) }
}
// Local calendar week, including elapsed appointments on today's date. Every
// row is one day's count and earliest appointment preview; no raw event data
// or synthetic times/durations cross the display boundary.
function weekAgenda(events, key) {
    const bounds = Calendar.dayBounds(key)
    if (!bounds) return []
    const days = []
    let date = key
    for (let index = 0; index < 7; ++index) {
        const day = Calendar.dayBounds(date)
        if (!day) break
        let total = 0, first = null, earliest = Infinity
        for (const row of events || []) {
            if (!row || row.kind === "reminder") continue
            const title = text(row.title)
            if (!title) continue
            const allDay = row.allDay === true
            let time = "", continues = false, order = -Infinity
            if (allDay) {
                if (!Calendar.dayBounds(row.date)) continue
                if (row.endDate && (!Calendar.dayBounds(row.endDate) || row.endDate <= row.date)) continue
                if (!Calendar.occursOn(row,date,day)) continue
            } else {
                const span = Calendar.interval(row)
                if (span) {
                    if (!Calendar.occursOn(row,date,day)) continue
                    const label = Calendar.timeLabel(row,day)
                    time = label.start
                    continues = label.continues
                    order = span.start
                } else {
                    // Epoch is authoritative if supplied; a legacy point
                    // without it must have an exact valid local date/time.
                    const legacyTime = typeof row.time === "string" && /^([01]\d|2[0-3]):[0-5]\d$/.test(row.time) ? row.time : ""
                    const at = typeof row.at === "number" && Number.isSafeInteger(row.at) && row.at > 0
                        ? row.at : row.at == null && row.date === date && legacyTime
                            ? new Date(date + "T" + legacyTime + ":00").getTime() : NaN
                    const start = new Date(at)
                    if (!Number.isFinite(at) || at < day.start || at >= day.end || dateKey(start) !== date) continue
                    time = clockLabel(start)
                    if (row.at == null && time !== legacyTime) continue
                    order = at
                }
            }
            total++
            if (!first || order < earliest) {
                earliest = order
                first = {title,time,allDay,continues}
            }
        }
        days.push({date,total,first})
        date = dateKey(new Date(day.end))
    }
    return days
}
function tasks(rows) {
    const items = (rows || []).filter(row => row && row.completed === false && text(row.title))
    return { total: items.length, rows: items.slice(0,2).map(row => ({ title: text(row.title) })) }
}
function weather(row) {
    const value = temperature(row?.temperature)
    if (value === null) return null
    return { temperature: value, condition: text(row.condition, 60), city: text(row.city, 60),
        high: temperature(row.high), low: temperature(row.low) }
}
function media(row) {
    if (row?.available !== true) return null
    const title = text(row.title), artist = text(row.artist)
    if (!title && !artist) return null
    return { title, artist, playing: row.playing === true }
}
// Retain only the logger's latest dated aggregate, not the entire week or
// foreground entries. This is sampled on the logger/settings update, not on
// every clock tick. The current-day check below is deliberately independent.
function screenTimeSnapshot(week, seconds) {
    if (!Array.isArray(week) || week.length < 1 || week.length > 7
            || !Number.isInteger(seconds) || seconds < 0) return null;
    const latest = week[week.length - 1];
    if (!latest || typeof latest.date !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(latest.date)
            || latest.seconds !== seconds) return null;
    return {date: latest.date, seconds};
}
function screenTime(snapshot, now) {
    // Do not relabel yesterday's reading while midnight awaits the logger's
    // next ordinary update, or accept impossible local-day durations.
    const key = dateKey(now);
    if (!key || !snapshot || snapshot.date !== key || !Number.isInteger(snapshot.seconds) || snapshot.seconds < 0) return null;
    const start = new Date(now.getTime());
    start.setHours(0, 0, 0, 0);
    const elapsed = Math.floor((now.getTime() - start.getTime()) / 1000);
    return Number.isFinite(elapsed) && snapshot.seconds <= elapsed ? snapshot.seconds : null;
}
// New links live only on the actual board owner. Use existing readiness
// flags and callable backend methods; never query devices or retain metadata.
function quickShortcuts(panel, allowed, existingBattery) {
    if (!allowed || !panel || panel.organizerPreviewOnly !== false || panel.mirror !== false
            || panel.safeMode === true || panel.presentationMode === true
            || panel.tools?.clipboardPrivate === true || panel.tools?.presentationMode === true
            || typeof panel.toggle !== "function") return []
    const session = panel.session
    const devices = session?.devices
    const audio = session?.audioReady === true && typeof session.setVolume === "function"
        && typeof session.toggleMute === "function"
    const radio = typeof session?.toggleDevice === "function"
        && (devices?.wifiReady === true || devices?.bluetoothReady === true || devices?.micReady === true)
    const brightness = typeof session?.setBrightness === "function"
        && (percent(devices?.brightness) !== null
            || Array.from(devices?.brightnessDisplays ?? []).some(display => percent(display?.value) !== null))
    const power = typeof session?.setPowerProfile === "function"
        && Array.from(devices?.powerProfiles ?? []).some(profile => ["power-saver","balanced","performance"].includes(profile))
    const studio = panel.nativeHub ?? panel.studio
    const mixer = audio && typeof studio?.refreshAudio === "function"
        && typeof studio.setPlayerVolume === "function" && typeof studio.mutePlayer === "function"
        && typeof studio.selectAudio === "function"
    const battery = percent(panel.batteryPercent ?? panel.metrics?.battery ?? session?.metrics?.battery) !== null
    const routes = []
    if (audio || radio || brightness || power) routes.push("controls")
    if (mixer) routes.push("mixer")
    if (battery && !existingBattery) routes.push("battery")
    return routes
}
function shortcut(mode, restricted, quickRoutes = []) {
    return !restricted && (["calendar","dashboard","focus","activity","metrics","battery","overview"].includes(mode)
        || (["controls","mixer"].includes(mode) && quickRoutes.includes(mode)))
}

// Local, data-only visibility. Clock stays available; do not overwrite corrupt
// preferences simply because a settings panel was opened.
const optionalCards = ["weather","agenda","tasks","focus","media","system"];
function readHidden(encoded) {
    if (encoded === "") return [];
    if (typeof encoded !== "string" || encoded.length > 256) return null;
    try {
        const ids = JSON.parse(encoded);
        if (!Array.isArray(ids) || ids.length > optionalCards.length
            || ids.some(id => !optionalCards.includes(id)) || new Set(ids).size !== ids.length) return null;
        return optionalCards.filter(id => ids.includes(id));
    } catch (_) { return null; }
}
function toggleHidden(encoded, id) {
    const hidden = readHidden(encoded);
    if (hidden === null || !optionalCards.includes(id)) return null;
    return JSON.stringify(optionalCards.filter(key => key === id ? !hidden.includes(key) : hidden.includes(key)));
}

// Full permutation of optional cards only. Stored separately from visibility
// so old visibility settings retain their meaning and the clock is always first.
function readOrder(encoded) {
    if (encoded === "") return optionalCards.slice();
    if (typeof encoded !== "string" || encoded.length > 256) return null;
    try {
        const ids = JSON.parse(encoded);
        if (!Array.isArray(ids) || ids.length !== optionalCards.length
            || ids.some(id => !optionalCards.includes(id)) || new Set(ids).size !== ids.length) return null;
        return ids;
    } catch (_) { return null; }
}
// A direct drop inserts at the target's previous enabled rank. Hidden cards
// retain their original slots; no unavailable or clock ID can be moved.
function dropOrder(encoded, hiddenEncoded, id, targetId) {
    const ordered = readOrder(encoded), hidden = readHidden(hiddenEncoded);
    if (ordered === null || hidden === null || id === targetId) return null;
    const enabled = ordered.filter(key => !hidden.includes(key));
    const from = enabled.indexOf(id), target = enabled.indexOf(targetId);
    if (from < 0 || target < 0) return null;
    enabled.splice(from, 1);
    enabled.splice(target, 0, id);
    let index = 0;
    return JSON.stringify(ordered.map(key => hidden.includes(key) ? key : enabled[index++]));
}
function moveOrder(encoded, hiddenEncoded, id, delta) {
    const ordered = readOrder(encoded), hidden = readHidden(hiddenEncoded);
    if (ordered === null || hidden === null || !optionalCards.includes(id) || hidden.includes(id)
            || (delta !== -1 && delta !== 1)) return null;
    const from = ordered.indexOf(id);
    let target = from + delta;
    // Hidden cards retain their positions; the move swaps neighbouring enabled cards.
    while (target >= 0 && target < ordered.length && hidden.includes(ordered[target])) target += delta;
    if (target < 0 || target >= ordered.length) return null;
    return dropOrder(encoded, hiddenEncoded, id, ordered[target]);
}

// An independent local presentation preference. Empty means the legacy normal
// cards; a malformed value uses the normal layout but is not silently repaired.
function readDensity(encoded) {
    if (encoded === "" || encoded === "normal") return "normal";
    return encoded === "compact" ? "compact" : null;
}
function changeDensity(encoded, desired) {
    if (desired !== "normal" && desired !== "compact") return null;
    const current = readDensity(encoded);
    if (current === desired || (current === null && desired !== "normal")) return null;
    return desired === "normal" ? "" : "compact";
}

// Classify the existing countdown, not the stopwatch. No timer is created or
// mutated here; the board owner must revalidate the expected action on click.
function focusAction(state) {
    if (!state || state.showStopwatch !== false || typeof state.timerRunning !== "boolean"
        || typeof state.focusSessionStarted !== "boolean" || typeof state.timerFinished !== "boolean"
        || !Number.isInteger(state.timerMinutes) || state.timerMinutes <= 0
        || !Number.isInteger(state.remainingSeconds) || state.remainingSeconds < 0) return "";
    if (state.timerFinished) return !state.timerRunning && !state.focusSessionStarted ? "start" : "";
    if (state.timerRunning) return state.focusSessionStarted && state.remainingSeconds > 0 ? "pause" : "";
    if (state.focusSessionStarted) return state.remainingSeconds > 0 ? "resume" : "";
    return "start";
}


// Rates are measured bytes per second from the existing 2s KDE snapshot.
// A valid zero is idle; first/reset/unavailable/stale samples are absent.
function networkRates(snapshot, now) {
    if (snapshot?.networkRateValid !== true || !now || typeof now.getTime !== "function") return null;
    const sampledAt = snapshot.networkSampledAt;
    if (!Number.isSafeInteger(sampledAt) || sampledAt <= 0) return null;
    const age = now.getTime() - sampledAt;
    if (!Number.isFinite(age) || age < 0 || age > 6000) return null;
    const down = snapshot.rxBytesPerSecond, up = snapshot.txBytesPerSecond;
    return Number.isSafeInteger(down) && down >= 0 && Number.isSafeInteger(up) && up >= 0
        ? {down, up} : null;
}
