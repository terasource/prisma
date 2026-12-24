import QtQuick

GlassSurface {
    id: widget
    required property var panel

    material: panel.glassMaterial
    tint: panel.accent
    shade: panel.glass
    slim: true
}
