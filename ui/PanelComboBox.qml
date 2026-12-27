import QtQuick
import "."
import QtQuick.Controls

// Drawn explicitly so the list stays readable whatever palette the desktop supplies.
ComboBox {
    id: control
    // Album-art pages may be dark even in a light global theme. Keep the
    // entire control and its separate popup on the same local palette.
    property bool darkBackdrop: false
    property color ink: darkBackdrop ? "#f5f5f7" : (Look.light ? Look.ink : "#f5f3f1")
    readonly property color restingFill: darkBackdrop ? "#292c34" : Look.card
    readonly property color hoverFill: darkBackdrop ? "#353944" : Look.raised
    readonly property color pressedFill: darkBackdrop ? "#424653" : Look.chip
    readonly property color popupFill: darkBackdrop ? "#1c1f26" : Look.ground
    property color accent: Window.window?.accent ?? "#f0efea"
    implicitHeight: Look.controlHeight
    font { family: Look.family; pixelSize: Look.bodySize }
    hoverEnabled: true
    opacity: enabled ? 1 : 0.5
    HoverHandler { cursorShape: Qt.PointingHandCursor }

    background: Rectangle {
        radius: Look.controlRadius
        color: control.down || control.popup.visible ? control.pressedFill : control.hovered ? control.hoverFill : control.flat ? "transparent" : control.restingFill
        border.width: control.visualFocus ? 1.5 : 0
        border.color: control.accent
    }
    contentItem: Text {
        leftPadding: Look.inset
        rightPadding: 26
        verticalAlignment: Text.AlignVCenter
        text: control.displayText
        textFormat: Text.PlainText
        color: control.ink
        elide: Text.ElideRight
        font: control.font
    }
    indicator: SymbolIcon {
        x: control.width - width - 9
        y: (control.height - height) / 2
        width: 12
        height: 12
        name: "down"
        ink: control.ink
    }
    delegate: ItemDelegate {
        id: option
        required property int index
        readonly property bool chosen: control.currentIndex === index
        width: ListView.view ? ListView.view.width : 0
        height: Look.controlHeight
        highlighted: control.highlightedIndex === index
        text: control.textAt(index)
        contentItem: Text {
            leftPadding: Look.gap
            verticalAlignment: Text.AlignVCenter
            text: option.text
            textFormat: Text.PlainText
            color: control.ink
            elide: Text.ElideRight
            font { family: control.font.family; pixelSize: Look.bodySize; weight: option.chosen ? Font.DemiBold : Font.Normal }
        }
        background: Rectangle {
            radius: Look.smallRadius
            color: option.highlighted ? Qt.alpha(control.accent, 0.24) : option.chosen ? control.hoverFill : "transparent"
        }
    }
    popup: Popup {
        // The panel only receives clicks inside its glass, so a low list opens upwards.
        y: opensUp ? -height - 4 : control.height + 4
        property bool opensUp: false
        width: control.width
        height: Math.min(200, list.contentHeight + 8)
        padding: Look.unit
        onAboutToShow: {
            let surface = control.parent
            while (surface && surface.objectName !== "popoverSurface")
                surface = surface.parent
            const bottom = control.mapToItem(null, 0, control.height).y + height + 8
            opensUp = !!surface && bottom > surface.mapToItem(null, 0, surface.height).y
                && control.mapToItem(surface, 0, 0).y > height
        }
        background: Rectangle {
            radius: Look.controlRadius
            color: control.popupFill
            border.color: "#45ffffff"
        }
        contentItem: ListView {
            id: list
            clip: true
            implicitHeight: contentHeight
            model: control.popup.visible ? control.delegateModel : null
            currentIndex: control.highlightedIndex
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        }
    }
}
