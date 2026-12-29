pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls

// The band at the top of an open island: plain icons, the open one white with a dot below it.
Item {
    id: nav
    required property var panel
    property color ink: Look.ink
    property color quietInk: Look.faint
    readonly property bool tight: width < 420
    // Workspace keeps every command reachable when reference-width icons no longer fit.
    readonly property bool compactMode: Look.get("compactNavigation") || (Look.workspaceLayout && width < 500) || (Look.cloneLayout && width < 340)
    // The icons share the band: the busy dot and the rounded ends stay free on both sides.
    readonly property bool workspaceBand: Look.workspaceLayout && width >= 680
    readonly property real room: Math.min(workspaceBand ? 36 : 30, (width - 58 - 11 - row.spacing * panel.shownTabs.length) / Math.max(1, panel.shownTabs.length - 1))
    readonly property int glyphSize: Look.cloneLayout ? 15 : workspaceBand ? 20 : 17
    // The expanded band's blank padding is inside the visible surface. Absorb
    // its clicks without closing it; the active tab remains the explicit toggle.
    MouseArea { anchors.fill: parent }
    Rectangle {
        objectName: "islandBusyDot"
        x: Look.cloneLayout ? 16 : 20
        y: Look.cloneLayout ? 11 : 20
        visible: nav.panel.recording || (nav.panel.studio?.audio?.streams ?? []).length > 0
        width: 7; height: 7
        radius: 3.5
        color: "#ff453a"
    }
    Loader {
        active: nav.compactMode
        visible: active
        anchors.fill: parent
        sourceComponent: NavCapsule {
            panel: nav.panel
            ink: nav.ink
            quietInk: nav.quietInk
            islandHeight: nav.parent?.height ?? nav.height
        }
    }
    // Tayf writes the tabs out. They seldom all fit, so the row slides and keeps the open one in view; the settings stay put.
    Loader {
        active: Look.wordNavigation && !nav.compactMode
        visible: active
        anchors { fill: parent; leftMargin: 34; rightMargin: 18 }
        sourceComponent: Item {
            Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: -14; bottomMargin: 3 } height: 1; color: "#26ffffff" }
            ListView {
                id: words
                objectName: "tabWords"
                anchors { left: parent.left; right: gear.left; rightMargin: 8; top: parent.top; bottom: parent.bottom; bottomMargin: 3 }
                orientation: ListView.Horizontal
                clip: true
                spacing: 17
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: 2000
                model: nav.panel.shownTabs.filter(tab => tab.mode && tab.mode !== "appearance")
                function follow() { const at = Array.from(model).findIndex(tab => tab.mode === nav.panel.mode); if (at >= 0) positionViewAtIndex(at, ListView.Center) }
                Component.onCompleted: Qt.callLater(follow)
                Connections { target: nav.panel; function onModeChanged() { Qt.callLater(words.follow) } }
                WheelHandler {
                    onWheel: event => { const step = event.angleDelta.y || event.angleDelta.x
                        words.contentX = Math.max(0, Math.min(Math.max(0, words.contentWidth - words.width), words.contentX - step / 2)) }
                }
                delegate: Button {
                    id: word
                    required property var modelData
                    readonly property bool current: nav.panel.mode === modelData.mode
                    objectName: "notchTab-" + modelData.mode
                    height: words.height
                    padding: 0
                    hoverEnabled: true
                    text: modelData.name
                    enabled: (modelData.mode !== "tools" || !!nav.panel.tools) && (!nav.panel.presentationMode || nav.panel.allowedInPresentation(modelData.mode))
                    opacity: enabled ? 1 : 0.38
                    Accessible.name: text
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: if (current) nav.panel.mode = ""; else nav.panel.toggle(modelData.mode, true)
                    background: Item { Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 2; visible: word.current; color: "#ffffff" } }
                    contentItem: Text {
                        verticalAlignment: Text.AlignVCenter
                        text: word.modelData.brief ?? word.modelData.name
                        color: word.current ? "#ffffff" : word.hovered || word.visualFocus ? "#d0d0d0" : "#8d8d8d"
                        font { family: Look.family; pixelSize: Look.bodySize; weight: word.current ? Font.DemiBold : Font.Normal }
                    }
                }
            }
            Repeater {
                // More words wait on that side.
                model: 2
                Rectangle {
                    id: fade
                    required property int index
                    x: index ? words.x + words.width - width : words.x
                    width: 22; height: words.height - 1
                    // Not over the colours of a cover.
                    visible: nav.panel.mode !== "activity" && (index ? !words.atXEnd : !words.atXBeginning)
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: fade.index ? Qt.alpha(Look.ground, 0) : Look.ground }
                        GradientStop { position: 1; color: fade.index ? Look.ground : Qt.alpha(Look.ground, 0) }
                    }
                }
            }
            PanelButton {
                id: gear
                objectName: "notchTab-appearance"
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: 28; height: 28
                iconOnly: true
                plain: true
                symbol: "gear"
                iconSize: 16
                iconInk: nav.panel.mode === "appearance" ? "#ffffff" : hovered ? "#d0d0d0" : "#8d8d8d"
                text: Language.text("Ayarlar")
                onClicked: if (nav.panel.mode === "appearance") nav.panel.mode = ""; else nav.panel.toggle("appearance", true)
            }
        }
    }
    Row {
        id: row
        anchors.horizontalCenter: parent.horizontalCenter
        y: Look.cloneLayout ? 3 : 9
        spacing: nav.tight ? 0 : nav.workspaceBand ? 4 : 3
        Repeater {
            model: Look.wordNavigation || nav.compactMode ? [] : nav.panel.shownTabs
            delegate: Item {
                id: tab
                required property var modelData
                readonly property bool divider: modelData.mode === ""
                readonly property bool current: !divider && nav.panel.mode === modelData.mode
                width: divider ? 11 : nav.room
                height: Look.cloneLayout ? 22 : 30
                Rectangle { anchors.centerIn: parent; visible: tab.divider; width: 1; height: 12; color: Look.pressed }
                Rectangle {
                    anchors { fill: parent; margins: 1 }
                    visible: tab.current && Look.filledTabs
                    radius: Look.smallRadius
                    color: nav.panel.accent
                    CutCorner { visible: Look.cut; size: 8 }
                }
                PanelButton {
                    id: tabButton
                    objectName: tab.divider ? "" : "notchTab-" + tab.modelData.mode
                    anchors.fill: parent
                    visible: !tab.divider
                    iconOnly: true
                    plain: true
                    iconSize: nav.glyphSize
                    text: tab.modelData.name
                    Glyph {
                        objectName: "notchGlyph-" + tab.modelData.mode
                        anchors.centerIn: parent
                        width: nav.glyphSize; height: width
                        opacity: parent.enabled ? 1 : 0.38
                        panel: nav.panel
                        spot: "tab-" + tab.modelData.mode
                        name: tab.modelData.glyph
                        worn: tab.current && Look.filledTabs ? "line" : ""
                        strong: tab.current || tabButton.hovered
                        ink: tab.current ? (Look.filledTabs ? Look.foregroundFor(nav.panel.accent) : nav.ink) : tabButton.hovered || tabButton.visualFocus ? nav.ink : nav.quietInk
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
                    visible: tab.current && Look.dottedTabs
                    color: "#ffffff"
                }
            }
        }
    }
}
