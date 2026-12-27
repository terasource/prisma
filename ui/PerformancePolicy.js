.pragma library

function lightEffects(safe, manual, gaming, gameLight) {
    return safe || manual || (gaming && gameLight)
}

function replayWanted(mode, gaming, available, presentation, mirror) {
    return !mirror && !presentation && available && (mode === 'always' || mode === 'games' && gaming)
}

function defaultReplayMode() { return 'off' }
