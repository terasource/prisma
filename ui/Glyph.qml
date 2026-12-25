import QtQuick
import "Tones.js" as Tones
import "Packs.js" as Packs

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
    // Set by the pack chooser, which shows every pack at once.
    property string worn: ""
    readonly property string style: worn || choice.style || (spot.startsWith("tab-") ? panel?.tabIconStyle : panel?.dockIconStyle) || "line"
    readonly property string shown: choice.symbol ?? name
    readonly property color tone: alert.a > 0 ? alert : choice.tone ?? Tones.of(shown)
    // The user's picture first, then the pack's own.
    readonly property string file: !worn && choice.picture ? choice.picture
        : Packs.outside(style) && !choice.symbol && !choice.tone ? panel?.packIcon(style, Packs.known(shown)) ?? "" : ""
    readonly property bool pictured: file !== "" && picture.status === Image.Ready
    // A pack without this icon leaves it to the plain tile.
    readonly property var look: Packs.look(Packs.outside(style) ? "tile" : style, tone)
    implicitWidth: 18
    implicitHeight: 18

    Image {
        id: picture
        anchors.centerIn: parent
        width: Math.round(parent.width * glyph.tileScale * 1.06); height: width
        visible: glyph.pictured
        opacity: glyph.strong ? 1 : 0.72
        sourceSize: Qt.size(96, 96)
        fillMode: Image.PreserveAspectFit
        mipmap: true
        source: glyph.file ? "image://desktop-icons/app/" + glyph.file : ""
    }
    Item {
        id: tile
        anchors.centerIn: parent
        width: Math.round(parent.width * glyph.tileScale * (glyph.look?.scale ?? 1.3) / 1.3); height: width
        visible: !glyph.pictured && !!glyph.look
        opacity: glyph.strong ? 1 : 0.62
        Rectangle { x: parent.width * 0.09; y: x; width: parent.width; height: width; visible: glyph.look?.shadow !== "transparent"; color: glyph.look?.shadow ?? "transparent" }
        Rectangle {
            anchors.fill: parent
            radius: width * (glyph.look?.radius ?? 0)
            border { width: glyph.look?.line ?? 0; color: glyph.look?.border ?? "transparent" }
            gradient: Gradient {
                GradientStop { position: 0; color: glyph.look?.top ?? "transparent" }
                GradientStop { position: 1; color: glyph.look?.bottom ?? "transparent" }
            }
        }
        SymbolIcon {
            anchors.centerIn: parent
            width: Math.round(parent.width * (glyph.look?.glyph ?? 0.68)); height: width
            name: glyph.shown
            weight: glyph.look?.weight ?? 1.75
            ink: glyph.look?.ink ?? "#ffffff"
        }
    }
    SymbolIcon {
        anchors.fill: parent
        readonly property bool coloured: glyph.style === "color" || glyph.style === "bold"
        visible: !glyph.pictured && !glyph.look
        opacity: coloured && !glyph.strong ? 0.6 : 1
        name: glyph.shown
        weight: glyph.style === "bold" ? 2.9 : 1.75
        ink: coloured || glyph.alert.a > 0 || !!glyph.choice.tone ? glyph.tone : glyph.ink
    }
}
