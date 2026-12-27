import QtQuick
import "."
import "WorkspaceRules.js" as Rules

// A single primary-panel advisory slot. The only timer is a one-shot
// debounce on condition changes; no polling or new data sources.
Item {
    id: engine
    visible: false
    width: 0
    height: 0
    required property var panel
    readonly property bool blocked: panel.mirror === true || panel.safeMode === true
        || panel.presentationMode === true || panel.tools?.presentationMode === true
        || panel.tools?.clipboardPrivate === true
    property var episode: ({ active:"", suppressed:[], latched:[] })
    readonly property var observations: !blocked ? Rules.contextObservations({
        batteryEnabled: panel.suggestContextBattery, batteryPercent: panel.batteryPercent,
        batteryState: panel.metrics?.batteryState,
        focusEnabled: panel.suggestContextFocus,
        focusRunning: typeof panel.timerRunning === "boolean" ? panel.timerRunning || panel.watchStarted > 0 : null,
        focusQuietEnabled: panel.focusQuietEnabled,
        gameEnabled: panel.suggestContextGame,
        knownGame: typeof panel.game?.active === "boolean" && typeof panel.game?.manual === "boolean" &&
            typeof panel.game?.automatic === "boolean" ? panel.game.active && !panel.game.manual && panel.game.automatic : null,
        gameLightEffects: panel.gameLightEffects, lowEffects: panel.lowEffects,
        lateEnabled: panel.suggestContextLate,
        lightTheme: Look.light,
        localHour: typeof panel.clock?.getHours === "function" ? panel.clock.getHours() : null
    }, episode.latched) : ({})
    readonly property string stamp: blocked ? "" : JSON.stringify(observations)
    // Immediate invalidation on any false/unavailable observation or privacy
    // change, before debounce settles other candidates.
    readonly property var proposal: !blocked && observations[episode.active] === true ? Rules.contextIntent(episode.active) : null
    signal reviewRequested(string mode)

    function consume(rule, review) {
        if (blocked || !proposal || proposal.rule !== rule || observations[rule] !== true) return false
        const intent = proposal
        episode = Rules.contextDismiss(episode, rule)
        if (review) reviewRequested(intent.mode)
        return true
    }
    onStampChanged: {
        if (blocked) {
            settle.stop()
            episode = Rules.contextBlock(episode)
        } else settle.restart()
    }
    onBlockedChanged: {
        if (blocked) {
            settle.stop()
            episode = Rules.contextBlock(episode)
        } else settle.restart()
    }
    Component.onCompleted: if (!blocked) settle.restart()
    Timer {
        id: settle
        interval: 1200
        repeat: false
        onTriggered: if (!engine.blocked) engine.episode = Rules.contextSettle(engine.episode, engine.observations)
    }
}
