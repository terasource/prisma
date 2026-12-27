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

// Only this rule can propose an actionable appearance review. Sade is the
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
