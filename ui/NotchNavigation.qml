pragma ComponentBehavior: Bound
import QtQuick
import "Language.js" as Language
import QtQuick.Layouts

RowLayout {
    id: nav
    required property var panel
    spacing: width < 330 ? 2 : 6
    Item { Layout.fillWidth: true }
    Rectangle {
        implicitWidth: tabs.implicitWidth + 6
        implicitHeight: 31
        radius: 10
        color: "#0fffffff"
        border.color: "#12ffffff"
        RowLayout {
            id: tabs
            anchors.centerIn: parent
            spacing: nav.width < 330 ? 0 : 3
            Repeater {
                model: [
                    {mode: "overview", name: Language.text("Bugün"), glyph: "spark"},
                    {mode: "activity", name: Language.text("Odak ve medya"), glyph: "play"},
                    {mode: "sites", name: Language.text("Siteler"), glyph: "globe"},
                    {mode: "sessions", name: Language.text("Oturumlar ve bildirimler"), glyph: "history"},
                    {mode: "tools", name: Language.text("Raf, pano ve yakalama"), glyph: "folder"},
                    {mode: "controls", name: Language.text("Hızlı ayarlar"), glyph: "volume"},
                    {mode: "calendar", name: Language.text("Takvim"), glyph: "calendar"},
                    {mode: "wallpapers", name: Language.text("Duvar kâğıtları"), glyph: "picture"}
                ]
                delegate: PanelButton {
                    required property var modelData
                    objectName: "notchTab-" + modelData.mode
                    Layout.preferredWidth: nav.width < 330 ? 28 : 35
                    Layout.preferredHeight: 25
                    iconOnly: true
                    iconSize: 16
                    text: modelData.name
                    symbol: modelData.glyph
                    selected: nav.panel.mode === modelData.mode
                    accent: nav.panel.accent
                    opacity: selected || hovered || activeFocus ? 1 : 0.66
                    Behavior on opacity { NumberAnimation { duration: 130 } }
                    enabled: (modelData.mode !== "tools" || !!nav.panel.tools)
                        && (!nav.panel.presentationMode || nav.panel.allowedInPresentation(modelData.mode))
                    onClicked: if (!selected) nav.panel.toggle(modelData.mode, true)
                }
            }
        }
    }

    Item { Layout.fillWidth: true }

    PanelButton {
        Layout.preferredWidth: 28
        Layout.preferredHeight: 27
        iconOnly: true
        iconSize: 14
        objectName: "islandCloseButton"
        // Other pages carry a close button in their own heading.
        visible: ["tools", "sessions", "studio", "chat"].includes(nav.panel.mode)
        text: Language.text("Paneli gizle")
        symbol: "close"
        accent: nav.panel.accent
        onClicked: nav.panel.mode = ""
    }
}
