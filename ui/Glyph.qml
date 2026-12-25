import QtQuick
import "Tones.js" as Tones

// An icon the user can change: drawn as a line, in its colour, on a coloured tile, or replaced by a picture.
Item {
    id: glyph
    property var panel
    property string spot: ""
    property string name: ""
    property color ink: "#e9e7ec"
    // Set while the icon has something to say, such as a muted sound. It wins over the chosen colour.
    property color alert: "transparent"
    property bool strong: true
    property real tileScale: 1.3
    readonly property var choice: panel?.iconChoices?.[spot] ?? ({})
    readonly property string style: choice.style ?? (spot.startsWith("tab-") ? panel?.tabIconStyle : panel?.dockIconStyle) ?? "line"
    readonly property string shown: choice.symbol ?? name
    readonly property color tone: alert.a > 0 ? alert : choice.tone ?? Tones.of(shown)
    readonly property bool pictured: !!choice.picture && picture.status === Image.Ready
    readonly property bool boxed: pictured || style === "tile"
    implicitWidth: 18
    implicitHeight: 18

    Image {
        id: picture
        anchors.centerIn: parent
        width: Math.round(parent.width * glyph.tileScale); height: width
        visible: glyph.pictured
        opacity: glyph.strong ? 1 : 0.72
        sourceSize: Qt.size(96, 96)
        fillMode: Image.PreserveAspectFit
        mipmap: true
        source: glyph.choice.picture ? "image://desktop-icons/app/" + glyph.choice.picture : ""
    }
    Rectangle {
        anchors.centerIn: parent
        width: Math.round(parent.width * glyph.tileScale); height: width
        radius: width * 0.28
        visible: !glyph.pictured && glyph.style === "tile"
        opacity: glyph.strong ? 1 : 0.62
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.lighter(glyph.tone, 1.22) }
            GradientStop { position: 1; color: Qt.darker(glyph.tone, 1.14) }
        }
        SymbolIcon {
            anchors.centerIn: parent
            width: Math.round(parent.width * 0.68); height: width
            name: glyph.shown
            ink: glyph.tone.hslLightness > 0.8 ? "#141416" : "#ffffff"
        }
    }
    SymbolIcon {
        anchors.fill: parent
        visible: !glyph.boxed
        opacity: glyph.style === "color" && !glyph.strong ? 0.6 : 1
        name: glyph.shown
        ink: glyph.style === "color" || glyph.alert.a > 0 || !!glyph.choice.tone ? glyph.tone : glyph.ink
    }
}
