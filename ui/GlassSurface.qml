import QtQuick
import QtQuick.Shapes

Rectangle {
    id: surface
    property color tint: "#c9c5ff"
    property color shade: "#202637"
    property bool luminous: false
    property bool deep: false
    property bool slim: false
    property bool polished: false
    property real emphasis: 0
    // Attached to the top edge of the screen, like a notch.
    property bool attached: false
    property var material: null
    // Light given off by the surface, on top of its resting level.
    property real glowBoost: 0
    property color glowColor: material?.glowTone ?? tint
    readonly property real glow: simple ? 0 : material?.glow ?? 0
    property real aura: (deep ? 0.62 : polished ? 0.5 : 0.2) + (reflecting && !deep ? 0.55 : 0) + glowBoost
    Behavior on aura {
        enabled: surface.glowBoost === 0
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
    }
    readonly property bool simple: material?.simple ?? false
    readonly property real transparency: material ? material.transparency : 0.07
    readonly property real shadowStrength: material ? material.shadow : 1
    readonly property real rimWidth: material?.rimWidth ?? 0.65
    readonly property real rimOpacity: material?.rimOpacity ?? 0.32
    readonly property color rimColor: material?.rimColor ?? "#d6d7dc"
    readonly property bool reflecting: pointer.hovered || emphasis > 0
    readonly property color body: slim ? Qt.tint(polished ? "#040405" : "#070708", Qt.alpha(shade, 0.105))
        : Qt.darker(shade, deep ? 1.55 : 1)

    radius: 24
    topLeftRadius: attached ? 0 : radius
    topRightRadius: topLeftRadius
    color: "transparent"
    antialiasing: true

    function materialAlpha(base) {
        if (transparency <= 0.07)
            return 1 - (1 - base) * transparency / 0.07
        return Math.max(0, base - (transparency - 0.07))
    }

    gradient: Gradient {
        GradientStop {
            position: 0
            color: Qt.alpha(Qt.tint(surface.body, Qt.alpha(surface.tint, surface.slim ? 0.012 : 0.09)),
                           surface.materialAlpha(surface.deep || surface.slim ? 0.94 : 0.68))
        }
        GradientStop {
            position: 0.38
            color: Qt.alpha(surface.body, surface.materialAlpha(surface.slim ? 0.97 : surface.deep ? 0.95 : 0.72))
        }
        GradientStop {
            position: 1
            color: Qt.alpha(Qt.darker(surface.body, 1.5), surface.materialAlpha(surface.deep || surface.slim ? 0.97 : 0.88))
        }
    }

    GlassShadow {
        visible: (surface.slim || surface.deep) && strength > 0
        strength: surface.shadowStrength
        cornerRadius: surface.radius
        attached: surface.attached
        floating: surface.deep || surface.polished
    }

    readonly property alias pointed: pointer.hovered
    Halo {
        visible: (surface.slim || surface.deep) && strength > 0.01
        tone: surface.glowColor
        cornerRadius: surface.radius
        attached: surface.attached
        strength: surface.glow * surface.aura
        spread: surface.deep ? 30 : surface.polished ? 24 : 12
        layers: surface.deep ? 15 : surface.polished ? 12 : 7
    }

    // Coloured light falling into larger panes from their upper corners.
    Loader {
        anchors.fill: parent
        active: surface.glow > 0 && (surface.deep || surface.polished) && surface.width > 40
        sourceComponent: Shape {
            preferredRendererType: Shape.CurveRenderer
            component Light: ShapePath {
                id: light
                required property real focus
                required property color tone
                required property real reach
                strokeWidth: -1
                fillGradient: RadialGradient {
                    centerX: surface.width * light.focus
                    centerY: -light.reach * 0.22
                    focalX: centerX
                    focalY: centerY
                    centerRadius: Math.max(1, light.reach)
                    GradientStop { position: 0; color: light.tone }
                    GradientStop { position: 0.45; color: Qt.alpha(light.tone, light.tone.a * 0.38) }
                    GradientStop { position: 1; color: Qt.alpha(light.tone, 0) }
                }
                PathRectangle {
                    width: surface.width
                    height: surface.height
                    radius: Math.min(surface.radius, surface.width / 2, surface.height / 2)
                    topLeftRadius: surface.attached ? 0 : radius
                    topRightRadius: topLeftRadius
                }
            }
            Light {
                focus: 0.18
                reach: Math.min(300, surface.width * 0.62)
                tone: Qt.alpha(surface.glowColor, Math.min(0.42, 0.2 * surface.glow))
            }
            Light {
                focus: 0.86
                reach: Math.min(240, surface.width * 0.48)
                // A neighbouring hue keeps the light from looking like a flat tint.
                tone: Qt.hsla((Math.max(0, surface.glowColor.hslHue) + 0.92) % 1, 0.62, 0.62, Math.min(0.34, 0.12 * surface.glow))
            }
        }
    }

    HoverHandler { id: pointer }

    // Light from above, then the rim. Both are plain items so they always match the surface.
    Rectangle {
        anchors.fill: parent
        visible: !surface.simple
        radius: surface.radius
        topLeftRadius: surface.topLeftRadius
        topRightRadius: surface.topLeftRadius
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(Qt.tint("#f9f6ff", Qt.alpha(surface.tint, 0.28)), surface.simple ? 0 : 0.075 * (surface.luminous ? 1 : 0.8)) }
            GradientStop { position: 0.45; color: Qt.alpha(surface.tint, 0.012) }
            GradientStop { position: 1; color: Qt.alpha(surface.tint, 0) }
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: !surface.simple && surface.rimWidth > 0 && surface.rimOpacity > 0
        radius: surface.radius
        topLeftRadius: surface.topLeftRadius
        topRightRadius: surface.topLeftRadius
        color: "transparent"
        border.width: surface.rimWidth
        border.pixelAligned: false
        border.color: Qt.tint(Qt.alpha(surface.rimColor, surface.rimOpacity * 0.7),
                              Qt.alpha(surface.glowColor, Math.min(0.32, 0.12 * surface.glow * surface.aura)))
    }
    // A bright hairline where the light catches the edge: the top, or the bottom of an attached notch.
    Rectangle {
        visible: !surface.simple && surface.glow > 0
        x: surface.radius + 2
        y: surface.attached ? surface.height - 1.5 : 0.5
        width: Math.max(0, surface.width - 2 * x)
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.3; color: Qt.alpha(Qt.lighter(surface.glowColor, 1.25), Math.min(0.9, 0.55 * surface.glow)) }
            GradientStop { position: 0.7; color: Qt.alpha(surface.glowColor, Math.min(0.5, 0.26 * surface.glow)) }
            GradientStop { position: 1; color: "transparent" }
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: Math.max(0, surface.radius - 2)
        topLeftRadius: surface.attached ? 0 : radius
        topRightRadius: topLeftRadius
        color: Qt.alpha(surface.tint, surface.slim ? 0.035 : 0.065)
        opacity: surface.reflecting ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 185; easing.type: Easing.OutCubic } }
    }
}
