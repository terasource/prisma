import QtQuick

// Common optional-widget surface. Content and activated state belong to the widget.
PanelWidgetSurface {
    id: widget
    required property var placement
    required property real railHeight
    required property real railRadius

    height: railHeight
    radius: railRadius
    shade: placement?.side === "right" ? panel.rightGlass : panel.leftGlass
    x: placement?.x ?? 0
    anchors.verticalCenter: parent.verticalCenter
    visible: !!placement && panel.wings > 0
    opacity: panel.wings
    transform: Translate { y: -40 * (1 - widget.panel.wings) }

    onVisibleChanged: Qt.callLater(panel.refreshRegions)
    onXChanged: if (visible) Qt.callLater(panel.refreshRegions)
}
