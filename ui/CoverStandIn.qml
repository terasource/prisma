import QtQuick
import "."
import "Tones.js" as Tones

// A subdued single tile while artwork is unavailable. Actual cover art takes precedence.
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
        GradientStop { position: 0; color: Qt.hsla(stand.tone.hslHue, 0.20, 0.22, 1) }
        GradientStop { position: 1; color: Qt.hsla(stand.tone.hslHue, 0.16, 0.13, 1) }
    }
    AppBadge {
        id: sourceMark
        objectName: "coverSourceMark"
        anchors.centerIn: parent
        width: Math.round(parent.width * 0.48)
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
