import QtQuick
import "."

// Shown in place of an empty list: what is missing and, when useful, how to fill it.
Column {
    id: empty
    property string symbol: "folder"
    property string title: ""
    property string hint: ""
    width: Math.min(260, parent ? parent.width - 24 : 260)
    spacing: 5

    IconBadge {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 42
        height: 42
        symbol: empty.symbol
        visible: (empty.parent?.height ?? 0) > 110
    }
    Item { width: 1; height: 3 }
    Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: empty.title
        color: "#e9e6e4"
        font { family: Look.family; pixelSize: Look.type(13); weight: Font.DemiBold }
    }
    Text {
        width: parent.width
        visible: text !== ""
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: empty.hint
        color: "#a19da4"
        lineHeight: 1.15
        font { family: Look.family; pixelSize: Look.captionSize }
    }
}
