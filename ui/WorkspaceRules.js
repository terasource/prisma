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
