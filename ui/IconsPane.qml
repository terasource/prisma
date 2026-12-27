pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "Tones.js" as Tones
import "Packs.js" as Packs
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
        color: Look.quiet
        font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
    }
    // "packs" dresses all icons of a place at once, "single" changes one.
    property bool single: panel.iconSingle
    property string target: "dock"
    readonly property var themes: Array.from(panel.iconPacks?.packs ?? [])
    readonly property var packs: (target === "app" ? [{ id: "", name: Language.text("Kendi ikonları") }]
        : Packs.drawn.map(entry => ({ id: entry[0], name: Language.text(entry[1]) }))).concat(themes)
    readonly property string wornPack: target === "app" ? panel.appIconPack : target === "tab" ? panel.tabIconStyle : panel.dockIconStyle
    function wear(id) { panel.wearIcons(target, id) }

    SectionHeading {
        panel: page.panel
        title: Language.text("İkonlar")
        Layout.fillWidth: true
        PanelButton {
            objectName: "iconsReset"
            visible: page.single && Object.keys(page.panel.iconChoices).length > 0
            Layout.preferredHeight: 29
            text: Language.text("Hepsini sıfırla")
            onClicked: page.panel.iconChoices = ({})
        }
    }
    SegmentRow {
        Layout.fillWidth: true
        implicitHeight: 34
        options: [{ value: false, name: "iconPacksTab", label: Language.text("Paketler") }, { value: true, name: "iconSingleTab", label: Language.text("Tek tek") }]
        chosen: page.single
        onPicked: value => page.panel.iconSingle = value
    }
    RowLayout {
        visible: !page.single
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: [["dock", Language.text("Alt bar bilgileri")], ["tab", Language.text("Sekmeler")], ["app", Language.text("Uygulamalar")]]
            PanelButton {
                required property var modelData
                objectName: "iconTarget-" + modelData[0]
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                soft: true
                text: modelData[1]
                selected: page.target === modelData[0]
                onClicked: page.target = modelData[0]
            }
        }
    }
    Item {
        visible: !page.single
        Layout.fillWidth: true
        Layout.fillHeight: true
        GridView {
            id: packGrid
            objectName: "iconPacks"
            anchors.fill: parent
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            cellWidth: Math.floor(width / 3)
            cellHeight: 78
            model: page.single ? [] : page.packs
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Button {
                id: pack
                required property var modelData
                readonly property bool worn: page.wornPack === modelData.id
                objectName: "iconPack-" + modelData.id
                width: packGrid.cellWidth - 7
                height: 71
                padding: 0
                hoverEnabled: true
                Accessible.name: modelData.name
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: page.wear(modelData.id)
                background: Rectangle {
                    radius: Look.cardRadius
                    color: pack.worn ? Look.chip : pack.hovered ? Look.raised : Look.card
                    border { width: pack.worn || pack.visualFocus ? 1.8 : 0; color: "#f0efea" }
                }
                contentItem: Item {
                    Row {
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 13 }
                        spacing: page.target === "app" ? 7 : 12
                        Repeater {
                            model: page.target === "app" ? page.apps.slice(0, 3) : ["download", "note", "volume", "globe"]
                            Item {
                                id: sample
                                required property var modelData
                                width: page.target === "app" ? 28 : 18; height: page.target === "app" ? 28 : 18
                                Glyph {
                                    visible: page.target !== "app"
                                    anchors.fill: parent
                                    panel: page.panel
                                    worn: pack.modelData.id || "line"
                                    name: page.target === "app" ? "" : sample.modelData
                                }
                                Image {
                                    visible: page.target === "app"
                                    anchors.fill: parent
                                    sourceSize: Qt.size(84, 84)
                                    source: visible ? "image://desktop-icons/app/" + (page.panel.packIcon(pack.modelData.id, [sample.modelData.icon, sample.modelData.spot.slice(4)]) || sample.modelData.icon) : ""
                                }
                            }
                        }
                    }
                    Label {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 8; rightMargin: 8; bottomMargin: 8 }
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        color: pack.worn ? "#f5f5f7" : Look.soft
                        text: pack.modelData.name
                    }
                    PanelButton {
                        objectName: "iconPackRemove"
                        visible: pack.modelData.imported === true && (pack.hovered || activeFocus)
                        anchors { right: parent.right; top: parent.top; margins: 3 }
                        width: 24; height: 24
                        iconOnly: true
                        iconSize: 12
                        symbol: "trash"
                        text: Language.text("Paketi sil")
                        onClicked: page.panel.dropPack(pack.modelData.id)
                    }
                }
            }
        }
        ListFade { list: packGrid; parent: packGrid; z: 2 }
    }
    RowLayout {
        visible: !page.single
        Layout.fillWidth: true
        spacing: 7
        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: page.panel.iconPacks?.busy ? Language.text("Paket açılıyor…") : Language.text("Kendi paketin: ikon teması ya da resim klasörü")
        }
        PanelButton { objectName: "packArchive"; Layout.preferredHeight: 32; enabled: !!page.panel.iconPacks && !page.panel.iconPacks.busy; symbol: "download"; iconSize: 14; text: Language.text("Arşivden"); onClicked: page.panel.bringPack(false, page.target) }
        PanelButton { objectName: "packFolder"; Layout.preferredHeight: 32; enabled: !!page.panel.iconPacks && !page.panel.iconPacks.busy; symbol: "folder"; iconSize: 14; text: Language.text("Klasörden"); onClicked: page.panel.bringPack(true, page.target) }
    }

    Item {
        visible: page.single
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
                    radius: Look.corner(14)
                    color: cell.chosen ? Look.chip : cell.hovered ? Look.raised : Look.card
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
                        font.pixelSize: Look.type(9)
                        color: cell.chosen ? "#f5f5f7" : Look.quiet
                        text: cell.modelData.name
                    }
                }
            }
        }
        ListFade { list: grid; parent: grid; z: 2 }
    }

    PanelCard {
        visible: page.single
        Layout.fillWidth: true
        Layout.preferredHeight: editor.implicitHeight + 24
        radius: Look.corner(18)
        ColumnLayout {
            id: editor
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 9
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Label { objectName: "iconName"; Layout.fillWidth: true; text: page.current.name; color: "#f5f5f7"; font.pixelSize: Look.type(13); font.weight: Font.DemiBold; elide: Text.ElideRight }
                PanelButton {
                    objectName: "iconReset"
                    Layout.preferredHeight: 27
                    ground: Look.chip
                    fontSize: 11
                    enabled: Object.keys(page.choice).length > 0
                    text: Language.text("İlk hali")
                    onClicked: page.panel.setIcon(page.spot, null)
                }
            }
            Strip {
                objectName: "iconStyles"
                visible: !page.program
                model: Packs.drawn
                delegate: Button {
                    id: style
                    required property var modelData
                    objectName: "iconStyle-" + modelData[0]
                    width: 38; height: 34
                    padding: 0
                    hoverEnabled: true
                    Accessible.name: Language.text(modelData[1])
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: page.change({ style: modelData[0], picture: undefined })
                    background: Rectangle { radius: Look.corner(11); color: page.choice.style === style.modelData[0] ? "#4a4a4e" : style.hovered ? Look.chip : "transparent" }
                    contentItem: Item { Glyph { anchors.centerIn: parent; width: 18; height: 18; panel: page.panel; worn: style.modelData[0]; name: page.choice.symbol ?? page.current.symbol ?? "" } }
                }
            }
            Row {
                visible: !page.program
                spacing: Look.gap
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
                    ground: Look.chip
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
                        background: Rectangle { radius: Look.corner(10); color: page.choice.picture === ready.modelData ? "#4a4a4e" : ready.hovered ? Look.chip : "transparent" }
                        contentItem: Image { sourceSize: Qt.size(84, 84); fillMode: Image.PreserveAspectFit; source: "image://desktop-icons/app/" + ready.modelData }
                    }
                }
            }
        }
    }
}
