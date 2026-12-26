import QtQuick
import "."
import "Tones.js" as Tones

// Drawn while a track has no picture: the colour of the site it plays on, with its mark.
Rectangle {
    id: stand
    property var media: ({})
    readonly property color tone: Tones.media(media?.brand, media?.app, media?.title)
    radius: Look.corner(width * 0.17)
    gradient: Gradient {
        GradientStop { position: 0; color: Qt.lighter(stand.tone, 1.25) }
        GradientStop { position: 1; color: Qt.darker(stand.tone, 2.1) }
    }
    SymbolIcon {
        anchors.centerIn: parent
        width: Math.round(parent.width * 0.5); height: width
        name: "music"
        ink: "#ffffff"
    }
}
