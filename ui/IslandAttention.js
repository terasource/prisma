.pragma library

// One narrow priority rule: a completed local focus timer must get a chance
// to be reviewed, without covering an approval, urgent/safety notice or direct
// device feedback. Other island routes and status sources keep their ordering.
const reviewLifetimeMs = 30000
const visibleMs = 4000
function protectedFlash(flash) {
    return !!flash && (flash.urgent === true || flash.critical === true
        || (typeof flash.value === "number" && flash.value >= 0)
        || ["systemMic", "dictation", "system", "metrics"].includes(flash.target))
}
function timerHeader(state) {
    return !!state.finished && !state.expanded && !state.approvalId && !state.voiceFeedback
        && !["approval", "question"].includes(state.phase) && !protectedFlash(state.flash)
}
// The notification itself is emitted exactly once by the timer completion
// branch. This function only decides the lifetime of the local review card.
function advanceReview(state) {
    if (!(state.expiry > 0)) return 0
    if (state.deadline > 0 && state.now >= state.deadline) return 0
    if (state.blocked && state.deadline > state.now)
        return Math.min(state.deadline, Math.max(state.expiry, state.now + visibleMs))
    return state.expiry > state.now ? state.expiry : 0
}
