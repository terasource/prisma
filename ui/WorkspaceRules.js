// Rules only describe intents. The UI owns opt-in state and any actual effects.
const workspaceRules = [
    function attachedAdditionalMonitor(event, state) {
        if (!state.suggestOnSecondMonitor
                || event.next <= 1 || event.next <= event.previous)
            return null
        const profile = state.chosenProfileId
            ? (state.profiles ?? []).find(row => row.id === state.chosenProfileId)
            : state.profile
        if (!profile?.id)
            return null
        return { rule: "additional-monitor", profileId: profile.id, name: profile.name }
    },
    function returnedToOneMonitor(event, state) {
        if (event.previous <= 1 || event.next !== 1
                || !state.adaptOnDisconnect || !state.activeProfileId)
            return null
        // The caller must verify the exact profile is still active before applying.
        return { rule: "single-monitor-adapt", profileId: state.activeProfileId }
    }
]

function evaluate(event, state) {
    if (state.presentationMode || event.type !== "outputs-changed"
            || !Number.isInteger(event.previous) || !Number.isInteger(event.next)
            || event.previous < 1 || event.next < 1)
        return null
    for (const rule of workspaceRules) {
        const suggestion = rule(event, state)
        if (suggestion)
            return suggestion
    }
    return null
}

// Contextual rules only evaluate observations and describe proposals. The UI
// owns review and user confirmation; no action or launch callback is accepted.
const contextIntents = [
    { rule: "low-battery", mode: "battery", icon: "battery", title: "Pil düşük", detail: "Pil kullanımını ve mevcut güç seçeneklerini incele." },
    { rule: "known-game", mode: "appearance", icon: "gamepad", title: "Oyun algılandı", detail: "Oyunda hafif görünümü gözden geçir." },
    { rule: "focus-quiet", mode: "focus", icon: "timer", title: "Odak oturumu sürüyor", detail: "İstersen sessiz odak seçeneklerini incele." },
    { rule: "late-light", mode: "appearance", icon: "night", title: "Geç saat · Açık tema", detail: "Sade koyu temayı karşılaştır." }
]

function contextIntent(rule) {
    return contextIntents.find(intent => intent.rule === rule) ?? null
}

// The late-hours action has one fixed target. Sade is the
// existing built-in dark, neutral theme in the local calmer vocabulary. No
// theme supplied by the caller can become a contextual target.
const lateAppearance = { rule: "late-light", id: "sade", intent: "Daha sakin" }
function contextAppearanceIntent(rule, observations, blocked) {
    return blocked === false && rule === lateAppearance.rule && observations?.[rule] === true
        ? { id: lateAppearance.id, intent: lateAppearance.intent } : null
}
function contextAppearanceAllowed(plan, observations, blocked, applied) {
    return blocked === false && !!plan && plan.kind === "theme" && plan.external === false
        && plan.contextRule === lateAppearance.rule && plan.candidate?.id === lateAppearance.id
        && plan.intent === lateAppearance.intent && plan.applied === applied
        && plan.contextInvalidated !== true
        && (applied === true || contextAppearanceIntent(plan.contextRule, observations, blocked) !== null)
}

// This second local action has no theme, device, scheduler, or GPU target.
// It can only enable the existing per-game appearance preference while the
// authoritative automatic detector reports the same positive episode id.
const knownGameAppearance = { rule: "known-game", intent: "Oyunda hafif görünüm" }
function validGameEpisode(value) { return Number.isSafeInteger(value) && value > 0 }
function contextGameAppearanceIntent(rule, observations, blocked, state) {
    if (blocked !== false || rule !== knownGameAppearance.rule || observations?.[rule] !== true
            || !validGameEpisode(state?.episode) || state.enabled !== false || state.lowEffects !== false) return null
    return { kind: "game-light", contextRule: knownGameAppearance.rule, intent: knownGameAppearance.intent,
        gameEpisode: state.episode, beforeEnabled: false, afterEnabled: true, external: false, applied: false }
}
function contextGameAppearanceAllowed(plan, observations, blocked, state, applied) {
    return blocked === false && !!plan && plan.kind === "game-light" && plan.external === false
        && plan.contextRule === knownGameAppearance.rule && plan.intent === knownGameAppearance.intent
        && validGameEpisode(plan.gameEpisode) && plan.beforeEnabled === false && plan.afterEnabled === true
        && (applied === true || applied === false) && plan.applied === applied && plan.contextInvalidated !== true
        && state?.lowEffects === false && state.enabled === applied
        && (applied === true || (state.episode === plan.gameEpisode
            && contextGameAppearanceIntent(plan.contextRule, observations, blocked, state) !== null))
}

