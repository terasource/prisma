.pragma library

// Local wall-clock phases, not astronomical sunrise/sunset or weather.
function phaseAt(now) {
    if (!now || !Number.isFinite(now.getTime())) return {phase: "neutral", color: "#000000", opacity: 0}
    const hour = now.getHours()
    if (hour < 5 || hour >= 20) return {phase: "night", color: "#101b3b", opacity: 0.20}
    if (hour < 8) return {phase: "dawn", color: "#eab078", opacity: 0.10}
    if (hour < 17) return {phase: "day", color: "#cddff5", opacity: 0.035}
    return {phase: "dusk", color: "#b86b49", opacity: 0.13}
}

function shouldTick(enabled, playing, visible) {
    return enabled === true && playing === true && visible === true
}

// One shot at the next phase, checked at most hourly so a manual clock or
// timezone change cannot leave a stale tint for an entire day. No frame timer.
function delayUntilUpdate(now) {
    const minute = 60000, hour = 3600000
    if (!now || !Number.isFinite(now.getTime())) return hour
    const localHour = now.getHours()
    const boundary = [5, 8, 17, 20].find(value => value > localHour)
    const next = new Date(now.getTime())
    if (boundary === undefined) {
        next.setDate(next.getDate() + 1)
        next.setHours(5, 0, 0, 0)
    } else {
        next.setHours(boundary, 0, 0, 0)
    }
    return Math.max(minute, Math.min(hour, next.getTime() - now.getTime()))
}
