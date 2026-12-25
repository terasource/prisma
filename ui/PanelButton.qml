import QtQuick
import QtQuick.Controls

Button {
    id: button
    property string glyph: ""
    property string symbol: ""
    // Theme icons differ in weight from one theme to the next; common ones are drawn in the panel's own line.
    readonly property var drawn: ({ "go-previous": "back", "go-next": "forward", "list-add": "plus", "edit-delete": "trash",
        "view-task": "check", "system-lock-screen": "lock", "system-suspend": "night", "application-exit": "close", "pin": "pin",
        "audio-input-microphone": "microphone", "configure": "settings", "camera-photo": "picture", "view-refresh": "refresh",
        "media-record": "record", "edit-paste": "clipboard", "folder": "folder", "edit-undo": "refresh" })
    readonly property string mark: symbol || (appIcon ? "" : drawn[glyph] ?? "")
    property color iconInk: "#eeeae5"
    property bool appIcon: false
    property bool iconOnly: false
    // Set by the dock, where icons grow under the pointer. Zero leaves the size to the button.
    property real magnify: 0
    // Drawn on a tile when the program has no icon of its own.
    property string initial: ""
    property string iconShelf: "app/"
    property int iconSize: appIcon ? 27 : 18
    property color accent: Window.window?.accent ?? "#a2b7ff"
    readonly property color tone: Window.window?.glowTone ?? accent
    readonly property real glow: Window.window?.glow ?? 0
    property bool selected: false
    // Buttons with a label rest on a faint plate; icons stay bare until they are pointed at.
    property bool quiet: iconOnly
    property bool hasIndicator: false
    property string family: "Inter Variable"
    property string tipText: text
    property bool tipEnabled: !label.visible
    property bool floatingTip: false

    implicitWidth: iconOnly ? 40 : label.implicitWidth + (mark || glyph ? 46 : 24)
    implicitHeight: 32
    padding: 0
    hoverEnabled: true
    Accessible.name: text
    HoverHandler { cursorShape: Qt.PointingHandCursor }

    background: Rectangle {
        id: plate
        // How strongly the plate is lit: at rest it is not drawn at all.
        property real light: button.down ? 1 : button.selected ? 0.82 : button.hovered || button.visualFocus ? 0.4 : 0
        Behavior on light { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        function shade(lit, rest) {
            const base = button.quiet ? 0 : rest
            const tint = button.accent
            return light <= 0 ? Qt.rgba(1, 1, 1, base)
                : Qt.rgba(1 + (tint.r - 1) * light, 1 + (tint.g - 1) * light, 1 + (tint.b - 1) * light, base + (lit - base) * light)
        }
        radius: Math.min(9, Math.min(width, height) * 0.34)
        color: "transparent"
        gradient: Gradient {
            GradientStop { position: 0; color: plate.shade(0.31, 0.075) }
            GradientStop { position: 1; color: plate.shade(0.17, 0.042) }
        }
        border.color: button.visualFocus ? button.accent : shade(0.26, 0.07)
        Halo {
            tone: button.tone
            cornerRadius: plate.radius
            strength: button.selected || button.down ? 0.7 * button.glow * plate.light : 0
            spread: 9
        }
    }

    contentItem: Item {
        implicitWidth: 24
        implicitHeight: 24
        opacity: button.enabled ? 1 : 0.38
        Row {
            spacing: 8
            anchors.centerIn: parent
            Item {
                visible: button.iconOnly || button.mark !== "" || button.glyph !== ""
                width: Math.max(0, Math.min(button.iconSize, button.width - (button.appIcon ? 3 : 5)))
                height: width
                transformOrigin: button.magnify > 0 ? Item.Bottom : Item.Center
                scale: button.magnify > 0 ? button.magnify * (button.down ? 0.92 : 1) : button.down ? 0.93 : button.appIcon && button.hovered ? 1.1 : 1
                Behavior on scale { NumberAnimation { duration: 155; easing.type: Easing.OutCubic } }
                anchors.verticalCenter: parent.verticalCenter
                SymbolIcon {
                    anchors.fill: parent
                    visible: button.mark !== "" && button.initial === "" && graphic.status !== Image.Ready
                    name: button.mark
                    ink: button.iconInk
                }
                Rectangle {
                    id: initialTile
                    anchors.fill: parent
                    anchors.margins: parent.width * 0.06
                    visible: button.initial !== "" && graphic.status !== Image.Ready
                    radius: width * 0.23
                    readonly property real hue: Array.from(button.initial).reduce((sum, letter) => sum + letter.charCodeAt(0) * 47, 0) % 360 / 360
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.hsla(initialTile.hue, 0.42, 0.5, 1) }
                        GradientStop { position: 1; color: Qt.hsla(initialTile.hue, 0.48, 0.32, 1) }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: button.initial
                        color: "#ffffff"
                        font { family: button.family; pixelSize: parent.width * 0.54; weight: Font.DemiBold }
                    }
                }
                Image {
                    id: graphic
                    anchors.fill: parent
                    visible: status === Image.Ready
                    sourceSize: button.appIcon ? Qt.size(96, 96) : Qt.size(48, 48)
                    mipmap: button.appIcon
                    source: button.glyph && (button.appIcon || button.mark === "")
                        ? "image://desktop-icons/" + (button.appIcon ? button.iconShelf : "symbol/") + button.glyph : ""
                }
            }
            Text {
                id: label
                visible: !button.iconOnly
                anchors.verticalCenter: parent.verticalCenter
                text: button.text
                color: "#f2f5ff"
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.family: button.family
            }
        }
        Rectangle {
            visible: button.hasIndicator
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 2
            width: 5
            height: width
            radius: width / 2
            color: button.accent
        }
    }
    PanelToolTip {
        parent: button
        floating: button.floatingTip
        text: button.tipText
        visible: button.tipEnabled && button.hovered && !button.down && text !== ""
    }
}
