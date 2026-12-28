import QtQuick
import "."
import "Tones.js" as Tones

// Drawn while a track has no picture: the colour of the site it plays on, with its mark.
Rectangle {
    id: stand
    property var media: ({})
    // Use only bundled marks, or the existing system app icon for Spotify.
    // Never derive an asset path from an arbitrary media source or fetch art.
    readonly property string brand: String(media?.brand ?? "").toLowerCase()
    readonly property string app: String(media?.app ?? "").toLowerCase()
    readonly property string bundledBrand: ["youtube", "youtubemusic", "soundcloud", "twitch", "netflix"].includes(brand) ? brand : ""
    readonly property string spotifyApp: !bundledBrand && (brand === "spotify" || /(^|[.\-])spotify($|[.\-])/.test(app))
        ? "spotify" : ""
    readonly property bool hasSourceMark: sourceMark.known
    readonly property color tone: Tones.media(media?.brand, media?.app, media?.title)
    radius: Look.corner(width * 0.17)
    gradient: Gradient {
        GradientStop { position: 0; color: Qt.lighter(stand.tone, 1.25) }
        GradientStop { position: 1; color: Qt.darker(stand.tone, 2.1) }
    }
    Rectangle {
        anchors.centerIn: parent
        width: Math.round(parent.width * 0.72)
        height: width
        radius: Look.corner(width * 0.20)
        color: "#cc101012"
        visible: stand.hasSourceMark
    }
    AppBadge {
        id: sourceMark
        objectName: "coverSourceMark"
        anchors.centerIn: parent
        width: Math.round(parent.width * 0.62)
        height: width
        brand: stand.bundledBrand
        app: stand.spotifyApp
        visible: known
    }
    SymbolIcon {
        objectName: "coverFallbackNote"
        visible: !stand.hasSourceMark
        anchors.centerIn: parent
        width: Math.round(parent.width * 0.5); height: width
        name: "music"
        ink: "#ffffff"
    }
}
