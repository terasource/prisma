pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."
import "Language.js" as Language

// A local navigation choice. The ordered, filtered tab list still belongs to
// Main; displaying a subset here never changes that list or the tab settings.
Item {
    id: capsule
    required property var panel
    required property color ink
    required property color quietInk
    required property real islandHeight
    readonly property var tabs: panel.shownTabs.filter(tab => tab.mode && tab.mode !== "appearance")
    readonly property int capacity: Math.max(0, Math.min(5, Math.floor((width - 64 - 72) / 34)))
    readonly property var visibleTabs: {
        const first = tabs.slice(0, capacity)
        const current = tabs.find(tab => tab.mode === panel.mode)
        if (!current || !capacity || first.some(tab => tab.mode === current.mode)) return first
        // Replace the last favourite, but retain the configured order.
        const chosen = first.slice(0, -1).concat([current])
        return tabs.filter(tab => chosen.some(entry => entry.mode === tab.mode))
    }
    readonly property var visibleModes: visibleTabs.map(tab => tab.mode)
    readonly property var overflowTabs: tabs.filter(tab => !visibleModes.includes(tab.mode))
    readonly property var overflowModes: overflowTabs.map(tab => tab.mode)
    objectName: "compactNavCapsule"

    function available(mode) {
        return (mode !== "tools" || !!panel.tools)
            && (!panel.presentationMode || panel.allowedInPresentation(mode))
    }
    function openTab(mode) {
        if (!available(mode)) return
        picker.close()
        if (panel.mode === mode) panel.mode = ""
        else panel.toggle(mode, true)
    }
    onEnabledChanged: if (!enabled) picker.close()
    onVisibleChanged: if (!visible) picker.close()
    onOverflowTabsChanged: {
        if (!overflowTabs.length) picker.close()
        else if (picker.opened) rows.firstAvailable()
    }
    Connections {
        target: capsule.panel
        function onModeChanged() { picker.close() }
        function onPresentationModeChanged() { picker.close() }
    }

    component CapsuleButton: Button {
        id: choice
        required property string mark
        property string mode: ""
        property bool current: false
        width: 30; height: 28
        padding: 0
        hoverEnabled: true
        Accessible.name: text
        Accessible.checkable: mode !== ""
        Accessible.checked: current
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        PanelToolTip { parent: choice; visible: choice.hovered; text: choice.text }
        background: Rectangle {
            radius: Look.cut ? 0 : height / 2
            color: choice.current ? capsule.panel.accent
                : choice.hovered || choice.down ? Qt.alpha(capsule.ink, 0.14) : "transparent"
            border.width: choice.visualFocus ? 2 : 0
            border.color: choice.current ? Look.foregroundFor(color) : capsule.ink
        }
        contentItem: Item {
            opacity: choice.enabled ? 1 : 0.4
            Glyph {
                objectName: choice.mode ? "notchGlyph-" + choice.mode : ""
                anchors.centerIn: parent
                width: 17; height: width
                panel: capsule.panel
                spot: choice.mode ? "tab-" + choice.mode : ""
                name: choice.mark
                worn: choice.current || !choice.mode ? "line" : ""
                strong: choice.current || choice.hovered
                ink: choice.current ? Look.foregroundFor(capsule.panel.accent)
                    : choice.hovered || choice.visualFocus ? capsule.ink : capsule.quietInk
            }
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: strip.implicitWidth + 8
        height: 36
        color: Qt.alpha(capsule.ink, 0.09)
        radius: Look.cut ? 0 : height / 2
        border.color: Qt.alpha(capsule.ink, 0.13)
        Row {
            id: strip
            anchors.centerIn: parent
            spacing: 4
            Repeater {
                model: capsule.visibleTabs
                delegate: CapsuleButton {
                    required property var modelData
                    objectName: "notchTab-" + modelData.mode
                    mode: modelData.mode
                    mark: modelData.glyph
                    text: modelData.name
                    current: capsule.panel.mode === mode
                    enabled: capsule.available(mode)
                    onClicked: capsule.openTab(mode)
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: capsule.panel.openIcons("tab-" + modelData.mode)
                    }
                }
            }
            CapsuleButton {
                id: overflow
                objectName: "compactTabOverflow"
                mark: "dots"
                text: Language.text("Diğer sekmeler")
                visible: capsule.overflowTabs.length > 0
                current: picker.opened
                Accessible.name: text + " (" + capsule.overflowTabs.length + ")"
                onClicked: picker.opened ? picker.close() : picker.open()
            }
            CapsuleButton {
                objectName: "notchTab-appearance"
                mode: "appearance"
                mark: "gear"
                text: Language.text("Ayarlar")
                current: capsule.panel.mode === mode
                onClicked: capsule.openTab(mode)
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: capsule.panel.openIcons("tab-appearance")
                }
            }
        }
    }

    // This popup lives inside the expanded island's input region, not over an
    // unrelated desktop window. Scroll when the current page is short.
    Popup {
        id: picker
        objectName: "compactTabPicker"
        parent: capsule
        x: Math.round((capsule.width - width) / 2)
        y: capsule.height - 1
        width: Math.max(80, Math.min(260, capsule.width - 24))
        height: Math.max(0, Math.min(290, capsule.overflowTabs.length * 32 + 8,
            capsule.islandHeight - y - 8))
        padding: 4
        modal: true
        dim: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        enter: Transition {}
        exit: Transition {}
        onOpened: { rows.firstAvailable(); rows.forceActiveFocus(Qt.PopupFocusReason) }
        onClosed: if (capsule.enabled && capsule.visible && overflow.visible) overflow.forceActiveFocus(Qt.PopupFocusReason)
        background: Rectangle {
            color: Look.ground
            radius: Look.controlRadius
            border.color: Look.hairline
        }
        contentItem: ListView {
            id: rows
            objectName: "compactTabPickerRows"
            model: capsule.overflowTabs
            clip: true
            focus: true
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: false
            highlightFollowsCurrentItem: false
            function firstAvailable() {
                currentIndex = capsule.overflowTabs.findIndex(tab => capsule.available(tab.mode))
                if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
            }
            function stepBy(delta) {
                const total = capsule.overflowTabs.length
                if (!total) return
                let at = currentIndex < 0 ? (delta > 0 ? -1 : 0) : currentIndex
                for (let n = 0; n < total; n++) {
                    at = (at + delta + total) % total
                    if (capsule.available(capsule.overflowTabs[at].mode)) {
                        currentIndex = at
                        positionViewAtIndex(at, ListView.Contain)
                        return
                    }
                }
            }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                    stepBy(event.key === Qt.Key_Down ? 1 : -1)
                    event.accepted = true
                } else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
                    if (currentIndex >= 0) capsule.openTab(capsule.overflowTabs[currentIndex].mode)
                    event.accepted = true
                }
            }
            ScrollBar.vertical: ScrollBar {}
            delegate: ItemDelegate {
                id: entry
                required property var modelData
                required property int index
                objectName: "compactOverflow-" + modelData.mode
                width: rows.width
                height: 32
                padding: 6
                text: modelData.name
                enabled: capsule.available(modelData.mode)
                highlighted: ListView.isCurrentItem
                Accessible.name: text
                onClicked: capsule.openTab(modelData.mode)
                background: Rectangle {
                    radius: Look.smallRadius
                    color: entry.highlighted || entry.hovered ? Look.raised : "transparent"
                    border.width: entry.highlighted && rows.activeFocus ? 1 : 0
                    border.color: Look.focusRing
                }
                contentItem: RowLayout {
                    spacing: Look.gap
                    Glyph {
                        Layout.preferredWidth: 16; Layout.preferredHeight: 16
                        panel: capsule.panel
                        spot: "tab-" + entry.modelData.mode
                        name: entry.modelData.glyph
                        ink: Look.ink
                    }
                    Text {
                        Layout.fillWidth: true
                        text: entry.text
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: entry.enabled ? Look.ink : Look.quiet
                        font { family: Look.family; pixelSize: Look.bodySize }
                    }
                }
            }
        }
    }
}
