pragma ComponentBehavior: Bound
import QtQuick
import "Language.js" as Language

// The band at the top of an open island: plain icons, the open one white with a dot below it.
Item {
    id: nav
    required property var panel
    readonly property bool tight: width < 420
    // The empty part of the band is the island's handle, as its header is while it is closed.
    MouseArea { anchors.fill: parent; onClicked: nav.panel.mode = "" }
    Rectangle {
        objectName: "islandBusyDot"
        x: 20
        anchors.verticalCenter: row.verticalCenter
        visible: nav.panel.recording || (nav.panel.studio?.audio?.streams ?? []).length > 0
        width: 7; height: 7
        radius: 3.5
        color: "#ff453a"
    }
    Row {
        id: row
        anchors.horizontalCenter: parent.horizontalCenter
        y: 9
        spacing: nav.tight ? 0 : 3
        Repeater {
            model: [
                {mode: "activity", name: Language.text("Müzik"), glyph: "music"},
                {mode: "sites", name: Language.text("Siteler"), glyph: "globe"},
                {mode: "sessions", name: Language.text("Oturumlar ve bildirimler"), glyph: "bell"},
                {mode: "tools", name: Language.text("Dosya rafı"), glyph: "folder"},
                {mode: "clipboard", name: Language.text("Pano geçmişi"), glyph: "clipboard"},
                {mode: "overview", name: Language.text("Bugün"), glyph: "grid"},
                {mode: "controls", name: Language.text("Hızlı ayarlar"), glyph: "sliders"},
                {mode: "record", name: Language.text("Yakalama ve kısayollar"), glyph: "dots"},
                {mode: "phone", name: Language.text("Telefon"), glyph: "phone"},
                {mode: "call", name: Language.text("Görüşme"), glyph: "headphones"},
                {mode: "", name: "", glyph: ""},
                {mode: "appearance", name: Language.text("Ayarlar"), glyph: "gear"}
            ]
            delegate: Item {
                id: tab
                required property var modelData
                readonly property bool divider: modelData.mode === ""
                readonly property bool current: !divider && nav.panel.mode === modelData.mode
                width: divider ? 11 : nav.tight ? 26 : 30
                height: 30
                Rectangle { anchors.centerIn: parent; visible: tab.divider; width: 1; height: 12; color: "#3a3a3d" }
                PanelButton {
                    id: tabButton
                    objectName: tab.divider ? "" : "notchTab-" + tab.modelData.mode
                    anchors.fill: parent
                    visible: !tab.divider
                    iconOnly: true
                    plain: true
                    iconSize: 17
                    text: tab.modelData.name
                    Glyph {
                        anchors.centerIn: parent
                        width: 17; height: 17
                        opacity: parent.enabled ? 1 : 0.38
                        panel: nav.panel
                        spot: "tab-" + tab.modelData.mode
                        name: tab.modelData.glyph
                        strong: tab.current || tabButton.hovered
                        ink: tab.current ? "#ffffff" : tabButton.hovered || tabButton.visualFocus ? "#c8c8cc" : "#77777c"
                    }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: nav.panel.openIcons("tab-" + tab.modelData.mode)
                    }
                    enabled: (tab.modelData.mode !== "tools" || !!nav.panel.tools)
                        && (!nav.panel.presentationMode || nav.panel.allowedInPresentation(tab.modelData.mode))
                    onClicked: if (tab.current) nav.panel.mode = ""; else nav.panel.toggle(tab.modelData.mode, true)
                }
                Rectangle {
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: -2 }
                    width: 4; height: 4
                    radius: 1.2
                    visible: tab.current
                    color: "#ffffff"
                }
            }
        }
    }
}