// Quiet focus is a local preference, independent of OS DND and the existing
// per-event settings and completion quiet-hour schedule. A review needs one
// exact active countdown deadline or stopwatch start, never both or a guess.
const focusQuietAppearance = { rule: "focus-quiet", intent: "Sessiz odak" }
function focusSessionIdentity(state) {
    const deadline = state?.deadline, started = state?.watchStarted, now = state?.now
    if (!Number.isSafeInteger(deadline) || !Number.isSafeInteger(started) || !Number.isSafeInteger(now) || now <= 0)
        return null
    if (deadline > now && started === 0) return { kind: "countdown", id: deadline }
    if (deadline === 0 && started > 0 && started <= now) return { kind: "stopwatch", id: started }
    return null
}
function contextFocusQuietIntent(rule, observations, blocked, state) {
    if (blocked !== false || rule !== focusQuietAppearance.rule || observations?.[rule] !== true
            || state?.enabled !== false || typeof state.approvals !== "boolean") return null
    const session = focusSessionIdentity(state)
    if (!session) return null
    return { kind: "focus-quiet", contextRule: focusQuietAppearance.rule, intent: focusQuietAppearance.intent,
        sessionKind: session.kind, sessionId: session.id, beforeEnabled: false, afterEnabled: true,
        approvals: state.approvals, external: false, applied: false }
}
function contextFocusQuietAllowed(plan, observations, blocked, state, applied) {
    if (blocked !== false || !plan || plan.kind !== "focus-quiet" || plan.external !== false
            || plan.contextRule !== focusQuietAppearance.rule || plan.intent !== focusQuietAppearance.intent
            || !["countdown", "stopwatch"].includes(plan.sessionKind) || !Number.isSafeInteger(plan.sessionId) || plan.sessionId <= 0
            || plan.beforeEnabled !== false || plan.afterEnabled !== true || typeof plan.approvals !== "boolean"
            || (applied !== true && applied !== false) || plan.applied !== applied || plan.contextInvalidated === true
            || state?.enabled !== applied) return false
    // The preference persists between sessions. Undo restores that toggle,
    // not a timer or the approval-filter preference.
    if (applied) return true
    const current = contextFocusQuietIntent(plan.contextRule, observations, blocked, state)
    return !!current && current.sessionKind === plan.sessionKind && current.sessionId === plan.sessionId
        && current.approvals === plan.approvals
}

function contextObservations(state, latched = []) {
    // null = unavailable/ambiguous, false = positively inactive (or opted out).
    // Unknown does not rearm an already offered suggestion.
    const battery = () => {
        const value = state.batteryPercent
        if (state.batteryEnabled !== true) return false
        if (!Number.isFinite(value) || value < 0 || value > 100 ||
            !["discharging","charging","plugged","full"].includes(state.batteryState)) return null
        return state.batteryState === "discharging" && value <= (latched.includes("low-battery") ? 25 : 20)
    }
    const game = () => {
        if (state.gameEnabled !== true) return false
        if (typeof state.knownGame !== "boolean" || typeof state.gameLightEffects !== "boolean") return null
        return state.knownGame && !state.gameLightEffects && state.lowEffects !== true
    }
    const focus = () => {
        if (state.focusEnabled !== true) return false
        if (typeof state.focusRunning !== "boolean" || typeof state.focusQuietEnabled !== "boolean") return null
        return state.focusRunning && !state.focusQuietEnabled
    }
    const late = () => {
        if (state.lateEnabled !== true) return false
        if (typeof state.lightTheme !== "boolean" || !Number.isInteger(state.localHour) ||
            state.localHour < 0 || state.localHour >= 24) return null
        return state.lightTheme && (state.localHour >= 22 || state.localHour < 6)
    }
    return { "low-battery": battery(), "known-game": game(), "focus-quiet": focus(), "late-light": late() }
}

function contextSettle(previous, observations) {
    const ids = contextIntents.map(intent => intent.rule)
    const suppressed = (previous.suppressed ?? []).filter(id => ids.includes(id) && observations[id] !== false)
    const latched = ids.filter(id => observations[id] === true ||
        observations[id] == null && (previous.latched ?? []).includes(id))
    const active = ids.find(id => observations[id] === true && !suppressed.includes(id)) ?? ""
    // A preempted or unavailable already displayed offer must not repeatedly
    // return during the same episode. Confirmed false is the only reset.
    if (previous.active && previous.active !== active && observations[previous.active] !== false
            && ids.includes(previous.active) && !suppressed.includes(previous.active))
        suppressed.push(previous.active)
    return { active, suppressed, latched }
}

function contextDismiss(previous, rule) {
    if (!contextIntent(rule) || previous.active !== rule) return previous
    return { active: "", latched: previous.latched ?? [],
        suppressed: Array.from(new Set([...(previous.suppressed ?? []), rule])) }
}

function contextBlock(previous) {
    return previous.active ? contextDismiss(previous, previous.active) : previous
}
