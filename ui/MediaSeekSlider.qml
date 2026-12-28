import QtQuick
import "."

// A drag belongs to the source and track that were displayed when it began.
// A source switch must not seek another player's timeline on release.
PanelSlider {
    id: seek
    required property var session
    property real millisecondsPerUnit: 1
    property bool interactionAllowed: true
    readonly property var media: session.media ?? ({})
    readonly property string sourceId: String(media.sourceId ?? "")
    readonly property string trackPath: String(media.trackPath ?? "")
    readonly property string identity: sourceId || trackPath ? sourceId + "\n" + trackPath
        : [media.app, media.player, media.title, media.artist].join("\n")
    waveformIdentity: trackPath ? identity : JSON.stringify([identity, media.title, media.artist])
    readonly property var timelineDuration: media.duration
    readonly property bool seekReady: interactionAllowed && media.available === true && media.canSeek === true
        && Number.isFinite(timelineDuration) && timelineDuration > 0 && Number.isFinite(media.position) && media.position >= 0
        && Number.isFinite(millisecondsPerUnit) && millisecondsPerUnit > 0
    property bool captured: false
    property bool invalidated: false
    property string heldSource: ""
    property string heldTrack: ""
    property real heldScale: 1
    property real heldDuration: 0
    enabled: seekReady
    function invalidateGesture() { if (captured) invalidated = true }
    onIdentityChanged: invalidateGesture()
    // An unchanged source/track can publish a corrected duration. Its
    // slider range (or a normalized dashboard scale) is no longer the one
    // under the pointer at press time. Regular position updates are fine.
    onTimelineDurationChanged: invalidateGesture()
    onMillisecondsPerUnitChanged: invalidateGesture()
    onSeekReadyChanged: if (!seekReady) invalidateGesture()
    onVisibleChanged: if (!visible) invalidateGesture()
    onEnabledChanged: if (!enabled) invalidateGesture()
    onPressedChanged: {
        if (pressed) {
            captured = true
            invalidated = false
            heldSource = sourceId
            heldTrack = trackPath
            heldScale = millisecondsPerUnit
            heldDuration = timelineDuration
        } else {
            // Base PanelSlider emits chosen on release. Retain identity until
            // all release handlers have run, independent of handler ordering.
            Qt.callLater(() => { if (!seek.pressed) { seek.captured = false; seek.invalidated = false } })
        }
    }
    onChosen: target => {
        if (!seekReady || !visible || !enabled || captured && (invalidated || heldSource !== sourceId
                || heldTrack !== trackPath || heldDuration !== timelineDuration || heldScale !== millisecondsPerUnit)) return
        const position = target * (captured ? heldScale : millisecondsPerUnit)
        if (!Number.isFinite(position) || position < 0) return
        if (typeof session.seekMediaFor === "function")
            session.seekMediaFor(captured ? heldSource : sourceId, captured ? heldTrack : trackPath, position)
        else session.seekMedia(position)
    }
}
