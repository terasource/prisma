// Prizma's look for KWin's Alt+Tab. KWin keeps the keys, the order and the choice; this only draws them.
import QtQuick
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
            y: tabBox.screenGeometry.y + (tabBox.screenGeometry.height - sheet.height) / 2
            onSceneGraphError: () => {} // Otherwise a graphics reset would end KWin's Qt.

            mainItem: FocusScope {
                id: sheet
                focus: true
                readonly property int count: grid.count
                // As wide a row as fits, but never one lonely window in a second row of many.
                readonly property int most: Math.max(1, Math.floor((tabBox.screenGeometry.width * 0.92 - 36) / grid.cellWidth))
                readonly property int columns: count <= most ? Math.max(1, count) : Math.min(most, Math.ceil(count / Math.ceil(count / most)))
                readonly property int rows: Math.max(1, Math.ceil(count / columns))
                width: Math.max(grid.cellWidth, columns * grid.cellWidth) + 36
                height: Math.min(rows, Math.max(1, Math.floor((tabBox.screenGeometry.height * 0.84 - 36) / grid.cellHeight))) * grid.cellHeight + 36

                Rectangle { anchors.fill: parent; radius: 34; color: "#000000"; border { width: 1; color: "#1c1c1e" } }

                GridView {
                    id: grid
                    anchors.fill: parent
                    anchors.margins: 18
                    clip: true
                    focus: true
                    model: tabBox.model
                    currentIndex: tabBox.currentIndex
                    cellWidth: 250
                    cellHeight: Math.round(238 * tabBox.screenGeometry.height / Math.max(1, tabBox.screenGeometry.width)) + 66
                    keyNavigationWraps: true
                    highlightMoveDuration: 0
                    onCurrentIndexChanged: tabBox.currentIndex = currentIndex

                    delegate: MouseArea {
                        id: cell
                        required property var model
                        required property int index
                        readonly property bool chosen: GridView.isCurrentItem
                        width: grid.cellWidth
                        height: grid.cellHeight
                        hoverEnabled: true
                        Accessible.name: model.caption
                        Accessible.role: Accessible.ListItem
                        onClicked: tabBox.model.activate(index)

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 5
                            radius: 20
                            color: cell.chosen ? "#2c2c2e" : cell.containsMouse ? "#1c1c1e" : "transparent"
                            border { width: cell.chosen ? 2 : 0; color: "#f0efea" }
                        }
                        Item {
                            id: picture
                            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: caption.top; margins: 14; bottomMargin: 9 }
                            KWin.WindowThumbnail { anchors.fill: parent; wId: cell.model.windowId }
                        }
                        Rectangle {
                            anchors { right: parent.right; top: parent.top; margins: 17 }
                            width: 24; height: 24
                            radius: 12
                            visible: cell.model.closeable && typeof tabBox.model.close !== "undefined" && (cell.containsMouse || shut.containsMouse)
                            color: shut.containsMouse ? "#ff453a" : "#d9000000"
                            Text { anchors.centerIn: parent; text: "✕"; color: "#ffffff"; font.pixelSize: 11 }
                            MouseArea { id: shut; anchors.fill: parent; hoverEnabled: true; onClicked: tabBox.model.close(cell.index) }
                        }
                        Item {
                            id: caption
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 17; rightMargin: 15; bottomMargin: 14 }
                            height: 24
                            Kirigami.Icon { id: badge; width: 24; height: 24; source: cell.model.icon }
                            Text {
                                anchors { left: badge.right; leftMargin: 9; right: parent.right; verticalCenter: badge.verticalCenter }
                                text: cell.model.caption
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                color: cell.chosen ? "#ffffff" : "#a5a5aa"
                                font { family: "Inter Variable"; pixelSize: 13; weight: Font.DemiBold }
                            }
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    visible: grid.count === 0
                    text: Qt.locale().name.startsWith("tr") ? "Açık pencere yok" : "No open windows"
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
