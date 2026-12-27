import QtQuick
import org.kde.plasma.plasmoid

// A moving picture for the desktop, and with a clock for the lock screen. Prizma stops it while nobody can see it.
WallpaperItem {
    id: root
    readonly property bool playing: configuration.Playing !== false
    readonly property bool lockFace: configuration.LockFace === true

    Rectangle { anchors.fill: parent; color: "#05060a" }
    Loader {
        anchors.fill: parent
        source: root.configuration.Scene === "video" ? "Film.qml" : "Scene.qml"
        onLoaded: {
            item.playing = Qt.binding(() => root.playing)
            if (root.configuration.Scene === "video") item.file = Qt.binding(() => root.configuration.Video)
            else item.scene = Qt.binding(() => root.configuration.Scene || "aurora")
        }
    }
    AmbientTint {
        anchors.fill: parent
        tintEnabled: root.configuration.AmbientTint === true
        playing: root.playing
        surfaceVisible: root.visible
    }
    WeatherOverlay {
        anchors.fill: parent
        effect: root.lockFace ? "off" : (root.configuration.AmbientEffect || "off")
        expiresAt: Number(root.configuration.AmbientEffectUntil || "0")
        playing: root.playing
        surfaceVisible: root.visible
    }
    // Its own loader, so that a missing part of the clock can never take the picture with it.
    Loader {
        anchors.fill: parent
        active: root.lockFace
        source: "LockFace.qml"
        onLoaded: { item.weather = root.configuration.Weather; item.english = root.configuration.English === true }
    }
}
