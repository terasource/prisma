.pragma library

// Map existing adapter signals into honest display states. No polling, permission prompts, or OS actions.
function hostName(native, os) {
    if (!native) return 'KDE / Linux'
    if (os === 'windows') return 'Windows'
    if (os === 'osx') return 'macOS'
    return 'Qt native preview'
}
function tileState(island, available, previewOnly, hasPreview, canTile) {
    if (island) return 'unsupported'
    if (previewOnly && hasPreview) return 'preview'
    if (!canTile) return 'unsupported'
    return available === false ? 'unavailable' : 'ready'
}
function captureState(native, os, blocked, available) {
    if (blocked) return 'private'
    if (!available) return native ? 'unsupported' : 'unavailable'
    // macOS preflights capture permission only when the user requests a capture.
    return native && os === 'osx' ? 'unknown' : 'ready'
}
function noticeState(native, blocked, canListen, listening, hasFeed) {
    if (blocked) return 'private'
    if (!native) return hasFeed ? 'unknown' : 'unavailable'
    if (canListen !== true) return 'unsupported'
    return listening ? 'ready' : 'off'
}
function agentState(blocked, supported, enabled, status) {
    if (blocked) return 'private'
    if (supported !== true) return 'unsupported'
    if (enabled !== true) return 'off'
    return status === 'ready' ? 'ready' : 'unavailable'
}
