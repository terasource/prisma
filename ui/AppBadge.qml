import QtQuick

// The real icon of a program or site. The symbol stands in when neither is known.
Item {
    id: badge
    property string brand: ""
    property string app: ""
    property string icon: app ? desktop.appIcon?.(app) ?? "" : ""
    property string symbol: ""
    property color tone: Window.window?.accent ?? "#c9c5ff"
    readonly property bool known: picture.status === Image.Ready
    implicitWidth: 18
    implicitHeight: 18
    Image {
        id: picture
        anchors.fill: parent
        visible: badge.known
        sourceSize: Qt.size(64, 64)
        fillMode: Image.PreserveAspectFit
        source: badge.brand ? "assets/brands/" + badge.brand + ".svg"
            : badge.icon ? "image://desktop-icons/app/" + badge.icon : ""
    }
    SymbolIcon {
        anchors.centerIn: parent
        width: Math.round(badge.width * 0.82)
        height: width
        visible: !badge.known && badge.symbol !== ""
        name: badge.symbol
        ink: badge.tone
    }
}
