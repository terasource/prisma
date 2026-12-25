import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Layouts

RowLayout {
    id: heading
    required property var panel
    required property string title
    spacing: 6
    // Extra actions sit between the title and the close button.
    default property alias actions: extra.data

    Text {
        Layout.fillWidth: true
        text: heading.title
        color: heading.panel.ink
        elide: Text.ElideRight
        font { family: heading.panel.typeface; pixelSize: Look.type(18); weight: Font.DemiBold; letterSpacing: -0.3 }
    }
    RowLayout { id: extra; spacing: 6 }
    PanelButton {
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredWidth: 29
        Layout.preferredHeight: 29
        text: Language.text("Kapat")
        symbol: "close"
        iconOnly: true
        accent: heading.panel.accent
        onClicked: heading.panel.mode = ""
    }
}
