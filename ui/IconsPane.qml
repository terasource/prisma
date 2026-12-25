pragma ComponentBehavior: Bound
import QtQuick
import "Language.js" as Language
import "Tones.js" as Tones
import QtQuick.Controls
import QtQuick.Layouts

// How icons are drawn, for all of them at once or one by one.
ColumnLayout {
    id: page
    required property var panel
    readonly property string spot: panel.iconSpot
    readonly property bool program: spot.startsWith("app:")
    readonly property var choice: panel.iconChoices[spot] ?? ({})
    readonly property var apps: Array.from(desktop.launcherPins ?? desktop.favorites?.() ?? []).slice(0, 14)
        .map(app => ({ spot: "app:" + panel.plainAppId(app.id), name: app.name, icon: app.icon }))
    readonly property var spots: [...panel.dockIcons, ...panel.tabIcons, ...apps,
        // An open program that is not pinned, reached from its menu in the dock.
        ...(program && !apps.some(app => app.spot === spot) ? [{ spot, name: panel.iconSpotName, icon: panel.iconSpotIcon }] : [])]
    readonly property var current: spots.find(entry => entry.spot === spot) ?? spots[0]
    readonly property var pictures: Array.from(desktop.knownIcons?.(["folder-download", "folder", "folder-music", "folder-pictures", "user-trash", "accessories-text-editor",
        "accessories-notes", "knotes", "accessories-calculator", "calendar", "office-calendar", "internet-web-browser", "mail-client", "multimedia-player", "multimedia-volume-control",
        "preferences-desktop-sound", "battery", "weather-clear", "weather-few-clouds", "preferences-system", "system-file-manager", "camera-photo", "phone", "applications-games",
        "utilities-terminal", "emblem-favorite", "face-smile", "starred"]) ?? [])
    spacing: 9

    function change(values) { panel.setIcon(spot, Object.assign({}, choice, values)) }

    component Label: Text {
        color: "#8e8e93"
        font { family: page.panel.typeface; pixelSize: 11; weight: Font.Medium }
    }
    component Styles: SegmentRow {
        Layout.fillWidth: true
        implicitHeight: 32
    }
    function styles(prefix) {
        return [{ value: "line", name: prefix + "line", label: Language.text("Çizgi") }, { value: "color", name: prefix + "color", label: Language.text("Renkli") },
            { value: "tile", name: prefix + "tile", label: Language.text("Kutu") }]
    }

    SectionHeading {
        panel: page.panel
        title: Language.text("İkonlar")
        Layout.fillWidth: true
        PanelButton {
            objectName: "iconsReset"
            visible: Object.keys(page.panel.iconChoices).length > 0
            Layout.preferredHeight: 29
            text: Language.text("Hepsini sıfırla")
            onClicked: page.panel.iconChoices = ({})
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 9
        Label { text: Language.text("Dock"); Layout.preferredWidth: 56 }
        Styles { options: page.styles("dockStyle-"); chosen: page.panel.dockIconStyle; onPicked: value => page.panel.dockIconStyle = value }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 9
        Label { text: Language.text("Sekmeler"); Layout.preferredWidth: 56 }
        Styles { options: page.styles("tabStyle-"); chosen: page.panel.tabIconStyle; onPicked: value => page.panel.tabIconStyle = value }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        GridView {
            id: grid
            objectName: "iconSpots"
            anchors.fill: parent
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            cellWidth: Math.floor(width / 6)
            cellHeight: 62
            model: page.spots
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Button {
                id: cell
                required property var modelData
                readonly property bool chosen: modelData.spot === page.current.spot
                objectName: "iconSpot-" + modelData.spot
                width: grid.cellWidth - 5
                height: 57
                padding: 0
                hoverEnabled: true
                Accessible.name: modelData.name
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: page.panel.iconSpot = modelData.spot
                background: Rectangle {
                    radius: 14
                    color: cell.chosen ? "#333336" : cell.hovered ? "#262628" : "#1c1c1e"
                    border { width: cell.chosen || cell.visualFocus ? 1.5 : 0; color: "#f0efea" }
                }
                contentItem: Item {
                    Glyph {
                        visible: !cell.modelData.icon
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 11 }
                        width: 21; height: 21
                        panel: page.panel
                        spot: cell.modelData.spot
                        name: cell.modelData.symbol ?? ""
                    }
                    Image {
                        visible: !!cell.modelData.icon
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 7 }
                        width: 28; height: 28
                        sourceSize: Qt.size(84, 84)
                        source: visible ? "image://desktop-icons/app/" + (page.panel.iconChoices[cell.modelData.spot]?.picture ?? cell.modelData.icon) : ""
                    }
                    Label {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 4; rightMargin: 4; bottomMargin: 6 }
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        font.pixelSize: 9
                        color: cell.chosen ? "#f5f5f7" : "#8e8e93"
                        text: cell.modelData.name
                    }
                }
            }
        }
        ListFade { list: grid; parent: grid; z: 2 }
    }

    PanelCard {
        Layout.fillWidth: true
        Layout.preferredHeight: editor.implicitHeight + 24
        radius: 18
        ColumnLayout {
            id: editor
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 9
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Label { objectName: "iconName"; Layout.fillWidth: true; text: page.current.name; color: "#f5f5f7"; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight }
                Repeater {
                    model: page.program ? [] : page.styles("iconStyle-")
                    PanelButton {
                        required property var modelData
                        objectName: modelData.name
                        Layout.preferredHeight: 27
                        ground: "#333336"
                        fontSize: 11
                        text: modelData.label
                        selected: !page.choice.picture && (page.choice.style ?? (page.spot.startsWith("tab-") ? page.panel.tabIconStyle : page.panel.dockIconStyle)) === modelData.value
                        onClicked: page.change({ style: modelData.value, picture: undefined })
                    }
                }
                PanelButton {
                    objectName: "iconReset"
                    Layout.preferredHeight: 27
                    ground: "#333336"
                    fontSize: 11
                    enabled: Object.keys(page.choice).length > 0
                    text: Language.text("İlk hali")
                    onClicked: page.panel.setIcon(page.spot, null)
                }
            }
            Row {
                visible: !page.program
                spacing: 8
                Repeater {
                    model: Tones.choices
                    Rectangle {
                        id: dot
                        required property string modelData
                        required property int index
                        objectName: "iconTone" + index
                        width: 24; height: 24; radius: 12
                        color: modelData
                        border { width: page.choice.tone === modelData ? 3 : 0; color: "#ffffff" }
                        Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; visible: page.choice.tone === dot.modelData; color: dot.index === 10 ? "#141416" : "#ffffff" }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.change({ tone: dot.modelData, picture: undefined })
                        }
                    }
                }
            }
            component Strip: ListView {
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                orientation: ListView.Horizontal
                spacing: 5
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                WheelHandler {
                    onWheel: event => { const strip = parent; strip.contentX = Math.max(0, Math.min(strip.contentWidth - strip.width, strip.contentX - event.angleDelta.y / 2)) }
                }
            }
            Strip {
                objectName: "iconSymbols"
                visible: !page.program
                model: Tones.symbols
                delegate: PanelButton {
                    required property string modelData
                    objectName: "iconSymbol-" + modelData
                    width: 34; height: 34
                    iconOnly: true
                    tipEnabled: false
                    iconSize: 18
                    symbol: modelData
                    text: modelData
                    soft: true
                    selected: !page.choice.picture && (page.choice.symbol ?? page.current.symbol) === modelData
                    iconInk: Tones.of(modelData)
                    onClicked: page.change({ symbol: modelData, picture: undefined })
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 7
                PanelButton {
                    objectName: "iconPicture"
                    Layout.preferredHeight: 32
                    ground: "#333336"
                    symbol: "picture"
                    iconSize: 15
                    iconInk: Tones.of("picture")
                    text: Language.text("Resim seç")
                    onClicked: page.panel.pickIcon(page.spot)
                }
                Strip {
                    model: page.pictures
                    delegate: Button {
                        id: ready
                        required property string modelData
                        width: 34; height: 34
                        padding: 3
                        hoverEnabled: true
                        Accessible.name: modelData
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        onClicked: page.change({ picture: modelData })
                        background: Rectangle { radius: 10; color: page.choice.picture === ready.modelData ? "#4a4a4e" : ready.hovered ? "#333336" : "transparent" }
                        contentItem: Image { sourceSize: Qt.size(84, 84); fillMode: Image.PreserveAspectFit; source: "image://desktop-icons/app/" + ready.modelData }
                    }
                }
            }
        }
    }
}
