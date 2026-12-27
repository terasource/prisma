import QtQuick
import "."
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
    property color iconInk: Look.light ? Look.ink : "#eeeae5"
    property bool appIcon: false
    property bool iconOnly: false
    // Set by the dock, where icons grow under the pointer. Zero leaves the size to the button.
    property real magnify: 0
    // Drawn on a tile when the program has no icon of its own.
    property string initial: ""
    property string iconShelf: "app/"
    property int iconSize: appIcon ? 27 : 18
    property color accent: Window.window?.accent ?? "#f0efea"
    readonly property color tone: Window.window?.glowTone ?? accent
    readonly property real glow: Window.window?.glow ?? 0
    property bool selected: false
    // Without any ground, also while it is pointed at.
    property bool plain: false
    // Chosen without shouting: grey instead of the accent.
    property bool soft: false
    property color ground: Look.card
    property int fontSize: 12
    readonly property bool filled: selected && !plain && !soft
    readonly property color face: !filled ? Look.ink
        : accent.r * 0.299 + accent.g * 0.587 + accent.b * 0.114 < 0.55 ? "#ffffff" : "#141416"
    // Buttons with a label rest on a faint plate; icons stay bare until they are pointed at.
    property bool quiet: iconOnly
    property bool hasIndicator: false
    property string family: Look.family
    property string tipText: text
    property bool tipEnabled: !label.visible
    property bool floatingTip: false

    implicitWidth: iconOnly ? 40 : label.implicitWidth + (mark || glyph ? 46 : 24)
    implicitHeight: Look.controlHeight
    padding: 0
    hoverEnabled: true
    Accessible.name: text
    HoverHandler { cursorShape: Qt.PointingHandCursor }

    background: Rectangle {
        radius: button.iconOnly ? Look.round(Math.min(width, height) / 2) : Math.min(Look.controlRadius, height / 2)
        HoverHandler {
            id: pointer
            enabled: !Look.motionOff && !button.plain && !button.appIcon && button.enabled
            blocking: false
        }
        Loader {
            anchors.fill: parent
            active: pointer.hovered && button.visible && !Look.motionOff
            sourceComponent: PointerLight {
                tone: Qt.alpha(button.filled ? button.face : button.accent, 0.17)
                position: pointer.point.position
                corner: button.background.radius
            }
        }
        readonly property color rest: button.quiet || button.plain ? "transparent" : button.ground
        color: button.filled ? (button.down ? Qt.darker(button.accent, 1.2) : button.hovered ? Qt.lighter(button.accent, 1.05) : button.accent)
            : button.plain ? "transparent" : button.soft && button.selected ? Look.chip : button.down ? Look.pressed : button.hovered ? Look.raised : rest
        border.width: button.visualFocus ? 2 : 0
        border.color: button.filled ? Look.ink : button.accent
        Behavior on color { ColorAnimation { duration: Look.time(120) } }
    }

    contentItem: Item {
        implicitWidth: 24
        implicitHeight: 24
        opacity: button.enabled ? 1 : 0.38
        Row {
            spacing: Look.gap
            anchors.centerIn: parent
            Item {
                visible: button.iconOnly || button.mark !== "" || button.glyph !== ""
                width: Math.max(0, Math.min(button.iconSize, button.width - (button.appIcon ? 3 : 5)))
                height: width
                transformOrigin: button.magnify > 0 ? Item.Bottom : Item.Center
                scale: button.magnify > 0 ? button.magnify * (button.down ? 0.92 : 1) : button.down ? 0.93 : button.appIcon && button.hovered ? 1.1 : 1
                Behavior on scale { NumberAnimation { duration: Look.time(155); easing.type: Easing.OutCubic } }
                anchors.verticalCenter: parent.verticalCenter
                SymbolIcon {
                    anchors.fill: parent
                    visible: button.mark !== "" && button.initial === "" && graphic.status !== Image.Ready
                    name: button.mark
                    // Coloured drawings get lost on coloured glass; there they are white.
                    ink: button.filled && (Look.light || button.iconInk.hslLightness > 0.72) ? button.face
                        : Look.stained && !button.filled && !button.plain && button.mark !== "dot" ? "#f5f5f7" : button.iconInk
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
                textFormat: Text.PlainText
                color: button.face
                font.pixelSize: button.fontSize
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
