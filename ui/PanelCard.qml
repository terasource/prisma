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
    // On coloured glass: the name of its own pane, otherwise it has the colour of the page.
    property string stain: ""
    property real light: lit ? 1 : pressed ? 0.75 : hovered ? 0.5 : 0
    Behavior on light { NumberAnimation { duration: Look.time(130); easing.type: Easing.OutCubic } }

    radius: Look.corner(16)
    // Grey at rest; an active card takes a little of its own colour.
    readonly property real tinge: lit ? 0.16 : 0
    readonly property color base: Look.stained ? Look.pane(stain) : Look.slab
    color: Look.stained ? Qt.lighter(base, 1 + 0.3 * light) : Look.lined ? Qt.rgba(1, 1, 1, 0.1 * light)
        : Look.frosted ? Qt.alpha(Qt.tint("#ffffff", Qt.alpha(accent, tinge * 3)), base.a + 0.09 * light)
        : Qt.rgba(base.r + 0.05 * light + (accent.r - base.r) * tinge, base.g + 0.05 * light + (accent.g - base.g) * tinge,
                  base.b + 0.05 * light + (accent.b - base.b) * tinge, 1)
    border.width: focused ? 1.5 : Look.frosted || Look.neon ? 1 : 0
    border.color: focused ? accent : Look.edge(stain)
    Rectangle {
        visible: Look.lined && !card.focused
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 1
        color: card.lit ? card.accent : "#26ffffff"
    }
    CutCorner { visible: Look.cut && card.height > 30 }
}
