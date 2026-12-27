import QtQuick
import "."
import QtQuick.Controls

// A label beside its button, never over it: a popup under the pointer would swallow the next click.
ToolTip {
    id: tip
    property bool floating: false
    property real sceneTop: 0
    readonly property bool below: !floating && sceneTop < implicitHeight + 14

    Component.onCompleted: if (floating && typeof tip.popupType !== "undefined") tip.popupType = Popup.Window
    onAboutToShow: sceneTop = parent.mapToItem(null, 0, 0).y
    x: Math.round((parent.width - implicitWidth) / 2)
    y: below ? parent.height + 7 : -implicitHeight - (floating ? 10 : 7)
    delay: 450
    padding: 0
    margins: floating ? -1 : 6
    enter: null
    exit: null
    contentItem: Text {
        leftPadding: Look.gap
        rightPadding: Look.gap
        topPadding: Look.unit
        bottomPadding: Look.unit
        width: Math.min(implicitWidth, 280)
        text: tip.text
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: (Look.light ? Look.ink : "#f2f0ee")
        font { family: Look.family; pixelSize: Look.captionSize }
    }
    background: Rectangle {
        function popupPlace() { return tip.parent.mapToItem(null, (tip.parent.width - tip.implicitWidth) / 2, -tip.implicitHeight - 10) }
        radius: Look.smallRadius
        color: Look.ground
        border.color: Look.hairline
    }
    implicitWidth: Math.min(280, contentItem.implicitWidth)
}
