import QtQuick
import QtQuick.Controls

// Drawn explicitly so the list stays readable whatever palette the desktop supplies.
ComboBox {
    id: control
    property color ink: "#f5f3f1"
    property color accent: Window.window?.accent ?? "#c9c5ff"
    implicitHeight: 31
    font { family: "Inter Variable"; pixelSize: 12 }
    hoverEnabled: true
    opacity: enabled ? 1 : 0.5
    HoverHandler { cursorShape: Qt.PointingHandCursor }

    background: Rectangle {
        radius: 8
        color: control.down || control.popup.visible ? "#3cffffff" : control.hovered ? "#30ffffff" : "#20ffffff"
        border.color: control.activeFocus ? control.accent : "#31ffffff"
    }
    contentItem: Text {
        leftPadding: 10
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
        height: 30
        highlighted: control.highlightedIndex === index
        text: control.textAt(index)
        contentItem: Text {
            leftPadding: 8
            verticalAlignment: Text.AlignVCenter
            text: option.text
            textFormat: Text.PlainText
            color: control.ink
            elide: Text.ElideRight
            font { family: control.font.family; pixelSize: 12; weight: option.chosen ? Font.DemiBold : Font.Normal }
        }
        background: Rectangle {
            radius: 6
            color: option.highlighted ? Qt.alpha(control.accent, 0.24) : option.chosen ? "#16ffffff" : "transparent"
        }
    }
    popup: Popup {
        // The panel only receives clicks inside its glass, so a low list opens upwards.
        y: opensUp ? -height - 4 : control.height + 4
        property bool opensUp: false
        width: control.width
        height: Math.min(200, list.contentHeight + 8)
        padding: 4
        onAboutToShow: {
            let surface = control.parent
            while (surface && surface.objectName !== "popoverSurface")
                surface = surface.parent
            const bottom = control.mapToItem(null, 0, control.height).y + height + 8
            opensUp = !!surface && bottom > surface.mapToItem(null, 0, surface.height).y
                && control.mapToItem(surface, 0, 0).y > height
        }
        background: Rectangle {
            radius: 9
            color: "#fa24232c"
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
