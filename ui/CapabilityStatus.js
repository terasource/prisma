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
function remoteCatalogState(state, privateMode, safeMode) {
    if (typeof state !== 'string') return 'unsupported'
    if (privateMode) return 'private'
    if (safeMode || state === 'disabled') return 'off'
    if (state === 'idle') return 'unknown'
    if (state === 'checking') return 'checking'
    return state === 'ready' ? 'ready' : 'unavailable'
}
function localCalendarState(supported, privateMode, safeMode) {
    if (supported !== true) return 'unsupported'
    if (privateMode) return 'private'
    return safeMode ? 'off' : 'local'
}
function widgetPackState(supported, blocked, privateMode, validStore) {
    if (supported !== true) return 'unsupported'
    if (privateMode) return 'private'
    if (blocked !== false) return 'off'
    return validStore === true ? 'local' : 'unavailable'
}
function dockProfileState(island, supported, privateMode, safeMode, validStore, targetCount, nativePreview) {
    if (island || supported !== true) return 'unsupported'
    if (privateMode) return 'private'
    if (safeMode) return 'off'
    if (validStore !== true || !Number.isInteger(targetCount) || targetCount < 1) return 'unavailable'
    return nativePreview ? 'preview' : 'local'
}
