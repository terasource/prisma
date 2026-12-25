import QtQuick
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: controls
    required property var panel
    readonly property var deviceState: panel.session.devices ?? ({})
    readonly property var profileLabels: ({
        "power-saver": Language.text("Tasarruf"), "balanced": Language.text("Dengeli"), "performance": Language.text("Performans")
    })
    spacing: 6

    function refreshDevices() {
        if (panel.session.refreshDevices)
            panel.session.refreshDevices()
    }

    Component.onCompleted: refreshDevices()
    Timer {
        interval: 4500
        running: controls.visible
        repeat: true
        onTriggered: controls.refreshDevices()
    }

    component DeviceTile: Button {
        id: tile
        required property var palettePanel
        required property string glyph
        required property string detail
        property bool active: false
        Layout.fillWidth: true
        Layout.preferredHeight: 47
        Layout.minimumWidth: 0
        padding: 7
        hoverEnabled: true
        Accessible.name: text + ", " + detail
        ToolTip.text: Accessible.name
        ToolTip.visible: hovered
        ToolTip.delay: 650

        background: PanelCard { radius: 10; lit: tile.active; hovered: tile.hovered && tile.enabled; pressed: tile.down; focused: tile.activeFocus }
        contentItem: RowLayout {
            spacing: 8
            IconBadge {
                implicitWidth: 26
                implicitHeight: 26
                symbol: tile.glyph
                tone: tile.active ? tile.palettePanel.accent : tile.palettePanel.ink
                opacity: tile.enabled ? 1 : 0.45
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: tile.text
                    color: tile.enabled ? tile.palettePanel.ink : tile.palettePanel.muted
                    font { family: tile.palettePanel.typeface; pixelSize: 11; weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: tile.detail
                    color: tile.active ? tile.palettePanel.accent : tile.palettePanel.muted
                    opacity: tile.enabled ? 1 : 0.64
                    font { family: tile.palettePanel.typeface; pixelSize: 10 }
                }
            }
        }
    }

    component LevelControl: RowLayout {
        id: level
        required property var palettePanel
        required property string label
        required property string glyph
        required property int reading
        property int minimum: 0
        property bool available: false
        property bool hasToggle: false
        property bool selected: false
        property string toggleName: ""
        property string toggleText: ""
        property string sliderName: ""
        signal adjusted(int percent)
        signal toggled()
        Layout.fillWidth: true
        Layout.preferredHeight: 31
        spacing: 6

        PanelButton {
            visible: level.hasToggle
            objectName: level.toggleName
            enabled: level.available
            text: level.toggleText
            symbol: level.glyph
            iconOnly: true
            iconSize: 16
            accent: level.palettePanel.accent
            selected: level.selected
            Layout.preferredWidth: 26
            Layout.preferredHeight: 26
            onClicked: level.toggled()
        }
        SymbolIcon {
            visible: !level.hasToggle
            Layout.leftMargin: 5
            Layout.rightMargin: 5
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            name: level.glyph
            ink: level.palettePanel.ink
            opacity: level.available ? 1 : 0.46
        }
        Text {
            Layout.preferredWidth: 58
            text: level.label
            color: level.palettePanel.ink
            font { family: level.palettePanel.typeface; pixelSize: 11; weight: Font.Medium }
        }
        PanelSlider {
            id: slider
            accent: level.palettePanel.accent
            objectName: level.sliderName
            Layout.fillWidth: true
            Layout.preferredHeight: 27
            enabled: level.available
            from: level.minimum
            to: 100
            stepSize: 1
            Accessible.name: level.label
            onMoved: adjustment.restart()
            Binding on value {
                when: !slider.pressed && !adjustment.running
                value: Math.max(level.minimum, Math.min(100, level.reading))
            }
            Timer {
                id: adjustment
                interval: 130
                property int target: 0
                onRunningChanged: if (running) target = Math.round(slider.value)
                onTriggered: level.adjusted(target)
            }
        }
        Text {
            Layout.preferredWidth: 34
            horizontalAlignment: Text.AlignRight
            text: level.available ? Math.round(slider.value) + "%" : "—"
            color: level.available ? level.palettePanel.ink : level.palettePanel.muted
            font { family: level.palettePanel.typeface; pixelSize: 11; weight: Font.DemiBold }
        }
    }

    SectionHeading { panel: controls.panel; title: Language.text("Hızlı ayarlar"); Layout.fillWidth: true
        PanelButton {
            objectName: "openMixer"
            Layout.preferredHeight: 28
            text: Language.text("Ses karıştırıcısı")
            symbol: "volume"
            iconSize: 13
            accent: controls.panel.accent
            onClicked: controls.panel.toggle("mixer", true)
        }
    }

    PanelCard {
        Layout.fillWidth: true
        Layout.preferredHeight: 70
        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 7
            anchors.rightMargin: 10
            anchors.topMargin: 2
            anchors.bottomMargin: 2
            spacing: 0
            LevelControl {
                palettePanel: controls.panel
                label: Language.text("Ses çıkışı")
                glyph: selected ? "muted" : "volume"
                available: controls.panel.session.audioReady === true
                reading: controls.panel.session.volume ?? 0
                hasToggle: true
                selected: controls.panel.session.muted === true
                toggleName: "muteButton"
                toggleText: selected ? Language.text("Sesi aç") : Language.text("Sessize al")
                sliderName: "volumeSlider"
                onToggled: controls.panel.session.toggleMute()
                onAdjusted: percent => controls.panel.session.setVolume(percent)
            }
            LevelControl {
                palettePanel: controls.panel
                label: Language.text("Parlaklık")
                glyph: "sun"
                available: (controls.deviceState.brightness ?? -1) >= 0
                reading: controls.deviceState.brightness ?? 0
                minimum: 1
                sliderName: "brightnessSlider"
                onAdjusted: percent => controls.panel.session.setBrightness(percent)
                ToolTip.visible: hovered && available && !!controls.deviceState.brightnessLabel
                ToolTip.text: controls.deviceState.brightnessLabel ?? ""
                HoverHandler { id: brightHover }
                readonly property bool hovered: brightHover.hovered
            }
        }
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 3
        columnSpacing: 8
        rowSpacing: 5

        DeviceTile {
            objectName: "wifiToggle"
            palettePanel: controls.panel
            text: "Wi-Fi"
            glyph: "wifi"
            enabled: controls.deviceState.wifiReady === true
            active: controls.deviceState.wifiOn === true
            detail: enabled ? (active ? Language.text("Açık") : Language.text("Kapalı")) : Language.text("Kullanılamıyor")
            onClicked: controls.panel.session.toggleDevice("wifi")
        }
        DeviceTile {
            objectName: "bluetoothToggle"
            palettePanel: controls.panel
            text: "Bluetooth"
            glyph: "bluetooth"
            enabled: controls.deviceState.bluetoothReady === true
            active: controls.deviceState.bluetoothOn === true
            detail: enabled ? (active ? Language.text("Açık") : Language.text("Kapalı")) : Language.text("Kullanılamıyor")
            onClicked: controls.panel.session.toggleDevice("bluetooth")
        }
        DeviceTile {
            palettePanel: controls.panel
            text: Language.text("Gece Işığı")
            glyph: "night"
            detail: Language.text("KDE ayarları")
            onClicked: controls.panel.launch("kcm_nightlight.desktop")
        }
        DeviceTile {
            objectName: "microphoneToggle"
            palettePanel: controls.panel
            text: Language.text("Mikrofon")
            glyph: active ? "mic-muted" : "microphone"
            enabled: controls.deviceState.micReady === true
            active: controls.deviceState.micMuted === true
            detail: enabled ? (active ? Language.text("Sessiz") : Language.text("Açık")) : Language.text("Kullanılamıyor")
            onClicked: controls.panel.session.toggleDevice("microphone")
        }
        DeviceTile {
            palettePanel: controls.panel
            text: Language.text("Telefon")
            glyph: "phone"
            enabled: controls.deviceState.phoneReady === true
            detail: enabled ? "KDE Connect" : Language.text("Kullanılamıyor")
            onClicked: controls.panel.openStudio(3)
        }
        DeviceTile {
            palettePanel: controls.panel
            text: Language.text("Güç")
            glyph: "battery"
            detail: ((controls.panel.batteryPercent ?? -1) >= 0 ? controls.panel.batteryPercent + "%" : "")
                || (controls.profileLabels[controls.deviceState.powerProfile] ?? Language.text("KDE ayarları"))
            onClicked: controls.panel.launch("kcm_powerdevilprofilesconfig.desktop")
        }
        DeviceTile {
            objectName: "gameModeToggle"
            palettePanel: controls.panel
            text: Language.text("Oyun modu")
            glyph: "gamepad"
            enabled: !!controls.panel.game
            active: controls.panel.gameMode
            detail: active ? Language.text("Açık") : Language.text("Bildirimler susar")
            onClicked: controls.panel.game.manual = !controls.panel.game.manual
        }
        DeviceTile {
            palettePanel: controls.panel
            text: Language.text("Pano")
            glyph: "clipboard"
            enabled: !!controls.panel.clips && !controls.panel.presentationMode
            detail: Language.text("Kopyaladıkların")
            onClicked: controls.panel.mode = "clipboard"
        }
        DeviceTile {
            palettePanel: controls.panel
            text: Language.text("Sunum modu")
            glyph: "windows"
            enabled: !!controls.panel.tools
            active: controls.panel.presentationMode
            detail: active ? Language.text("Açık") : Language.text("Kapalı")
            onClicked: controls.panel.tools.setPresentationMode(!active)
        }
        DeviceTile {
            objectName: "pickColorTile"
            palettePanel: controls.panel
            text: Language.text("Renk seç")
            glyph: "dropper"
            enabled: !!controls.panel.screenTools
            detail: "Meta+Shift+C"
            onClicked: controls.panel.pickColor()
        }
        DeviceTile {
            objectName: "copyTextTile"
            palettePanel: controls.panel
            text: Language.text("Yazı kopyala")
            glyph: "scan"
            enabled: !!controls.panel.screenTools
            detail: "Meta+Shift+T"
            onClicked: controls.panel.copyScreenText()
        }
        DeviceTile {
            palettePanel: controls.panel
            text: Language.text("Notlar")
            glyph: "note"
            enabled: !!controls.panel.notes && !controls.panel.presentationMode
            detail: "Meta+Shift+N"
            onClicked: controls.panel.openNotes()
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: (controls.deviceState.powerProfiles?.length ?? 0) > 0
        spacing: 4
        Repeater {
            model: ["power-saver", "balanced", "performance"]
            delegate: Button {
                id: profile
                required property string modelData
                readonly property bool current: controls.deviceState.powerProfile === modelData
                Layout.fillWidth: true
                Layout.preferredHeight: 25
                Layout.minimumWidth: 0
                visible: (controls.deviceState.powerProfiles ?? []).includes(modelData)
                text: controls.profileLabels[modelData]
                hoverEnabled: true
                background: PanelCard { radius: 8; lit: profile.current; hovered: profile.hovered; focused: profile.activeFocus }
                contentItem: Text {
                    text: profile.text
                    color: profile.current ? controls.panel.accent : controls.panel.muted
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    font { family: controls.panel.typeface; pixelSize: 10; weight: Font.Medium }
                }
                onClicked: if (!current) controls.panel.session.setPowerProfile(modelData)
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: controls.panel.statusText !== ""
        text: controls.panel.statusText
        elide: Text.ElideRight
        color: "#ffd0bc"
        font { family: controls.panel.typeface; pixelSize: 11 }
    }

    Item { Layout.fillHeight: true }

    RowLayout {
        Layout.fillWidth: true
        spacing: 3
        PanelButton {
            objectName: "metricsFromControls"
            visible: controls.panel.hasMetrics
            Layout.preferredWidth: 29
            Layout.preferredHeight: 30
            text: Language.text("Sistem göstergeleri")
            symbol: "cpu"
            iconOnly: true
            accent: controls.panel.accent
            onClicked: controls.panel.showMetrics("controls")
        }
        PanelButton {
            objectName: "tokensFromControls"
            visible: !!controls.panel.tokens
            Layout.preferredWidth: 29
            Layout.preferredHeight: 30
            text: Language.text("LLM token kullanımı")
            symbol: "tokens"
            iconOnly: true
            accent: controls.panel.accent
            onClicked: controls.panel.toggle("tokens")
        }
        PanelButton {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            selected: true
            text: Language.text("Sistem Ayarları")
            glyph: "configure"
            iconSize: 14
            accent: controls.panel.accent
            onClicked: controls.panel.launch("systemsettings.desktop")
        }
        PanelButton {
            Layout.preferredWidth: 29
            Layout.preferredHeight: 30
            text: Language.text("Paneli kapat")
            symbol: "power"
            iconOnly: true
            accent: controls.panel.accent
            onClicked: Qt.quit()
        }
    }
}
