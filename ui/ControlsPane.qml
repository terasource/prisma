pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "Tones.js" as Tones
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: controls
    required property var panel
    readonly property var deviceState: panel.session.devices ?? ({})
    spacing: 8

    function refreshDevices() {
        if (panel.session.refreshDevices)
            panel.session.refreshDevices()
    }
    readonly property var actions: typeof prizmaQuick === "undefined" ? null : prizmaQuick
    Component.onCompleted: { refreshDevices(); actions?.refresh() }
    Timer { interval: 4500; running: controls.visible; repeat: true; onTriggered: controls.refreshDevices() }

    // A switch as a tile: its round symbol and its ground take a colour of their own while it is on.
    component Tile: Button {
        id: tile
        property string glyph
        property string detail
        property bool active: false
        property color hue: "#0a84ff"
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 90
        Layout.minimumWidth: 0
        padding: 0
        hoverEnabled: true
        opacity: enabled ? 1 : 0.45
        Accessible.name: text + ", " + detail
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle {
            radius: Look.corner(18)
            color: tile.active ? Qt.rgba(tile.hue.r * 0.3 + 0.03, tile.hue.g * 0.3 + 0.03, tile.hue.b * 0.3 + 0.03, 1)
                : tile.down ? Look.chip : tile.hovered ? Look.raised : Look.card
            border.width: tile.visualFocus ? 1.5 : 0
            border.color: "#f2f1ec"
            Behavior on color { ColorAnimation { duration: Look.time(130) } }
        }
        contentItem: Item {
            Rectangle {
                id: disc
                x: 9; y: 8
                width: 26; height: 26
                radius: Look.round(13)
                color: tile.active ? tile.hue : Look.chip
                SymbolIcon { anchors.centerIn: parent; width: 15; height: 15; name: tile.glyph; ink: "#ffffff" }
            }
            Column {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 10; rightMargin: 6; bottomMargin: 7 }
                Text {
                    width: parent.width
                    text: tile.text
                    elide: Text.ElideRight
                    color: "#f5f5f7"
                    font { family: controls.panel.typeface; pixelSize: Look.type(12); weight: Font.DemiBold }
                }
                Text {
                    width: parent.width
                    text: tile.detail
                    elide: Text.ElideRight
                    color: tile.active ? "#c5c5ca" : Look.quiet
                    font { family: controls.panel.typeface; pixelSize: Look.type(11); weight: Font.Medium }
                }
            }
        }
    }
    function onOff(on, enabled) { return !enabled ? Language.text("Yok") : on ? Language.text("Açık") : Language.text("Kapalı") }

    BrightnessTarget {
        id: display
        objectName: "brightnessTarget"
        Layout.fillWidth: true
        session: controls.panel.islandOnly ? controls.actions : controls.panel.session
    }
    RowLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: 166
        Layout.fillHeight: false
        spacing: 9
        LevelColumn {
            objectName: "brightnessSlider"
            visible: !controls.panel.nativeShell || display.reading >= 0
            Layout.preferredWidth: 64
            Layout.fillHeight: true
            symbol: "sun"
            enabled: display.reading >= 0
            from: 1
            reading: display.reading
            Accessible.name: controls.panel.islandOnly ? Language.text("Ekranı karart") : Language.text("Parlaklık")
            ToolTip.visible: hovered && controls.panel.islandOnly
            ToolTip.text: Language.text("Ekranı karart")
            onAdjusted: percent => display.adjust(percent)
        }
        LevelColumn {
            objectName: "volumeSlider"
            Layout.preferredWidth: 64
            Layout.fillHeight: true
            symbol: controls.panel.session.muted ? "muted" : "volume"
            enabled: controls.panel.session.audioReady === true
            reading: controls.panel.session.volume ?? 0
            Accessible.name: Language.text("Ses çıkışı")
            onAdjusted: percent => controls.panel.session.setVolume(percent)
        }
        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: controls.panel.nativeShell ? 4 : 3
            columnSpacing: 9
            rowSpacing: 9
            uniformCellWidths: true
            Tile {
                objectName: "wifiToggle"
                visible: !controls.panel.nativeShell
                text: "Wi-Fi"
                glyph: "wifi"
                enabled: controls.deviceState.wifiReady === true
                active: controls.deviceState.wifiOn === true
                detail: controls.onOff(active, enabled)
                onClicked: controls.panel.session.toggleDevice("wifi")
            }
            Tile {
                objectName: "bluetoothToggle"
                visible: !controls.panel.nativeShell
                text: "Bluetooth"
                glyph: "bluetooth"
                enabled: controls.deviceState.bluetoothReady === true
                active: controls.deviceState.bluetoothOn === true
                detail: controls.onOff(active, enabled)
                onClicked: controls.panel.session.toggleDevice("bluetooth")
            }
            Tile {
                text: controls.panel.nativeShell ? Language.text("Sıcak filtre") : Language.text("Gece Işığı")
                glyph: "night"
                objectName: "nightLightToggle"
                hue: "#ff9f0a"
                enabled: controls.actions?.nightAvailable === true
                active: controls.actions?.nightLight === true
                detail: controls.onOff(active, enabled)
                onClicked: controls.actions.toggleNightLight()
            }
            Tile {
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
                visible: controls.panel.nativeShell
                text: Language.text("Uyanık")
                glyph: "cup"
                active: controls.actions?.awake === true
                enabled: !!controls.actions
                detail: controls.onOff(active, enabled)
                onClicked: controls.actions.awake = !active
            }
            Repeater {
                model: controls.panel.nativeShell ? [
                    ["focus", "timer", Language.text("Odak sayacı")],
                    ["notes", "note", Language.text("Notlar")],
                    ["calendar", "calendar", Language.text("Takvim")],
                    ["tools", "folder", Language.text("Dosya rafı")],
                    ["activity", "music", Language.text("Müzik")]
                ] : []
                delegate: Tile {
                    required property var modelData
                    glyph: modelData[1]
                    text: modelData[2]
                    enabled: !controls.panel.presentationMode || controls.panel.allowedInPresentation(modelData[0])
                    onClicked: controls.panel.toggle(modelData[0], true)
                }
            }
            Tile {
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
                objectName: "batteryTile"
                visible: !controls.panel.nativeShell
                text: controls.panel.batteryPercent >= 0 ? controls.panel.batteryPercent + "%" : Language.text("Pil")
                glyph: controls.panel.charging ? "charging" : "battery"
                hue: "#30d158"
                enabled: controls.panel.batteryPercent >= 0
                active: controls.panel.charging
                detail: controls.panel.charging ? Language.text("Şarj oluyor") : controls.panel.metrics.full ? Language.text("Dolu") : Language.text("Pil")
                onClicked: controls.panel.toggle("battery", true)
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: controls.panel.nativeShell && controls.actions?.nightLight === true
        Text {
            text: Language.text("Sıcaklık")
            color: Look.quiet
            font.pixelSize: Look.type(12)
        }
        PanelSlider {
            Layout.fillWidth: true
            from: 1; to: 100; stepSize: 1
            accent: "#ff9f0a"
            Accessible.name: Language.text("Sıcaklık")
            value: controls.actions?.warmth ?? 45
            onMoved: controls.actions.warmth = value
        }
    }

    SegmentRow {
        Layout.fillWidth: true
        visible: (controls.deviceState.powerProfiles?.length ?? 0) > 0
        chosen: controls.deviceState.powerProfile
        options: [["power-saver", Language.text("Tasarruf")], ["balanced", Language.text("Dengeli")], ["performance", Language.text("Performans")]]
            .filter(entry => Array.from(controls.deviceState.powerProfiles ?? []).includes(entry[0]))
            .map(entry => ({ value: entry[0], label: entry[1], name: "powerProfile-" + entry[0] }))
        onPicked: value => controls.panel.session.setPowerProfile(value)
    }

    // Less common things, small.
    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        component Small: PanelButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 40
            Layout.preferredHeight: 34
            iconOnly: true
            quiet: false
            iconSize: 16
            iconInk: Tones.of(symbol)
        }
        Small { objectName: "openMixer"; visible: !controls.panel.islandOnly; text: Language.text("Ses karıştırıcısı"); symbol: "sliders"; onClicked: controls.panel.toggle("mixer", true) }
        Small {
            objectName: "microphoneToggle"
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
            enabled: !!controls.panel.tools
            selected: controls.panel.presentationMode
            onClicked: controls.panel.tools.setPresentationMode(!selected)
        }
        Small { objectName: "metricsFromControls"; visible: controls.panel.hasMetrics; text: Language.text("Sistem göstergeleri"); symbol: "cpu"; onClicked: controls.panel.showMetrics("controls") }
        Small { objectName: "tokensFromControls"; visible: !!controls.panel.tokens; text: Language.text("LLM token kullanımı"); symbol: "tokens"; onClicked: controls.panel.toggle("tokens") }
        Small { text: Language.text("Takvim"); symbol: "calendar"; onClicked: controls.panel.toggle("calendar", true) }
        Small { visible: !controls.panel.nativeShell; text: Language.text("Duvar kâğıtları"); symbol: "picture"; onClicked: controls.panel.toggle("wallpapers", true) }
        Small { visible: !controls.panel.islandOnly; text: Language.text("Sistem Ayarları"); symbol: "gear"; onClicked: controls.panel.launch("systemsettings.desktop") }
    }
    Text {
        Layout.fillWidth: true
        visible: controls.panel.statusText !== ""
        text: controls.panel.statusText
        elide: Text.ElideRight
        color: "#ffd0bc"
        font { family: controls.panel.typeface; pixelSize: Look.type(11) }
    }
    Item { Layout.fillHeight: true }
}
