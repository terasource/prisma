pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "ViewPresence.js" as ViewPresence
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    property var dismiss: () => { panel.mode = "" }
    readonly property var source: panel.downloads
    readonly property var videoSource: panel.videoDownload ?? null
    readonly property bool videoAvailable: videoSource?.available === true
    property bool showVideo: false
    onVideoAvailableChanged: if (!videoAvailable) showVideo = false
    spacing: 9
    Component.onCompleted: if (source) ViewPresence.acquire(source, "watching")
    Component.onDestruction: if (source) ViewPresence.release(source, "watching")

    function describe(entry) {
        const at = new Date(entry.at)
        const today = Qt.formatDate(at, "yyyyMMdd") === Qt.formatDate(panel.clock, "yyyyMMdd")
        return [entry.folder ? Language.text("Klasör") : Language.locale().formattedDataSize(entry.size, 1),
            today ? Qt.formatTime(at, "HH:mm") : Language.locale().toString(at, "d MMM")].join(" · ")
    }

    SectionHeading {
        panel: page.panel
        title: Language.text("İndirilenler")
        Layout.fillWidth: true
        PanelButton {
            objectName: "downloadsVideoTab"
            Layout.preferredHeight: 27
            visible: page.videoAvailable
            selected: page.showVideo
            hasIndicator: page.videoSource?.busy === true
            text: page.showVideo ? Language.text("Dosyalar") : Language.text("Video indir")
            symbol: page.showVideo ? "folder" : "download"
            iconSize: 13
            accent: page.panel.accent
            onClicked: page.showVideo = !page.showVideo
        }
        PanelButton {
            objectName: "downloadsFolder"
            Layout.preferredHeight: 27
            text: Language.text("Klasörü aç")
            symbol: "folder"
            iconSize: 13
            accent: page.panel.accent
            onClicked: if (page.source.openFolder()) page.dismiss()
        }
    }

    Loader {
        Layout.fillWidth: true
        Layout.fillHeight: true
        active: page.showVideo && page.videoAvailable
        visible: active
        sourceComponent: VideoDownloadPane { panel: page.panel; source: page.videoSource }
    }

    Item {
        visible: !page.showVideo
        Layout.fillWidth: true
        Layout.fillHeight: true
        GridView {
            id: grid
            objectName: "downloadsGrid"
            anchors.fill: parent
            clip: true
            cellWidth: Math.floor(width / 3)
            cellHeight: 122
            boundsBehavior: Flickable.StopAtBounds
            model: page.source?.entries ?? []
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Item {
                id: cell
                required property var modelData
                required property int index
                width: grid.cellWidth
                height: grid.cellHeight
                ItemDelegate {
                    id: file
                    objectName: "download" + cell.index
                    anchors.fill: parent
                    anchors.margins: 3
                    padding: 0
                    hoverEnabled: true
                    Accessible.name: cell.modelData.name
                    onClicked: if (page.source.open(cell.modelData.path)) page.dismiss()
                        else page.panel.report(Language.text("Dosya açılamadı."))
                    background: PanelCard { radius: Look.corner(10); hovered: file.hovered; pressed: file.down; focused: file.activeFocus }
                    Drag.active: carry.active
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction
                    Drag.mimeData: ({ "text/uri-list": cell.modelData.url + "\r\n" })
                    Drag.hotSpot: Qt.point(20, 20)
                    DragHandler { id: carry; target: null }
                    PanelToolTip { parent: file; text: cell.modelData.name; visible: file.hovered && !file.down && !carry.active }
                    contentItem: Item {
                        Item {
                            id: preview
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 7 }
                            height: 62
                            Image {
                                id: picture
                                anchors.fill: parent
                                asynchronous: true
                                fillMode: Image.PreserveAspectFit
                                sourceSize: Qt.size(240, 180)
                                source: cell.modelData.picture ? cell.modelData.url : ""
                            }
                            Image {
                                anchors.centerIn: parent
                                width: 42; height: 42
                                visible: picture.status !== Image.Ready
                                sourceSize: Qt.size(96, 96)
                                source: "image://desktop-icons/app/" + cell.modelData.icon
                            }
                        }
                        Text {
                            id: name
                            anchors { left: parent.left; right: parent.right; top: preview.bottom; topMargin: 6; leftMargin: 7; rightMargin: 7 }
                            horizontalAlignment: Text.AlignHCenter
                            text: cell.modelData.name
                            textFormat: Text.PlainText
                            elide: Text.ElideMiddle
                            maximumLineCount: 1
                            color: page.panel.ink
                            font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
                        }
                        Text {
                            anchors { left: parent.left; right: parent.right; top: name.bottom; topMargin: 2 }
                            horizontalAlignment: Text.AlignHCenter
                            text: page.describe(cell.modelData)
                            color: page.panel.muted
                            font { family: page.panel.typeface; pixelSize: Look.type(9) }
                        }
                    }
                }
                PanelButton {
                    objectName: "downloadTrash" + cell.index
                    anchors { right: parent.right; top: parent.top; margins: 7 }
                    width: 25; height: 25
                    visible: file.hovered || hovered || activeFocus
                    quiet: false
                    iconOnly: true
                    iconSize: 12
                    symbol: "trash"
                    text: Language.text("Çöpe at")
                    accent: page.panel.accent
                    onClicked: if (!page.source.trash(cell.modelData.path)) page.panel.report(Language.text("Dosya çöpe atılamadı."))
                }
            }
        }
        ListFade { list: grid; parent: grid; z: 2 }
        EmptyState {
            anchors.centerIn: parent
            visible: grid.count === 0
            symbol: "download"
            title: Language.text("İndirilen dosya yok.")
        }
    }
    Text {
        visible: !page.showVideo
        Layout.fillWidth: true
        elide: Text.ElideRight
        text: page.panel.statusText || Language.text("Dosyayı sürükleyip bir pencereye ya da alt bar ikonuna bırakabilirsin.")
        color: page.panel.statusText ? "#ffd0bc" : page.panel.muted
        font { family: page.panel.typeface; pixelSize: Look.type(10) }
    }
}
