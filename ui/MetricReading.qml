import QtQuick
import "."
import QtQuick.Layouts

RowLayout {
    id: reading
    required property int value
    required property string symbol
    required property color tint
    property string family: Look.family
    spacing: 3

    SymbolIcon {
        Layout.preferredWidth: 13
        Layout.preferredHeight: 13
        name: reading.symbol
        ink: reading.tint
    }
    Text {
        text: reading.value < 0 ? "—" : reading.value + "%"
        horizontalAlignment: Text.AlignRight
        color: "#f4f2ef"
        font { family: reading.family; pixelSize: Look.captionSize; weight: Font.DemiBold }
    }
}
