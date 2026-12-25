import QtQuick
import QtMultimedia

// Without an audio output the film is silent, and its sound is not even decoded.
Item {
    id: film
    property string file: ""
    property bool playing: true
    onPlayingChanged: follow()
    function follow() { if (playing) player.play(); else player.pause() }
    MediaPlayer {
        id: player
        source: film.file
        loops: MediaPlayer.Infinite
        videoOutput: output
        onSourceChanged: film.follow()
    }
    VideoOutput { id: output; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectCrop }
}
