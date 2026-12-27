import QtQuick
import "."

// A drag belongs to the source and track that were displayed when it began.
// A source switch must not seek another player's timeline on release.
PanelSlider {
    id: seek
    required property var session
    property real millisecondsPerUnit: 1
    readonly property var media: session.media ?? ({})
    readonly property string sourceId: String(media.sourceId ?? "")
    readonly property string trackPath: String(media.trackPath ?? "")
    readonly property string identity: sourceId || trackPath ? sourceId + "\n" + trackPath
        : [media.app, media.player, media.title, media.artist].join("\n")
    readonly property bool seekReady: media.available === true && media.canSeek === true
        && Number.isFinite(media.duration) && media.duration > 0 && Number.isFinite(media.position) && media.position >= 0
    property bool captured: false
    property bool invalidated: false
    property string heldSource: ""
    property string heldTrack: ""
    property real heldScale: 1
    enabled: seekReady
    onIdentityChanged: if (captured) invalidated = true
    onPressedChanged: {
        if (pressed) {
            captured = true
            invalidated = false
            heldSource = sourceId
            heldTrack = trackPath
            heldScale = millisecondsPerUnit
        } else {
            // Base PanelSlider emits chosen on release. Retain identity until
            // all release handlers have run, independent of handler ordering.
            Qt.callLater(() => { if (!seek.pressed) { seek.captured = false; seek.invalidated = false } })
        }
    }
    onChosen: target => {
        if (!seekReady || captured && invalidated) return
        const position = target * (captured ? heldScale : millisecondsPerUnit)
        if (typeof session.seekMediaFor === "function")
            session.seekMediaFor(captured ? heldSource : sourceId, captured ? heldTrack : trackPath, position)
        else session.seekMedia(position)
    }
}
