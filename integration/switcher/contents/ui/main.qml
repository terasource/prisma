// Prizma's look for KWin's Alt+Tab: the island unfolds from the top edge with every window on a card.
// KWin keeps the keys, the order and the choice; this only draws them.
import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.kde.kwin as KWin
import org.kde.plasma.core as PlasmaCore

KWin.TabBoxSwitcher {
    id: tabBox

    Instantiator {
        active: tabBox.visible
        delegate: PlasmaCore.Dialog {
            location: PlasmaCore.Types.Floating
            visible: true
            backgroundHints: PlasmaCore.Dialog.NoBackground
            flags: Qt.ToolTip | Qt.X11BypassWindowManagerHint
            x: tabBox.screenGeometry.x + (tabBox.screenGeometry.width - sheet.width) / 2
            y: tabBox.screenGeometry.y
            onSceneGraphError: () => {} // Otherwise a graphics reset would end KWin's Qt.

            mainItem: FocusScope {
                id: sheet
                focus: true
                readonly property int count: grid.count
                readonly property int side: 20
                readonly property int band: 58
                readonly property bool turkish: Qt.locale().name.startsWith("tr")
                // As wide a row as fits, but never one lonely window in a second row of many.
                readonly property int most: Math.max(1, Math.floor((tabBox.screenGeometry.width * 0.92 - 2 * side) / grid.cellWidth))
                readonly property int columns: count <= most ? Math.max(1, count) : Math.min(most, Math.ceil(count / Math.ceil(count / most)))
                readonly property int rows: Math.max(1, Math.ceil(count / columns))
                readonly property int shownRows: Math.min(rows, Math.max(1, Math.floor((tabBox.screenGeometry.height * 0.86 - band - side) / grid.cellHeight)))
                width: Math.max(440, columns * grid.cellWidth + 2 * side)
                height: shownRows * grid.cellHeight + band + side - 4
                // The strongest colour in the chosen program's icon lights the island, as a cover does on the music page.
                property color hue: "#3a3a3d"
                Behavior on hue { ColorAnimation { duration: 180 } }
                Kirigami.ImageColors {
                    id: colors
                    source: grid.currentItem?.model.icon
                    onPaletteChanged: {
                        const found = colors.dominant
                        if (!found || found.a <= 0) return
                        // Dark yellow looks like mud; amber keeps its warmth.
                        const hue = Math.max(0, found.hslHue)
                        sheet.hue = Qt.hsla(hue > 0.09 && hue < 0.19 ? 0.075 : hue, Math.min(0.75, found.hslSaturation), 0.27, 1)
                    }
                }

                Rectangle { anchors.fill: parent; topLeftRadius: 0; topRightRadius: 0; bottomLeftRadius: 34; bottomRightRadius: 34; color: "#000000" }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    component Pool: ShapePath {
                        id: pool
                        required property real fx
                        required property real fy
                        property real strength: 1
                        strokeWidth: -1
                        fillGradient: RadialGradient {
                            centerX: sheet.width * pool.fx; centerY: sheet.height * pool.fy
                            focalX: centerX; focalY: centerY
                            centerRadius: Math.max(1, sheet.width * 0.6)
                            GradientStop { position: 0; color: Qt.alpha(sheet.hue, pool.strength) }
                            GradientStop { position: 0.55; color: Qt.alpha(sheet.hue, pool.strength * 0.4) }
                            GradientStop { position: 1; color: Qt.alpha(sheet.hue, 0) }
                        }
                        PathRectangle { width: sheet.width; height: sheet.height; bottomLeftRadius: 34; bottomRightRadius: 34 }
                    }
                    Pool { fx: 0.1; fy: 0 }
                    Pool { fx: 0.95; fy: 1.05; strength: 0.85 }
                }

                // The band names the chosen window.
                Row {
                    anchors { left: parent.left; leftMargin: sheet.side + 8; top: parent.top }
                    height: sheet.band
                    spacing: 12
                    Kirigami.Icon { anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; source: grid.currentItem?.model.icon ?? "" }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, sheet.width - 2 * sheet.side - 66 - tally.width)
                        text: grid.currentItem?.title ?? ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: "#ffffff"
                        font { family: "Inter Variable"; pixelSize: 17; weight: Font.Bold; letterSpacing: -0.2 }
                    }
                }
                Text {
                    id: tally
                    anchors { right: parent.right; rightMargin: sheet.side + 8 }
                    height: sheet.band
                    verticalAlignment: Text.AlignVCenter
                    visible: grid.count > 0
                    text: (grid.currentIndex + 1) + " / " + grid.count
                    color: "#c5c5ca"
                    font { family: "Inter Variable"; pixelSize: 13; weight: Font.DemiBold; features: ({ "tnum": 1 }) }
                }

                GridView {
                    id: grid
                    x: (sheet.width - width) / 2
                    y: sheet.band
                    width: sheet.columns * cellWidth
                    height: sheet.shownRows * cellHeight
                    clip: true
                    focus: true
                    model: tabBox.model
                    currentIndex: tabBox.currentIndex
                    cellWidth: 262
                    cellHeight: pictureHeight + 68
                    readonly property int pictureHeight: Math.round(238 * tabBox.screenGeometry.height / Math.max(1, tabBox.screenGeometry.width))
                    keyNavigationWraps: true
                    highlightMoveDuration: 0
                    onCurrentIndexChanged: tabBox.currentIndex = currentIndex

                    delegate: MouseArea {
                        id: cell
                        required property var model
                        required property int index
                        readonly property bool chosen: GridView.isCurrentItem
                        // "Page - Program" reads best as two lines.
                        readonly property string full: model.caption ?? ""
                        readonly property var cut: /^(.+) [-–—] ([^-–—]{2,40})$/.exec(full)
                        readonly property string title: cut ? cut[1] : full
                        readonly property string program: model.minimized ? (sheet.turkish ? "Küçültülmüş" : "Minimized") : cut ? cut[2] : ""
                        readonly property color ground: chosen ? "#f0efea" : containsMouse ? "#333336" : "#1c1c1e"
                        width: grid.cellWidth
                        height: grid.cellHeight
                        hoverEnabled: true
                        Accessible.name: full
                        Accessible.role: Accessible.ListItem
                        onClicked: tabBox.model.activate(index)

                        Rectangle { id: card; anchors.fill: parent; anchors.margins: 5; radius: 20; color: cell.ground }
                        Item {
                            id: picture
                            anchors { left: card.left; right: card.right; top: card.top; margins: 7 }
                            height: grid.pictureHeight
                            Rectangle { anchors.fill: parent; radius: 14; color: cell.chosen ? "#d9d7cf" : "#0c0c0e" }
                            KWin.WindowThumbnail {
                                id: live
                                anchors.fill: parent
                                wId: cell.model.windowId
                            }
                            // The frame has the card's colour and gives the picture its round corners.
                            Rectangle {
                                readonly property real aspect: live.client ? live.client.width / Math.max(1, live.client.height) : parent.width / parent.height
                                readonly property bool wide: aspect > parent.width / parent.height
                                anchors.centerIn: parent
                                width: (wide ? parent.width : parent.height * aspect) + 12
                                height: (wide ? parent.width / aspect : parent.height) + 12
                                visible: live.client && Math.abs(aspect - parent.width / parent.height) < 0.12
                                color: "transparent"
                                radius: 20
                                border { width: 7; color: cell.ground }
                            }
                        }
                        Kirigami.Icon {
                            id: badge
                            anchors { left: card.left; leftMargin: 12; bottom: card.bottom; bottomMargin: 10 }
                            width: 30; height: 30
                            source: cell.model.icon
                        }
                        Column {
                            anchors { left: badge.right; leftMargin: 10; right: card.right; rightMargin: 12; verticalCenter: badge.verticalCenter }
                            Text {
                                width: parent.width
                                text: cell.title
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: cell.chosen ? "#141416" : "#f5f5f7"
                                font { family: "Inter Variable"; pixelSize: 13; weight: Font.DemiBold }
                            }
                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: cell.program
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: cell.chosen ? "#5c5c61" : "#8e8e93"
                                font { family: "Inter Variable"; pixelSize: 11; weight: Font.Medium }
                            }
                        }
                        Rectangle {
                            anchors { right: card.right; top: card.top; margins: 12 }
                            width: 24; height: 24
                            radius: 12
                            visible: cell.model.closeable && typeof tabBox.model.close !== "undefined" && (cell.containsMouse || shut.containsMouse)
                            color: shut.containsMouse ? "#ff453a" : "#d9000000"
                            Text { anchors.centerIn: parent; text: "✕"; color: "#ffffff"; font.pixelSize: 11 }
                            MouseArea { id: shut; anchors.fill: parent; hoverEnabled: true; onClicked: tabBox.model.close(cell.index) }
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    visible: grid.count === 0
                    text: sheet.turkish ? "Açık pencere yok" : "No open windows"
                    color: "#a5a5aa"
                    font { family: "Inter Variable"; pixelSize: 14; weight: Font.DemiBold }
                }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Left) grid.moveCurrentIndexLeft()
                    else if (event.key === Qt.Key_Right) grid.moveCurrentIndexRight()
                    else if (event.key === Qt.Key_Up) grid.moveCurrentIndexUp()
                    else if (event.key === Qt.Key_Down) grid.moveCurrentIndexDown()
                    else return
                    event.accepted = true
                }
            }
        }
    }
}
