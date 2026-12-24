import QtQuick

// The one card used inside pages: a lifted, softly lit tile that brightens when it is active.
Rectangle {
    id: card
    property color accent: Window.window?.glowTone ?? "#a9b8ff"
    property bool lit: false
    property bool hovered: false
    property bool pressed: false
    property bool focused: false
    readonly property real glow: Window.window?.glow ?? 0
    property real light: lit ? 1 : pressed ? 0.75 : hovered ? 0.5 : 0
    Behavior on light { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    radius: 11
    color: "transparent"
    // White at rest, turning into the accent as the card lights up.
    function shade(opacity) {
        return Qt.rgba(1 + (accent.r - 1) * light, 1 + (accent.g - 1) * light, 1 + (accent.b - 1) * light, opacity)
    }
    gradient: Gradient {
        GradientStop { position: 0; color: card.shade(0.085 + 0.13 * card.light) }
        GradientStop { position: 1; color: card.shade(0.045 + 0.045 * card.light) }
    }
    border.color: focused ? accent : shade(0.085 + 0.33 * light)

    Halo {
        tone: card.accent
        cornerRadius: card.radius
        strength: 0.75 * card.glow * card.light
        spread: 9
    }
    Rectangle {
        x: card.radius
        y: 1
        width: card.width - 2 * x
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.35; color: Qt.rgba(1, 1, 1, 0.08 + 0.16 * card.light) }
            GradientStop { position: 1; color: "transparent" }
        }
    }
}
