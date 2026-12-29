// Prizma's look for KWin's Alt+Tab: the island unfolds from the top edge with every window on a card.
// KWin keeps the keys, the order and the choice; this only draws them.
import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import org.kde.kwin as KWin
import org.kde.plasma.core as PlasmaCore

KWin.TabBoxSwitcher {
    id: tabBox
    // The theme. Prizma writes its own over this line; as it stands it is Klasik.
    readonly property var look: ({"ground":"#000000","tones":["#1c1c1e"],"edges":[],"underline":false,"cut":false,"light":true,"chosen":"#f0efea","chosenEdge":"","chosenInk":"#141416","quiet":"#8e8e93","outer":34,"inner":20,"family":"Inter Variable","heavy":700})

    Instantiator {
        active: tabBox.visible
        delegate: PlasmaCore.Dialog {
            location: PlasmaCore.Types.Floating
            visible: true
            backgroundHints: PlasmaCore.Dialog.NoBackground
            flags: Qt.ToolTip | Qt.X11BypassWindowManagerHint
            x: tabBox.screenGeometry.x + (tabBox.screenGeometry.width - sheet.width) / 2
            y: tabBox.screenGeometry.y + (sheet.carousel ? (tabBox.screenGeometry.height - sheet.height) / 2 : 0)
            onSceneGraphError: () => {} // Otherwise a graphics reset would end KWin's Qt.

            mainItem: FocusScope {
                id: sheet
                focus: true
                readonly property int count: grid.count
                readonly property bool carousel: tabBox.look.carousel === true
                readonly property int side: 20
                readonly property int band: 58
                readonly property bool turkish: Qt.locale().name.startsWith("tr")
                // As wide a row as fits, but never one lonely window in a second row of many.
                readonly property int most: Math.max(1, Math.floor((tabBox.screenGeometry.width * 0.92 - 2 * side) / grid.cellWidth))
                readonly property int columns: count <= most ? Math.max(1, count) : Math.min(most, Math.ceil(count / Math.ceil(count / most)))
                readonly property int rows: carousel ? 1 : Math.max(1, Math.ceil(count / columns))
                readonly property int shownRows: Math.min(rows, Math.max(1, Math.floor((tabBox.screenGeometry.height * 0.86 - band - side) / grid.cellHeight)))
                width: carousel ? tabBox.screenGeometry.width
                    : Math.max(440, columns * grid.cellWidth + 2 * side)
                height: carousel ? tabBox.screenGeometry.height : shownRows * grid.cellHeight + band + side - 4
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

                Rectangle {
                    anchors.fill: parent
                    topLeftRadius: 0
                    topRightRadius: 0
                    bottomLeftRadius: sheet.carousel ? 0 : tabBox.look.outer; bottomRightRadius: bottomLeftRadius
                    // Dim only the target output while the existing KWin tabbox is open.
                    // No independent overlay, shortcut or input handler is introduced.
                    color: sheet.carousel ? "#88000000" : tabBox.look.ground
                }
                Shape {
                    anchors.fill: parent
                    visible: !sheet.carousel && tabBox.look.light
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
                        PathRectangle {
                            width: sheet.width; height: sheet.height
                            topLeftRadius: sheet.carousel ? tabBox.look.outer : 0
                            topRightRadius: topLeftRadius
                            bottomLeftRadius: tabBox.look.outer; bottomRightRadius: tabBox.look.outer
                        }
                    }
                    Pool { fx: 0.1; fy: 0 }
                    Pool { fx: 0.95; fy: 1.05; strength: 0.85 }
                }

                // The band names the chosen window.
                Row {
                    anchors { left: parent.left; leftMargin: sheet.side + 8; top: parent.top }
                    height: sheet.band
                    visible: !sheet.carousel
                    spacing: 12
                    Kirigami.Icon { anchors.verticalCenter: parent.verticalCenter; width: 30; height: 30; source: grid.currentItem?.model.icon ?? "" }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, sheet.width - 2 * sheet.side - 66 - tally.width)
                        text: grid.currentItem?.title ?? ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: "#ffffff"
                        font { family: tabBox.look.family; pixelSize: 17; weight: tabBox.look.heavy; letterSpacing: -0.2 }
                    }
                }
                Text {
                    id: tally
                    anchors { right: parent.right; rightMargin: sheet.side + 8 }
                    height: sheet.band
                    verticalAlignment: Text.AlignVCenter
                    visible: !sheet.carousel && grid.count > 0
                    text: (grid.currentIndex + 1) + " / " + grid.count
                    color: tabBox.look.light ? "#c5c5ca" : tabBox.look.quiet
                    font { family: tabBox.look.family; pixelSize: 13; weight: Font.DemiBold; features: ({ "tnum": 1 }) }
                }

                GridView {
                    id: grid
                    x: (sheet.width - width) / 2
                    y: sheet.carousel ? (sheet.height - height) / 2 : sheet.band
                    width: sheet.carousel ? sheet.width : sheet.columns * cellWidth
                    height: sheet.shownRows * cellHeight
                    clip: true
                    focus: true
                    model: tabBox.model
                    currentIndex: tabBox.currentIndex
                    cellWidth: sheet.carousel ? Math.max(1, Math.round(tabBox.screenGeometry.width * 0.425)) : 262
                    cellHeight: pictureHeight + 68
                    readonly property int pictureHeight: Math.max(1, Math.round((sheet.carousel ? cellWidth - 24 : 238)
                        * tabBox.screenGeometry.height / Math.max(1, tabBox.screenGeometry.width)))
                    // The same model and delegates are retained; strict highlight
                    // range makes even the first and last item land in the center.
                    flow: sheet.carousel ? GridView.FlowTopToBottom : GridView.FlowLeftToRight
                    highlightRangeMode: sheet.carousel ? GridView.StrictlyEnforceRange : GridView.NoHighlightRange
                    preferredHighlightBegin: sheet.carousel ? (width - cellWidth) / 2 : 0
                    preferredHighlightEnd: sheet.carousel ? preferredHighlightBegin + cellWidth : height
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
                        readonly property color tone: tabBox.look.tones[index % tabBox.look.tones.length]
                        readonly property color ground: chosen
                            ? (sheet.carousel ? Qt.tint(tone, Qt.alpha(sheet.hue, 0.55)) : tabBox.look.chosen)
                            : containsMouse ? Qt.tint(tone, "#1affffff") : tone
                        readonly property string edge: chosen
                            ? (sheet.carousel ? tabBox.look.chosenEdge || tabBox.look.chosen : tabBox.look.chosenEdge)
                            : tabBox.look.edges.length ? tabBox.look.edges[index % tabBox.look.edges.length] : ""
                        width: grid.cellWidth
                        height: grid.cellHeight
                        scale: sheet.carousel && !chosen ? 0.72 : 1
                        transformOrigin: Item.Center
                        hoverEnabled: true
                        Accessible.name: full
                        Accessible.role: Accessible.ListItem
                        Accessible.selected: chosen
                        onClicked: tabBox.model.activate(index)

                        Rectangle { id: card; anchors.fill: parent; anchors.margins: 5; radius: tabBox.look.inner; color: cell.ground }
                        Item {
                            id: picture
                            anchors { left: card.left; right: card.right; top: card.top; margins: 7; topMargin: sheet.carousel ? 48 : 7 }
                            height: grid.pictureHeight
                            clip: true
                            Rectangle { anchors.fill: parent; color: cell.chosen ? Qt.darker(cell.ground, 1.12) : "#0c0c0e" }
                            // As large as it takes to leave no bars; what is too much falls off below and at the sides.
                            KWin.WindowThumbnail {
                                id: live
                                readonly property real aspect: client && client.height > 0 ? client.width / client.height : parent.width / parent.height
                                readonly property bool wide: aspect > parent.width / parent.height
                                width: wide ? parent.height * aspect : parent.width
                                height: wide ? parent.height : parent.width / aspect
                                x: (parent.width - width) / 2
                                wId: cell.model.windowId
                            }
                            // The frame has the card's colour and gives the picture its round corners.
                            Rectangle { anchors { fill: parent; margins: -6 } color: "transparent"; radius: tabBox.look.inner; border { width: 7; color: cell.ground } }
                        }
                        Kirigami.Icon {
                            id: badge
                            anchors { left: card.left; leftMargin: 12; top: sheet.carousel ? card.top : undefined; topMargin: 10; bottom: sheet.carousel ? undefined : card.bottom; bottomMargin: 10 }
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
                                color: cell.chosen && !sheet.carousel ? tabBox.look.chosenInk : "#f5f5f7"
                                font { family: tabBox.look.family; pixelSize: 13; weight: Font.DemiBold }
                            }
                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: cell.program
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                color: cell.chosen && !sheet.carousel ? Qt.alpha(tabBox.look.chosenInk, 0.72) : tabBox.look.quiet
                                font { family: tabBox.look.family; pixelSize: 11; weight: Font.Medium }
                            }
                        }
                        // The line around a card, or below it.
                        Rectangle {
                            visible: cell.edge !== "" && !tabBox.look.underline
                            anchors.fill: card
                            radius: tabBox.look.inner
                            color: "transparent"
                            border { width: cell.chosen ? 2 : 1; color: cell.edge || "transparent" }
                        }
                        Rectangle {
                            visible: tabBox.look.underline
                            anchors { left: card.left; right: card.right; bottom: card.bottom }
                            height: cell.chosen ? 3 : 1
                            color: cell.edge || "transparent"
                        }
                        Item {
                            visible: tabBox.look.cut
                            anchors { right: card.right; bottom: card.bottom }
                            width: 14; height: 14
                            clip: true
                            Rectangle { width: 19.8; height: 19.8; x: 4.1; y: 4.1; rotation: 45; antialiasing: true; color: tabBox.look.ground }
                        }
                        Rectangle {
                            anchors { right: card.right; top: sheet.carousel ? picture.top : card.top; margins: 12 }
                            width: 24; height: 24
                            radius: Math.min(12, tabBox.look.inner)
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
                    color: tabBox.look.quiet
                    font { family: tabBox.look.family; pixelSize: 14; weight: Font.DemiBold }
                }
                Keys.onPressed: event => {
                    if (sheet.carousel && grid.count > 0) {
                        const step = event.key === Qt.Key_Left || event.key === Qt.Key_Up ? -1
                            : event.key === Qt.Key_Right || event.key === Qt.Key_Down ? 1 : 0
                        if (!step) return
                        grid.currentIndex = (grid.currentIndex + step + grid.count) % grid.count
                        event.accepted = true
                        return
                    }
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
