pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "Tones.js" as Tones
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: controls
    required property var panel
    property bool dockHosted: false
    property var navigate: (name, centered) => panel.toggle(name, centered)
    property var dismiss: () => { panel.mode = "" }
    readonly property var deviceState: panel.session.devices ?? ({})
    readonly property bool ringLayout: panel.controlsRingLevels ?? Look.dialLevels
    readonly property bool refractStructure: Look.refractLayout
    readonly property bool compactLayout: (panel.controlsSmoothLayout ?? (Look.smoothStructure && !ringLayout))
        || Look.cloneLayout && !ringLayout && (width < 320 || Look.get("textSize") > 100)
    // The explicit Smooth layout provides a dock-local 2×2 control header,
    // two full-width levels and a dense action grid, independently of theme.
    // Keep the original notch/page geometry and manually requested rings.
    readonly property bool referenceLayout: dockHosted && Look.layoutId === "smooth" && compactLayout
    property bool smoothPowerExpanded: false
    onReferenceLayoutChanged: smoothPowerExpanded = false
    readonly property var islandSettings: panel.islandOnly && typeof desktop !== "undefined"
        && typeof desktop.systemSettingsCommands === "function" ? (desktop.systemSettingsCommands() ?? []) : []
    function openIslandSetting(id) {
        if (!panel.presentationMode && islandSettings.some(entry => entry.id === id)) {
            if (desktop.openSystemSettings(id)) dismiss()
            else panel.report(Language.text("Sistem ayarı açılamadı."))
        }
    }
    readonly property bool cloneLayout: Look.cloneLayout && !ringLayout && !compactLayout
    // Dock-hosted Refract already has a popup ScrollView. The top notch
    // needs its own viewport when the screen clamps the requested tall page.
    readonly property bool scrollLayout: Look.cloneLayout || (!dockHosted && refractStructure)
    implicitWidth: body.implicitWidth
    implicitHeight: body.implicitHeight
    function revealFocusedControl(item) {
        if (!scrollLayout || !item?.activeFocus) return
        // Handles nested segment choices, sliders and tiles through one focus
        // owner. Popups and controls elsewhere in the window do not scroll us.
        let ancestor = item.parent
        while (ancestor && ancestor !== body) ancestor = ancestor.parent
        if (ancestor !== body) return
        const y = item.mapToItem(body, 0, 0).y
        if (y < cloneScroll.contentY) cloneScroll.contentY = y
        else if (y + item.height > cloneScroll.contentY + cloneScroll.height)
            cloneScroll.contentY = Math.min(Math.max(0, cloneScroll.contentHeight - cloneScroll.height), y + item.height - cloneScroll.height)
    }
    Connections {
        target: controls.Window.window
        function onActiveFocusItemChanged() {
            controls.revealFocusedControl(controls.Window.window?.activeFocusItem)
        }
    }
    Flickable {
        id: cloneScroll
        objectName: "cloneControlsScroll"
        anchors.fill: parent
        visible: controls.scrollLayout
        clip: true
        contentWidth: width
        contentHeight: body.height
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
    }

    function refreshDevices() {
        if (panel.session.refreshDevices)
            panel.session.refreshDevices()
    }
    readonly property var actions: typeof prizmaQuick === "undefined" ? null : prizmaQuick
    Component.onCompleted: { refreshDevices(); actions?.refresh() }
    Timer { interval: 4500; running: controls.visible; repeat: true; onTriggered: { controls.refreshDevices(); controls.actions?.refresh() } }

    // A switch as a tile: its round symbol and its ground take a colour of their own while it is on.
    component Tile: Button {
        id: tile
        property string glyph
        property string detail
        property bool horizontalTile: controls.compactLayout
        readonly property bool centeredTile: controls.refractStructure && !horizontalTile
        property bool active: false
        property color hue: "#0a84ff"
        readonly property bool secondaryStyle: controls.referenceLayout && parent === quickActionGrid
        Layout.fillWidth: true
        Layout.fillHeight: !secondaryStyle
        Layout.preferredWidth: secondaryStyle ? 40 : 90
        Layout.preferredHeight: secondaryStyle ? 52 : controls.refractStructure ? (horizontalTile ? 49 : 58) : -1
        Layout.minimumWidth: 0
        padding: 0
        hoverEnabled: true
        opacity: enabled ? 1 : 0.45
        Accessible.name: text + ", " + detail
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle {
            radius: tile.secondaryStyle ? Look.inset : Look.pebbles ? 24 : (controls.compactLayout || controls.cloneLayout) ? 13 : Look.corner(18)
            color: tile.active && tile.secondaryStyle ? controls.panel.accent
                : controls.referenceLayout && tile.active ? Qt.tint(Look.card, Qt.alpha(controls.panel.accent, 0.30))
                : tile.active && Look.pebbles ? Look.bright : tile.active && Look.smoothPanels ? Qt.alpha(Look.bright, 0.34) : tile.active ? Qt.rgba(tile.hue.r * 0.3 + 0.03, tile.hue.g * 0.3 + 0.03, tile.hue.b * 0.3 + 0.03, 1)
                : tile.down ? Look.chip : tile.hovered ? Look.raised : Look.card
            border.width: tile.visualFocus ? 1.5 : 0
            border.color: "#f2f1ec"
            Behavior on color { ColorAnimation { duration: Look.time(130) } }
        }
        contentItem: Item {
            Rectangle {
                id: disc
                x: (tile.secondaryStyle || tile.centeredTile) ? (parent.width - width) / 2 : controls.cloneLayout ? 7 : 9
                y: tile.secondaryStyle ? 5 : tile.horizontalTile ? (parent.height-height)/2 : controls.refractStructure ? 7 : controls.cloneLayout ? 5 : 8
                width: (tile.secondaryStyle || controls.cloneLayout) ? 22 : 26; height: width
                radius: Look.round(13)
                color: tile.secondaryStyle || Look.pebbles ? "transparent" : controls.referenceLayout && tile.active ? controls.panel.accent : Look.smoothPanels && tile.active ? Look.bright : tile.active ? tile.hue : Look.chip
                SymbolIcon { anchors.centerIn: parent; width: 15; height: 15; name: tile.glyph; ink: tile.secondaryStyle ? (tile.active ? Look.foregroundFor(controls.panel.accent) : Look.ink) : Look.pebbles && tile.active ? "#101013" : tile.active ? Look.foregroundFor(disc.color) : Look.ink }
            }
            Column {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: (tile.secondaryStyle || tile.centeredTile) ? 3 : tile.horizontalTile ? 43 : 10; rightMargin: (tile.secondaryStyle || tile.centeredTile) ? 3 : 6; bottomMargin: tile.secondaryStyle ? 5 : tile.horizontalTile ? (parent.height-height)/2 : controls.cloneLayout ? 4 : 7 }
                Text {
                    width: parent.width
                    text: tile.text
                    elide: Text.ElideRight
                    horizontalAlignment: tile.centeredTile || tile.secondaryStyle ? Text.AlignHCenter : Text.AlignLeft
                    color: tile.secondaryStyle && tile.active ? Look.foregroundFor(controls.panel.accent) : controls.referenceLayout ? Look.ink : Look.pebbles && tile.active ? "#101013" : Look.smoothPanels ? Look.ink : tile.active ? "#f5f5f7" : Look.ink
                    font { family: controls.panel.typeface; pixelSize: tile.secondaryStyle ? Look.type(10) : controls.cloneLayout ? Look.type(11) : Look.bodySize; weight: tile.secondaryStyle ? Font.Medium : Font.DemiBold }
                }
                Text {
                    width: parent.width
                    text: tile.detail
                    visible: !tile.secondaryStyle && !tile.centeredTile
                    elide: Text.ElideRight
                    color: controls.referenceLayout ? Look.quiet : Look.pebbles && tile.active ? "#173b30" : Look.smoothPanels ? Look.quiet : tile.active ? "#c5c5ca" : Look.quiet
                    font { family: controls.panel.typeface; pixelSize: controls.cloneLayout ? Look.type(10) : Look.captionSize; weight: Font.Medium }
                }
            }
        }
    }
    function onOff(on, enabled) { return !enabled ? Language.text("Yok") : on ? Language.text("Açık") : Language.text("Kapalı") }

    ColumnLayout {
        id: body
        parent: controls.scrollLayout ? cloneScroll.contentItem : controls
        width: controls.width
        height: controls.scrollLayout ? implicitHeight : controls.height
        spacing: controls.cloneLayout ? 8 : Look.gap

    BrightnessTarget {
        id: display
        objectName: "brightnessTarget"
        Layout.fillWidth: true
        session: controls.panel.session
        dimmer: controls.panel.nativeShell && controls.actions?.softwareDimmer !== false ? controls.actions : null
        strictHardware: controls.actions?.softwareDimmer === false
    }
    GridLayout {
        columns: controls.refractStructure || controls.ringLayout ? 2 : controls.compactLayout ? 1 : 3
        Layout.fillWidth: true
        Layout.preferredHeight: controls.refractStructure ? (controls.ringLayout ? 126 : 96) + 106 + (controls.panel.nativeShell ? 124 : 62) + 3 * Look.gap : controls.cloneLayout ? 120 : controls.referenceLayout ? 218 : controls.ringLayout ? 278 : controls.compactLayout ? (controls.panel.nativeShell ? 322 : 260) : 166
        Layout.fillHeight: false
        columnSpacing: controls.cloneLayout ? 8 : Look.gap; rowSpacing: controls.cloneLayout ? 8 : Look.gap
        LevelColumn {
            id: brightness
            objectName: "brightnessSlider"
            Layout.row: controls.refractStructure ? (controls.ringLayout ? 0 : 1) : controls.compactLayout ? 1 : 0
            Layout.column: controls.refractStructure && controls.ringLayout ? 1 : 0
            Layout.columnSpan: controls.refractStructure && !controls.ringLayout ? 2 : 1
            dialStyle: controls.ringLayout
            dialCaption: controls.refractStructure ? Language.text("Parlaklık") : ""
            horizontalBar: controls.refractStructure && !controls.ringLayout || controls.compactLayout
            accentOverride: controls.referenceLayout ? controls.panel.accent : "transparent"
            commitOnRelease: !controls.panel.nativeShell || display.strictHardware
            visible: !controls.panel.nativeShell || display.reading >= 0
            Layout.preferredWidth: controls.cloneLayout ? 56 : 64
            Layout.fillWidth: controls.refractStructure || controls.compactLayout || controls.ringLayout
            Layout.preferredHeight: controls.refractStructure ? (controls.ringLayout ? 126 : 48) : controls.cloneLayout ? 120 : controls.ringLayout ? 104 : controls.compactLayout ? 34 : 166
            Layout.fillHeight: true
            symbol: "sun"
            enabled: display.reading >= 0
            from: 1
            reading: display.reading
            Accessible.name: display.controlName
            ToolTip.visible: hovered && display.dimming
            ToolTip.text: Language.text("Ekranı karart")
            onAdjusted: percent => display.adjust(percent)
        }
        LevelColumn {
            objectName: "volumeSlider"
            dialStyle: controls.ringLayout
            dialCaption: controls.refractStructure ? Language.text("Ses çıkışı") : ""
            horizontalBar: controls.refractStructure && !controls.ringLayout || controls.compactLayout
            accentOverride: controls.referenceLayout ? controls.panel.accent : "transparent"
            Layout.row: controls.refractStructure ? 0 : controls.compactLayout ? 2 : 0
            Layout.column: controls.refractStructure || controls.compactLayout || controls.ringLayout && !brightness.visible ? 0 : 1
            Layout.columnSpan: controls.refractStructure && !controls.ringLayout || controls.ringLayout && !brightness.visible ? 2 : 1
            Layout.preferredWidth: controls.cloneLayout ? 56 : 64
            Layout.fillWidth: controls.refractStructure || controls.compactLayout || controls.ringLayout
            Layout.preferredHeight: controls.refractStructure ? (controls.ringLayout ? 126 : 48) : controls.cloneLayout ? 120 : controls.ringLayout ? 104 : controls.compactLayout ? 34 : 166
            Layout.fillHeight: true
            symbol: controls.panel.session.muted ? "muted" : "volume"
            enabled: controls.panel.session.audioReady === true
            reading: controls.panel.session.volume ?? 0
            Accessible.name: Language.text("Ses çıkışı")
            onAdjusted: percent => controls.panel.session.setVolume(percent)
        }
        GridLayout {
            id: deviceTiles
            Layout.row: controls.refractStructure ? (controls.ringLayout ? 1 : 2) : controls.ringLayout ? 1 : 0
            Layout.column: controls.refractStructure || controls.compactLayout || controls.ringLayout ? 0 : 2
            Layout.columnSpan: controls.refractStructure || controls.ringLayout ? 2 : 1
            Layout.preferredHeight: controls.refractStructure ? 106 + (controls.panel.nativeShell ? 124 : 62) : controls.cloneLayout ? 120 : controls.referenceLayout ? 128 : controls.compactLayout ? (controls.panel.nativeShell ? 236 : 174) : 166
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: controls.refractStructure ? 4 : controls.compactLayout ? 2 : controls.panel.nativeShell ? 4 : 3
            columnSpacing: controls.cloneLayout ? 8 : Look.gap
            rowSpacing: controls.cloneLayout ? 8 : Look.gap
            uniformCellWidths: true
            Tile {
                objectName: "wifiToggle"
                Layout.columnSpan: controls.refractStructure ? 4 : 1
                horizontalTile: controls.refractStructure || controls.compactLayout
                text: "Wi-Fi"
                glyph: "wifi"
                enabled: controls.deviceState.wifiReady === true && !controls.deviceState.radioBusy
                active: controls.deviceState.wifiOn === true
                detail: controls.onOff(active, enabled)
                onClicked: controls.panel.session.toggleDevice("wifi")
            }
            Tile {
                objectName: "bluetoothToggle"
                Layout.columnSpan: controls.refractStructure ? 4 : 1
                horizontalTile: controls.refractStructure || controls.compactLayout
                text: "Bluetooth"
                glyph: "bluetooth"
                enabled: controls.deviceState.bluetoothReady === true && !controls.deviceState.radioBusy
                active: controls.deviceState.bluetoothOn === true
                detail: controls.onOff(active, enabled)
                onClicked: controls.panel.session.toggleDevice("bluetooth")
            }
            Tile {
                objectName: "smoothSoundTile"
                visible: controls.referenceLayout
                text: Language.text("Ses")
                glyph: controls.panel.session.muted ? "muted" : "volume"
                active: controls.panel.session.audioReady === true && !controls.panel.session.muted
                enabled: controls.panel.session.audioReady === true
                detail: enabled ? (controls.panel.session.muted ? Language.text("Ses kapalı") : controls.panel.session.volume + "%") : Language.text("Yok")
                onClicked: controls.navigate("mixer", true)
            }
            Tile {
                objectName: "smoothPowerTile"
                visible: controls.referenceLayout
                text: Language.text("Güç")
                glyph: "power"
                enabled: (controls.deviceState.powerProfiles?.length ?? 0) > 0
                active: controls.smoothPowerExpanded
                detail: !enabled ? Language.text("Yok") : ({"power-saver": Language.text("Tasarruf"), balanced: Language.text("Dengeli"), performance: Language.text("Performans")})[controls.deviceState.powerProfile] ?? Language.text("Yok")
                onClicked: controls.smoothPowerExpanded = !controls.smoothPowerExpanded
            }
            Tile {
                parent: controls.referenceLayout ? quickActionGrid : deviceTiles
                text: controls.panel.nativeShell && controls.actions?.softwareDimmer !== false ? Language.text("Sıcak filtre") : Language.text("Gece Işığı")
                glyph: "night"
                objectName: "nightLightToggle"
                hue: "#ff9f0a"
                enabled: controls.actions?.nightAvailable === true
                active: controls.actions?.nightLight === true
                detail: controls.onOff(active, enabled)
                onClicked: controls.actions.toggleNightLight()
            }
            Tile {
                parent: controls.referenceLayout ? quickActionGrid : deviceTiles
                objectName: "gameModeToggle"
                visible: !controls.panel.nativeShell
                text: Language.text("Oyun modu")
                glyph: active ? "bell-off" : "gamepad"
                hue: "#bf5af2"
                enabled: !!controls.panel.game
                active: controls.panel.gameMode
                detail: active ? Language.text("Sessiz") : Language.text("Kapalı")
                onClicked: controls.panel.game.manual = !controls.panel.game.manual
            }
            Tile {
                parent: controls.referenceLayout ? quickActionGrid : deviceTiles
                visible: controls.panel.nativeShell
                text: Language.text("Uyanık")
                glyph: "cup"
                active: controls.actions?.awake === true
                enabled: !!controls.actions
                detail: controls.onOff(active, enabled)
                onClicked: controls.actions.awake = !active
            }
            Repeater {
                parent: controls.referenceLayout ? quickActionGrid : deviceTiles
                model: controls.panel.nativeShell ? [
                    ["focus", "timer", Language.text("Odak sayacı")],
                    ["notes", "note", Language.text("Notlar")],
                    ["activity", "music", Language.text("Müzik")]
                ] : []
                delegate: Tile {
                    required property var modelData
                    glyph: modelData[1]
                    text: modelData[2]
                    enabled: !controls.panel.presentationMode || controls.panel.allowedInPresentation(modelData[0])
                    onClicked: controls.navigate(modelData[0], true)
                }
            }
            Tile {
                parent: controls.referenceLayout ? quickActionGrid : deviceTiles
                objectName: "muteButton"
                text: Language.text("Sessiz")
                glyph: active ? "muted" : "volume"
                hue: "#ff9f0a"
                enabled: controls.panel.session.audioReady === true
                active: controls.panel.session.muted === true
                detail: active ? Language.text("Ses kapalı") : Language.text("Ses açık")
                onClicked: controls.panel.session.toggleMute()
            }
            Tile {
                parent: controls.referenceLayout ? quickActionGrid : deviceTiles
                objectName: "batteryTile"
                visible: !controls.panel.nativeShell
                text: controls.panel.batteryPercent >= 0 ? controls.panel.batteryPercent + "%" : Language.text("Pil")
                glyph: controls.panel.charging ? "charging" : "battery"
                hue: "#30d158"
                enabled: controls.panel.batteryPercent >= 0
                active: controls.panel.charging
                detail: controls.panel.charging ? Language.text("Şarj oluyor") : controls.panel.metrics.full ? Language.text("Dolu") : Language.text("Pil")
                onClicked: controls.navigate("battery", true)
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: controls.panel.nativeShell && controls.actions?.nightLight === true
        Text {
            text: Language.text("Sıcaklık")
            color: Look.quiet
            font.pixelSize: Look.bodySize
        }
        PanelSlider {
            Layout.fillWidth: true
            from: 1; to: 100; stepSize: 1
            accent: "#ff9f0a"
            Accessible.name: Language.text("Sıcaklık")
            value: controls.actions?.warmth ?? 45
            onMoved: if (controls.actions?.softwareDimmer !== false) controls.actions.warmth = value
            onChosen: target => { if (controls.actions?.softwareDimmer === false) controls.actions.warmth = Math.round(target) }
        }
    }

    SegmentRow {
        Layout.fillWidth: true
        Layout.preferredHeight: controls.cloneLayout ? 32 : implicitHeight
        visible: (controls.deviceState.powerProfiles?.length ?? 0) > 0 && (!controls.referenceLayout || controls.smoothPowerExpanded)
        chosen: controls.deviceState.powerProfile
        options: [["power-saver", Language.text("Tasarruf")], ["balanced", Language.text("Dengeli")], ["performance", Language.text("Performans")]]
            .filter(entry => Array.from(controls.deviceState.powerProfiles ?? []).includes(entry[0]))
            .map(entry => ({ value: entry[0], label: entry[1], name: "powerProfile-" + entry[0] }))
        onPicked: value => controls.panel.session.setPowerProfile(value)
    }

    // Less common things, small.
    GridLayout {
        id: quickActionGrid
        columns: (controls.refractStructure || controls.compactLayout || controls.cloneLayout) ? 4 : 12
        Layout.fillWidth: true
        columnSpacing: controls.compactLayout ? Look.gap : 6; rowSpacing: Look.unit
        component Small: PanelButton {
            id: quick
            property string caption: text
            readonly property bool reacts: controls.compactLayout && !controls.panel.motionDisabled
            readonly property color hue: Tones.of(symbol)
            property real lift: reacts && hovered && !down ? -Look.unit : 0
            Behavior on lift { enabled: quick.reacts; NumberAnimation { duration: Look.time(145); easing.type: Easing.OutCubic } }
            HoverHandler { id: pointer; enabled: quick.reacts }
            scale: reacts && down ? 0.95 : 1
            Behavior on scale { enabled: quick.reacts; NumberAnimation { duration: Look.time(95) } }
            contentItem: Item {
                transform: Translate { y: quick.lift }
                Column {
                    anchors.centerIn: parent
                    width: parent.width
                    spacing: Look.unit
                    SymbolIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 16; height: 16
                        name: quick.symbol
                        ink: quick.selected ? quick.face : quick.iconInk
                    }
                    Text {
                        visible: controls.refractStructure || controls.compactLayout
                        width: parent.width
                        text: quick.caption
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        color: quick.face
                        font { family: Look.family; pixelSize: Look.type(10) }
                    }
                }
            }
            Layout.fillWidth: true
            Layout.preferredWidth: 40
            Layout.preferredHeight: controls.refractStructure || controls.compactLayout ? 52 : 34
            iconOnly: true
            quiet: false
            iconSize: 16
            iconInk: controls.compactLayout ? Look.ink : Tones.of(symbol)
            background: Rectangle {
                transform: Translate { y: quick.lift }
                radius: controls.refractStructure || controls.compactLayout ? Look.inset : height/2
                Halo { tone: quick.hue; strength: quick.reacts && quick.hovered ? 0.8 : 0; cornerRadius: Look.inset; spread: Look.inset }
                Loader {
                    anchors.fill: parent
                    active: pointer.hovered
                    sourceComponent: PointerLight {
                        tone: Qt.alpha(quick.hue, 0.48)
                        corner: Look.inset
                        position: Qt.point(pointer.point.position.x, pointer.point.position.y - quick.lift)
                    }
                }
                color: parent.selected ? Look.bright : parent.hovered ? Look.raised : Look.card
                border.width: parent.visualFocus ? 1 : 0
                border.color: Look.bright
            }
        }
        Small { objectName: "openMixer"; text: Language.text("Ses karıştırıcısı"); symbol: "sliders"; caption: Language.text("Ses"); onClicked: controls.navigate("mixer", true) }
        Small {
            objectName: "microphoneToggle"
            caption: Language.text("Mikrofon")
            visible: !controls.panel.nativeShell || controls.deviceState.micReady === true
            text: controls.deviceState.micMuted ? Language.text("Mikrofonu aç") : Language.text("Mikrofonu kapat")
            symbol: controls.deviceState.micMuted ? "mic-muted" : "microphone"
            enabled: controls.deviceState.micReady === true
            selected: controls.deviceState.micMuted === true
            onClicked: controls.panel.session.toggleDevice("microphone")
        }
        Small {
            text: Language.text("Sunum modu")
            symbol: "windows"
            caption: Language.text("Sunum")
            enabled: !!controls.panel.tools
            selected: controls.panel.presentationMode
            onClicked: controls.panel.tools.setPresentationMode(!selected)
        }
        Small { objectName: "metricsFromControls"; visible: controls.panel.hasMetrics; text: Language.text("Sistem göstergeleri"); symbol: "cpu"; caption: Language.text("Sistem"); onClicked: controls.panel.showMetrics("controls") }
        Small { objectName: "tokensFromControls"; visible: !!controls.panel.tokens; text: Language.text("LLM token kullanımı"); symbol: "tokens"; caption: Language.text("Token"); onClicked: controls.navigate("tokens", false) }
        Small { text: Language.text("Takvim"); symbol: "calendar"; onClicked: controls.navigate("calendar", true) }
        Small { visible: !controls.panel.nativeShell; text: Language.text("Duvar kâğıtları"); symbol: "picture"; caption: Language.text("Duvar kâğıdı"); onClicked: controls.navigate("wallpapers", true) }
        Small {
            objectName: "systemSettingsControl"
            visible: !controls.panel.islandOnly || (!controls.panel.presentationMode && controls.islandSettings.some(entry => entry.id === "general"))
            text: Language.text("Sistem Ayarları"); symbol: "gear"; caption: Language.text("Ayarlar")
            onClicked: controls.panel.islandOnly ? controls.openIslandSetting("general") : controls.panel.launch("systemsettings.desktop")
        }
        Small {
            objectName: "loginItemsControl"
            visible: controls.panel.islandOnly && !controls.panel.presentationMode && controls.islandSettings.some(entry => entry.id === "startup")
            text: Language.text("Giriş öğeleri"); symbol: "apps"; caption: Language.text("Giriş öğeleri")
            onClicked: controls.openIslandSetting("startup")
        }
    }
    Text {
        Layout.fillWidth: true
        visible: controls.panel.statusText !== ""
        text: controls.panel.statusText
        elide: Text.ElideRight
        color: "#ffd0bc"
        font { family: controls.panel.typeface; pixelSize: Look.captionSize }
    }
    Item { Layout.fillHeight: true }
    RowLayout {
        // These themes hide the global navigation by default; retain its local
        // way back to tabs even when the wider dial layout is chosen.
        visible: Look.smoothStructure && !controls.dockHosted
        Layout.fillWidth: true
        SymbolIcon {
            visible: controls.panel.batteryPercent >= 0
            name: controls.panel.charging ? "charging" : "battery"
            ink: Look.ink
            Layout.preferredWidth: 16; Layout.preferredHeight: 16
        }
        Text {
            Layout.fillWidth: true
            color: Look.soft
            font { family: Look.family; pixelSize: Look.captionSize }
            text: controls.panel.batteryPercent >= 0 ? controls.panel.batteryPercent + "%" : Language.text("Hızlı ayarlar")
        }
        PanelButton { objectName: "controlsTabs"; iconOnly: true; symbol: "grid"; text: Language.text("Sekmeler"); onClicked: controls.panel.showPanelTabs = !controls.panel.showPanelTabs }
        PanelButton { iconOnly: true; symbol: "gear"; text: Language.text("Ayarlar"); onClicked: controls.panel.openSettings(0) }
        PanelButton { iconOnly: true; symbol: "close"; text: Language.text("Kapat"); onClicked: controls.dismiss() }
    }
    }
}
