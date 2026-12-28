import QtQuick
import "."
import QtQuick.Shapes

Rectangle {
    id: surface
    property bool panelWash: false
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
        NumberAnimation { duration: Look.time(220); easing.type: Easing.OutCubic }
    }
    readonly property bool simple: material?.simple ?? false
    readonly property bool liquidMaterial: Look.liquidGlass && !simple && !Look.motionOff
    readonly property real transparency: material ? material.transparency : 0.07
    readonly property real shadowStrength: material ? material.shadow : 1
    readonly property real rimWidth: material?.rimWidth ?? 0.65
    readonly property real rimOpacity: material?.rimOpacity ?? 0.32
    readonly property color rimColor: material?.rimColor ?? "#d6d7dc"
    readonly property bool reflecting: pointer.hovered || emphasis > 0
    // Panes and rails are pure black; only the light on their edges has a colour.
    readonly property bool black: slim || deep
    readonly property color body: Look.liquidGlass || black ? Look.ground : shade

    radius: 24
    topLeftRadius: attached ? 0 : radius
    topRightRadius: topLeftRadius
    color: "transparent"
    antialiasing: true
    // Kesme: straight edges, the lower right corner cut off, and the light breaks there.
    readonly property bool chipped: Look.cut && black
    readonly property real bite: Math.min(radius, height * 0.45)
    Loader {
        anchors.fill: parent
        z: -0.5
        active: surface.chipped
        sourceComponent: Shape {
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: Qt.alpha(surface.body, surface.materialAlpha(1))
                startX: 0; startY: 0
                PathLine { x: surface.width; y: 0 }
                PathLine { x: surface.width; y: surface.height - surface.bite }
                PathLine { x: surface.width - surface.bite; y: surface.height }
                PathLine { x: 0; y: surface.height }
                PathLine { x: 0; y: 0 }
            }
            Rectangle {
                readonly property real reach: surface.bite * Math.SQRT2
                x: surface.width - surface.bite / 2 - width / 2 - 1; y: surface.height - surface.bite / 2 - height / 2 - 1
                width: reach; height: surface.bite > 14 ? 3 : 2
                rotation: -45
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Look.spectrum[0] }
                    GradientStop { position: 0.25; color: Look.spectrum[1] }
                    GradientStop { position: 0.5; color: Look.spectrum[3] }
                    GradientStop { position: 0.75; color: Look.spectrum[4] }
                    GradientStop { position: 1; color: Look.spectrum[5] }
                }
            }
        }
    }

    function materialAlpha(base) {
        // Without the blur behind it, clear glass could not be read on.
        if (Look.liquidGlass) return Look.liquidOpacity(transparency, material?.blurred ?? Look.blurred, simple)
        if (Look.frosted) return simple ? 1 : Look.blurred ? 1 - transparency : Math.max(0.9, 1 - transparency)
        if (transparency <= 0.07)
            return 1 - (1 - base) * transparency / 0.07
        // Black stays black for the first part of the way; a little see-through only made it look dirty.
        const excess = transparency - 0.07
        return Math.max(0, base - (black ? 1.72 * excess * excess : excess))
    }

    gradient: Gradient {
        GradientStop {
            position: 0
            color: Qt.alpha(surface.liquidMaterial ? Qt.tint(surface.body, "#12c8e6ff") : surface.panelWash ? Qt.tint(surface.body, Qt.alpha(Look.page === "search" ? "#ef7356" : "#8849ff", Look.light ? 0.09 : 0.15))
                           : Qt.tint(surface.body, Qt.alpha(surface.tint, surface.black ? 0 : 0.09)),
                           surface.chipped ? 0 : surface.materialAlpha(surface.black ? 1 : 0.68))
        }
        GradientStop {
            position: 0.38
            color: Qt.alpha(surface.body, surface.chipped ? 0 : surface.materialAlpha(surface.black ? 1 : 0.72))
        }
        GradientStop {
            position: 1
            color: Qt.alpha(surface.liquidMaterial ? Qt.darker(surface.body, 1.14) : surface.panelWash ? Qt.tint(surface.body, Qt.alpha("#1d579e", Look.light ? 0.08 : 0.22))
                           : Qt.darker(surface.body, Look.light ? 1.035 : 1.5), surface.chipped ? 0 : surface.materialAlpha(surface.black ? 1 : 0.88))
        }
    }

    GlassShadow {
        visible: !surface.chipped && (surface.slim || surface.deep) && strength > 0
        strength: Look.liquidGlass && Look.motionOff ? 0 : surface.shadowStrength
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

    HoverHandler { id: pointer }

    // Light from above, then the rim. Both are plain items so they always match the surface.
    Rectangle {
        anchors.fill: parent
        visible: !surface.liquidMaterial && !surface.simple && !surface.black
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
        visible: !surface.liquidMaterial && !surface.chipped && !surface.simple && surface.rimWidth > 0 && surface.rimOpacity > 0
        radius: surface.radius
        topLeftRadius: surface.topLeftRadius
        topRightRadius: surface.topLeftRadius
        color: "transparent"
        border.width: surface.rimWidth
        border.pixelAligned: false
        border.color: Qt.tint(Qt.alpha(surface.rimColor, surface.rimOpacity * 0.7),
                              Qt.alpha(surface.glowColor, Math.min(0.32, 0.12 * surface.glow * surface.aura)))
    }
    // Static optical layers, clipped by matching rounded geometry. No texture
    // sampling, timer, shader, refraction or wallpaper access is implied.
    Loader {
        anchors.fill: parent
        active: surface.liquidMaterial
        sourceComponent: Item {
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: Math.max(0, surface.radius - 1)
                topLeftRadius: surface.attached ? 0 : radius
                topRightRadius: topLeftRadius
                gradient: Gradient {
                    GradientStop { position: 0; color: "#24ebf5ff" }
                    GradientStop { position: 0.18; color: "#0aebf5ff" }
                    GradientStop { position: 0.52; color: "transparent" }
                    GradientStop { position: 0.82; color: "#08000814" }
                    GradientStop { position: 1; color: "#20000814" }
                }
            }
            Rectangle {
                anchors.fill: parent
                radius: surface.radius
                topLeftRadius: surface.topLeftRadius
                topRightRadius: surface.topLeftRadius
                color: "transparent"
                visible: surface.rimWidth > 0 && surface.rimOpacity > 0
                border.width: surface.rimWidth
                border.pixelAligned: false
                border.color: Qt.alpha(surface.rimColor, Math.min(0.65, surface.rimOpacity * 0.8))
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: Math.max(0, surface.radius - 2)
                topLeftRadius: surface.attached ? 0 : radius
                topRightRadius: topLeftRadius
                color: "transparent"
                visible: surface.rimWidth > 0 && surface.rimOpacity > 0
                border.width: Math.min(0.65, surface.rimWidth)
                border.pixelAligned: false
                border.color: Qt.alpha("#ecf7ff", Math.min(0.22, surface.rimOpacity * 0.24))
            }
            Rectangle {
                visible: surface.rimWidth > 0 && surface.rimOpacity > 0
                opacity: Math.min(1, surface.rimOpacity * 2)
                x: Math.max(2, surface.radius * 0.8)
                y: surface.attached ? surface.height - 2 : 1
                width: Math.max(0, parent.width - 2 * x)
                height: 1.5
                radius: height / 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 0.2; color: "#45b7d9ff" }
                    GradientStop { position: 0.48; color: "#a0f7fbff" }
                    GradientStop { position: 0.76; color: "#38e8f7ff" }
                    GradientStop { position: 1; color: "transparent" }
                }
            }
        }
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
        // Small bars answer the pointer; a whole page changing colour under it only looks like a stain.
        opacity: !surface.chipped && surface.reflecting && !surface.deep && surface.height < 100 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Look.time(185); easing.type: Easing.OutCubic } }
    }
}
