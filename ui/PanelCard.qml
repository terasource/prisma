import QtQuick
import "."

// The one card used inside pages: a flat, quiet tile on the black island that lifts a little when it is active.
Rectangle {
    id: card
    property color accent: Window.window?.accent ?? "#f2f1ec"
    property bool lit: false
    property bool hovered: false
    property bool pressed: false
    property bool focused: false
    property real light: lit ? 1 : pressed ? 0.75 : hovered ? 0.5 : 0
    Behavior on light { NumberAnimation { duration: Look.time(130); easing.type: Easing.OutCubic } }

    radius: 16
    // Grey at rest; an active card takes a little of its own colour.
    readonly property real tinge: lit ? 0.16 : 0
    color: Qt.rgba(0.112 + 0.05 * light + (accent.r - 0.112) * tinge, 0.112 + 0.05 * light + (accent.g - 0.112) * tinge,
                   0.12 + 0.05 * light + (accent.b - 0.12) * tinge, 1)
    border.width: focused ? 1.5 : 0
    border.color: accent
}
