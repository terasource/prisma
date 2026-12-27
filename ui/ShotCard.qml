import QtQuick
import "."
import QtQuick.Window
import "Language.js" as Language

// The new screenshot, small in the corner. It leaves by itself unless the pointer rests on it.
Window {
    id: card
    required property url file
    required property var panel
    property bool allowDiscard: false
    readonly property color accent: panel.accent
    readonly property color glowTone: panel.glowTone
    readonly property real glow: 0
    title: "Prizma"
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.Tool | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
    width: 238; height: 188
    function leave() { if (panel.motionDisabled) hide(); else leaving.start() }
    Timer { interval: 8000; running: !over.hovered && !carry.active; onTriggered: card.leave() }
    HoverHandler { id: over }
    Rectangle {
        id: sheet
        anchors.fill: parent
        radius: Look.outer(22)
        color: Look.ground
        border { width: 1; color: Look.chip }
        Component.onCompleted: if (!card.panel.motionDisabled) arriving.start()
        transform: Translate { id: shift }
        ParallelAnimation {
            id: arriving
            NumberAnimation { target: shift; property: "x"; from: 60; to: 0; duration: Look.time(320); easing.type: Easing.OutCubic }
            NumberAnimation { target: sheet; property: "opacity"; from: 0; to: 1; duration: Look.time(220) }
        }
        SequentialAnimation {
            id: leaving
            ParallelAnimation {
                NumberAnimation { target: shift; property: "x"; to: 60; duration: Look.time(180); easing.type: Easing.InCubic }
                NumberAnimation { target: sheet; property: "opacity"; to: 0; duration: Look.time(180) }
            }
            ScriptAction { script: card.hide() }
        }
        Image {
            id: picture
            objectName: "shotPicture"
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: row.top; margins: 10 }
            source: card.file
            sourceSize: Qt.size(640, 400)
            asynchronous: true
            cache: false
            fillMode: Image.PreserveAspectFit
            // Dragged out, it is the file itself.
            Drag.active: carry.active && !prizmaShots.blocked
            Drag.dragType: Drag.Automatic
            Drag.supportedActions: Qt.CopyAction
            Drag.mimeData: ({ "text/uri-list": card.file + "\r\n" })
            Drag.hotSpot: Qt.point(20, 20)
            DragHandler { id: carry; target: null }
            TapHandler { onTapped: { if (prizmaShots.edit(card.file)) card.hide() } }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }
        Row {
            id: row
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
            spacing: Look.unit
            PanelButton { objectName: "shotEdit"; height: 30; width: 92; text: Language.text("Düzenle"); selected: true; onClicked: { if (prizmaShots.edit(card.file)) card.hide() } }
            PanelButton { objectName: "shotCopy"; height: 30; width: 38; iconOnly: true; symbol: "clipboard"; iconSize: 15; text: Language.text("Kopyala"); tipEnabled: false; onClicked: { if (!prizmaShots.copy(card.file)) return; card.panel.flash("clipboard", Language.text("Panoya alındı"), -1, "#a5edc5", 1600); card.leave() } }
            PanelButton { objectName: "shotTrash"; visible: card.allowDiscard; height: 30; width: 38; iconOnly: true; symbol: "trash"; iconSize: 15; text: Language.text("Çöpe at"); tipEnabled: false; onClicked: { if (prizmaShots.discard(card.file)) card.leave() } }
            PanelButton { height: 30; width: 38; iconOnly: true; symbol: "close"; iconSize: 15; text: Language.text("Kapat"); tipEnabled: false; onClicked: card.leave() }
        }
    }
}
