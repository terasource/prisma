pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// The card above the dock: connections, levels, battery, a few switches and the programs waiting in the background.
Rectangle {
    id: card
    required property var panel
    property var tray: typeof prizmaTray === "undefined" ? null : prizmaTray
    readonly property var session: panel.session
    readonly property var devices: session.devices ?? ({})
    readonly property var everyone: Array.from(tray?.items ?? [])
    readonly property var muted: Array.from(panel.quickHiddenPrograms ?? [])
    readonly property var waiting: editing ? everyone : everyone.filter(item => !muted.includes(item.name))
    readonly property bool saving: devices.powerProfile === "power-saver"
    property var actions: typeof prizmaQuick === "undefined" ? null : prizmaQuick
    signal finished()
    signal mixerRequested()
    // 0 while closed, 1 when open. Every section follows a little after the one above the last.
    property real reveal: 1
    property bool leaving: false
    function stage(place) { return leaving ? reveal : Math.max(0, Math.min(1, reveal * 1.55 - (7 - place) * 0.078)) }
    opacity: leaving ? reveal : Math.min(1, reveal * 2.2)
    transformOrigin: Item.BottomLeft
    scale: 0.9 + 0.1 * reveal
    transform: Translate { y: (1 - card.reveal) * 46 }
    // "", or the list that stands in for the sections: "wifi", "bluetooth" or "power".
    property string detail: ""
    property bool editing: false
    readonly property var hiddenSections: String(panel.quickHidden ?? "").split(",").filter(Boolean)
    readonly property var sections: ({ links: Language.text("Bağlantılar"), brightness: Language.text("Parlaklık"), volume: Language.text("Ses"), media: Language.text("Müzik"),
        battery: Language.text("Pil"), buttons: Language.text("Kısayollar"), programs: Language.text("Arka planda") })
    function shows(section) { return !hiddenSections.includes(section) }
    function showSection(section, shown) { const rest = hiddenSections.filter(entry => entry !== section); panel.quickHidden = (shown ? rest : rest.concat([section])).join(",") }
    function begin() { detail = ""; editing = false; tray?.refresh(); actions?.refresh() }
    Timer { interval: 4500; running: card.visible && card.panel.nativeShell; repeat: true; onTriggered: { card.session.refreshDevices(); card.actions?.refresh() } }
    function rest() { detail = ""; editing = false }
    function openDetail(name) {
        detail = name
        if (name === "wifi") actions?.refreshNetworks()
        if (name === "bluetooth") actions?.refreshBluetooth()
    }
    Connections {
        target: card.actions
        ignoreUnknownSignals: true
        function onPasswordNeeded() { card.leave(() => card.panel.launch("kcm_networkmanagement.desktop")) }
        function onFinished(name, worked) { if (!worked) card.panel.flash("close", name + " · " + Language.text("bağlanamadı"), -1, "#ffad9d", 4000) }
    }
    MouseArea { anchors.fill: parent }
    function leave(action) { finished(); action() }
    implicitWidth: 306
    implicitHeight: (detail ? Math.max(330, Math.min(430, body.implicitHeight)) : body.implicitHeight) + 28
    Behavior on implicitHeight { enabled: card.reveal === 1 && !card.panel.motionDisabled; NumberAnimation { duration: Look.time(210); easing.type: Easing.OutCubic } }
    clip: true
    radius: Look.outer(24)
    gradient: Gradient {
        GradientStop { position: 0; color: Look.sheet(Look.warm("#1c120b")) }
        GradientStop { position: 0.55; color: Look.sheet(Look.warm("#24170d")) }
        GradientStop { position: 1; color: Look.sheet(Look.warm("#4a301a")) }
    }
    border { width: 1; color: Look.warm("#1fffd9b0") }
    // The blur is KWin's: it has to be told where the card is, once it stands.
    readonly property bool clear: Look.frosted && Look.blurred && reveal > 0.98 && visible
    function askBlur() {
        const window = card.Window.window
        if (!window) return
        const at = card.mapToItem(null, 0, 0)
        desktop.blurWindow?.(window, Qt.rect(at.x, at.y, card.width, card.height), card.radius, card.clear)
    }
    onClearChanged: Qt.callLater(askBlur)
    onHeightChanged: if (clear) Qt.callLater(askBlur)

    component Words: Text {
        color: Look.warm("#fbf4ec")
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: card.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
    }
    component Round: Button {
        id: round
        property string symbol
        property bool on: false
        implicitWidth: 32; implicitHeight: 32
        padding: 0
        hoverEnabled: true
        Accessible.name: text
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle { radius: Look.corner(17); color: round.on ? Look.warm("#d99f63") : round.hovered ? Look.warm("#3dffe4c8") : Look.warm("#1fffe4c8"); border { width: round.visualFocus ? 1.5 : 0; color: Look.warm("#fbf4ec") } }
        contentItem: Item { SymbolIcon { anchors.centerIn: parent; width: 17; height: 17; name: round.symbol; ink: round.on ? Look.warm("#1c120b") : Look.warm("#fbf4ec") } }
    }
    component Link: Button {
        id: link
        property string symbol
        property string detail
        property bool on: false
        property string opens: ""
        Layout.fillWidth: true
        Layout.preferredWidth: 100
        Layout.preferredHeight: 92
        padding: 0
        hoverEnabled: true
        opacity: enabled ? 1 : 0.5
        Accessible.name: text + ", " + detail
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle {
            radius: Look.corner(17)
            color: link.on ? (link.hovered ? Look.warm("#e5ad74") : Look.warm("#d99f63")) : link.hovered ? Look.warm("#30ffe4c8") : Look.warm("#1fffe4c8")
            border { width: link.visualFocus ? 1.5 : 0; color: Look.warm("#fbf4ec") }
            Behavior on color { ColorAnimation { duration: Look.time(130) } }
        }
        contentItem: Item {
            Rectangle {
                x: 12; y: 11
                width: 34; height: 34; radius: Look.round(17)
                color: link.on ? Look.warm("#150d07") : Look.warm("#2bffe4c8")
                SymbolIcon { anchors.centerIn: parent; width: 18; height: 18; name: link.symbol; ink: link.on ? Look.warm("#e8ae74") : Look.warm("#fbf4ec") }
            }
            Button {
                id: further
                objectName: link.objectName + "More"
                visible: link.on && !card.panel.nativeShell
                anchors { right: parent.right; top: parent.top; rightMargin: 8; topMargin: 13 }
                width: 28; height: 28
                padding: 0
                hoverEnabled: true
                Accessible.name: Language.text("Listeyi aç")
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: card.openDetail(link.opens)
                background: Rectangle { radius: Look.corner(14); color: further.hovered ? "#331c120b" : "#1a1c120b" }
                contentItem: Item { SymbolIcon { anchors.centerIn: parent; width: 14; height: 14; name: "forward"; ink: Look.warm("#1c120b") } }
            }
            Column {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 13; rightMargin: 8; bottomMargin: 9 }
                Words { width: parent.width; text: link.text; font.pixelSize: Look.type(13); color: link.on ? Look.warm("#1c120b") : Look.warm("#fbf4ec") }
                Words { width: parent.width; text: link.detail; font.pixelSize: Look.captionSize; font.weight: Font.Medium; color: link.on ? Look.warm("#5c3d1f") : Look.warm("#b8a797") }
            }
        }
    }
    component Level: RowLayout {
        id: row
        property string symbol
        property color tone
        property int reading
        property int least: 0
        property real fill: 1
        property alias name: level.objectName
        property alias commitOnRelease: level.commitOnRelease
        property string label
        signal adjusted(int percent)
        Layout.fillWidth: true
        opacity: enabled ? 1 : 0.45
        spacing: 9
        LevelInput {
            id: level
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            from: row.least
            reading: row.reading
            Accessible.name: row.label
            onAdjusted: percent => row.adjusted(percent)
            background: Rectangle {
                radius: Look.controlRadius
                color: Look.warm("#1fffe4c8")
                border { width: level.visualFocus ? 1.5 : 0; color: Look.warm("#fbf4ec") }
                Item {
                    width: parent.width * level.value / 100 * row.fill
                    height: parent.height
                    clip: true
                    Rectangle { width: level.width; height: level.height; radius: Look.controlRadius; color: row.tone }
                }
                SymbolIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 17; height: 17; name: row.symbol; ink: level.value > 12 ? Look.warm("#1c120b") : Look.warm("#fbf4ec") }
            }
            handle: Item {}
        }
        Words { Layout.preferredWidth: 25; horizontalAlignment: Text.AlignRight; text: Math.round(level.value); color: Look.warm("#b8a797"); font.features: ({ "tnum": 1 }) }
    }
    component Small: Button {
        id: small
        property string symbol
        property bool on: false
        Layout.fillWidth: true
        Layout.preferredWidth: 40
        Layout.preferredHeight: 56
        padding: 0
        hoverEnabled: true
        opacity: enabled ? 1 : 0.45
        Accessible.name: text
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle { radius: Look.corner(14); color: small.on ? Look.warm("#d99f63") : small.hovered ? Look.warm("#30ffe4c8") : Look.warm("#1fffe4c8"); border { width: small.visualFocus ? 1.5 : 0; color: Look.warm("#fbf4ec") } }
        contentItem: Item {
            SymbolIcon { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 10 } width: 18; height: 18; name: small.symbol; ink: small.on ? Look.warm("#1c120b") : Look.warm("#fbf4ec") }
            Words { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 7 } horizontalAlignment: Text.AlignHCenter; text: small.text; font.pixelSize: Look.type(10); color: small.on ? Look.warm("#1c120b") : Look.warm("#cbbbab") }
        }
    }

    // Take a section away while the panel is being arranged.
    component Minus: Button {
        id: minus
        property string section
        objectName: "quickRemove-" + section
        visible: card.editing
        anchors { right: parent?.right; top: parent?.top; rightMargin: -5; topMargin: -5 }
        width: 22; height: 22
        z: 5
        padding: 0
        Accessible.name: card.sections[section] + ", " + Language.text("Kaldır")
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        onClicked: card.showSection(section, false)
        background: Rectangle { radius: Look.corner(11); color: "#ff453a"; border { width: 2; color: Look.warm("#24170d") } Rectangle { anchors.centerIn: parent; width: 9; height: 2; radius: 1; color: "#ffffff" } }
        contentItem: Item {}
    }
    component Section: Item {
        id: part
        required property string key
        property int place: 0
        property bool wanted: true
        default property alias content: holder.data
        readonly property real shown: card.stage(place)
        Layout.fillWidth: true
        implicitHeight: holder.childrenRect.height
        visible: wanted && card.shows(key)
        opacity: shown
        Item { id: holder; width: parent.width; height: parent.height; y: (1 - part.shown) * 22 }
        Minus { section: part.key }
    }

    Flickable {
        id: scroller
        anchors { fill: parent; margins: 8; topMargin: 8; bottomMargin: 8 }
        contentHeight: body.implicitHeight + 12
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds
        clip: interactive
        visible: opacity > 0
        opacity: card.detail ? 0 : 1
        transform: Translate { x: card.detail ? -36 : 0; Behavior on x { NumberAnimation { duration: Look.time(190); easing.type: Easing.OutCubic } } }
        Behavior on opacity { NumberAnimation { duration: Look.time(150) } }
    ColumnLayout {
        id: body
        x: 6; y: 6
        width: scroller.width - 12
        spacing: Look.gap

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: 3
            spacing: 6
            opacity: card.stage(1)
            Rectangle {
                Layout.preferredWidth: 38; Layout.preferredHeight: 34
                radius: Look.corner(13)
                gradient: Gradient { GradientStop { position: 0; color: Look.warm("#ffc48a") } GradientStop { position: 1; color: Look.warm("#d98a4a") } }
                Words { anchors.centerIn: parent; text: (desktop.accountName ?? "").charAt(0).toLocaleUpperCase() || "P"; color: Look.warm("#2a1508"); font.pixelSize: Look.type(17); font.weight: Look.heavy }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                spacing: 0
                Words { Layout.fillWidth: true; text: desktop.accountName || "Prisma"; font.pixelSize: Look.type(14); font.weight: Font.Bold }
                Words { Layout.fillWidth: true; text: Language.locale().toString(card.panel.clock, "d MMM dddd"); font.pixelSize: Look.captionSize; font.weight: Font.Medium; color: Look.warm("#b8a797") }
            }
            Round { objectName: "quickQuiet"; text: Language.text("Oyun modu"); symbol: on ? "bell-off" : "gamepad"; on: card.panel.gameMode; enabled: !!card.panel.game; onClicked: card.panel.game.manual = !card.panel.game.manual }
            Round { objectName: "quickEdit"; text: card.editing ? Language.text("Bitti") : Language.text("Paneli düzenle"); symbol: card.editing ? "check" : "pencil"; on: card.editing; onClicked: card.editing = !card.editing }
            Round { objectName: "quickPower"; visible: !card.panel.nativeShell; text: Language.text("Kapat ve yeniden başlat"); symbol: "power"; onClicked: card.openDetail("power") }
            Round { objectName: "quickSettings"; text: Language.text("Ayarlar"); symbol: "gear"; onClicked: card.leave(() => card.panel.toggle("appearance", true)) }
        }
        Section {
            key: "links"; place: 2
            RowLayout {
                width: parent.width
                spacing: Look.gap
                Link {
                    objectName: "quickWifi"
                    text: "Wi-Fi"; symbol: "wifi"; opens: "wifi"
                    enabled: card.devices.wifiReady === true && !card.devices.radioBusy
                    on: card.devices.wifiOn === true
                    detail: !enabled ? Language.text("Yok") : on ? Language.text("Açık") : Language.text("Kapalı")
                    onClicked: card.session.toggleDevice("wifi")
                }
                Link {
                    objectName: "quickBluetooth"
                    text: "Bluetooth"; symbol: "bluetooth"; opens: "bluetooth"
                    enabled: card.devices.bluetoothReady === true && !card.devices.radioBusy
                    on: card.devices.bluetoothOn === true
                    detail: !enabled ? Language.text("Yok") : on ? Language.text("Açık") : Language.text("Kapalı")
                    onClicked: card.session.toggleDevice("bluetooth")
                }
            }
        }
        Section {
            key: "brightness"; place: 3
            wanted: !card.panel.nativeShell || display.reading >= 0
            Column {
                width: parent.width
                spacing: Look.unit
                BrightnessTarget { id: display; objectName: "quickBrightnessTarget"; width: parent.width; session: card.session; dimmer: card.panel.nativeShell && card.actions?.softwareDimmer !== false ? card.actions : null; strictHardware: card.actions?.softwareDimmer === false }
                Level {
                    width: parent.width
                    fill: card.stage(4)
                    commitOnRelease: !card.panel.nativeShell || display.strictHardware
                    name: "quickBrightness"; label: display.controlName
                    symbol: "sun"; tone: "#e2f56b"; least: 1
                    enabled: display.reading >= 0
                    reading: display.reading
                    onAdjusted: percent => display.adjust(percent)
                }
            }
        }
        Section {
            key: "volume"; place: 4
            Level {
                width: parent.width
                fill: card.stage(5)
                name: "quickVolume"; label: Language.text("Ses çıkışı")
                symbol: card.session.muted ? "muted" : "volume"; tone: Look.warm("#f8e9dd")
                enabled: card.session.audioReady === true
                reading: card.session.volume ?? 0
                onAdjusted: percent => card.session.setVolume(percent)
            }
        }
        Section {
            id: playing
            key: "media"; place: 5
            readonly property var media: card.session.media ?? ({})
            wanted: media.available === true && !!media.title
            Rectangle {
                width: parent.width; height: 58
                radius: Look.corner(15)
                color: Look.warm("#1fffe4c8")
                Item {
                    id: art
                    x: 9; anchors.verticalCenter: parent.verticalCenter
                    width: 40; height: 40
                    Image { id: cover; anchors.fill: parent; source: card.panel.cover?.image?.toString() || (playing.media.artwork ?? ""); sourceSize: Qt.size(120, 120); fillMode: Image.PreserveAspectCrop; visible: status === Image.Ready }
                    CoverStandIn { anchors.fill: parent; visible: !cover.visible; media: playing.media }
                }
                Column {
                    anchors { left: art.right; leftMargin: 11; right: keys.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    Words { width: parent.width; text: playing.media.title ?? "" }
                    Words { width: parent.width; text: playing.media.artist || card.panel.mediaSource; font.pixelSize: Look.type(10); font.weight: Font.Medium; color: Look.warm("#b8a797") }
                }
                Row {
                    id: keys
                    anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    Round { anchors.verticalCenter: parent.verticalCenter; implicitWidth: 28; implicitHeight: 28; text: Language.text("Önceki parça"); symbol: "rewind"; enabled: playing.media.previous === true; opacity: enabled ? 1 : 0.4; onClicked: card.session.mediaCommand("Previous") }
                    Round { objectName: "quickPlay"; text: playing.media.playing ? Language.text("Duraklat") : Language.text("Oynat"); symbol: playing.media.playing ? "pause-filled" : "play-filled"; onClicked: card.session.mediaCommand("PlayPause") }
                    Round { anchors.verticalCenter: parent.verticalCenter; implicitWidth: 28; implicitHeight: 28; text: Language.text("Sonraki parça"); symbol: "fast-forward"; enabled: playing.media.next === true; opacity: enabled ? 1 : 0.4; onClicked: card.session.mediaCommand("Next") }
                }
            }
        }
        Section {
            key: "battery"; place: 5
            wanted: card.panel.batteryPercent >= 0
            Rectangle {
                width: parent.width; height: 54
                radius: Look.corner(15)
                color: Look.warm("#1fffe4c8")
                RowLayout {
                    anchors { fill: parent; leftMargin: 14; rightMargin: 9 }
                    spacing: Look.inset
                    ColumnLayout {
                        spacing: 0
                        Words { text: card.panel.batteryPercent + "%"; font.pixelSize: Look.type(16); font.weight: Look.heavy }
                        Words { text: card.panel.charging ? Language.text("Şarj oluyor") : card.panel.metrics.full ? Language.text("Dolu") : card.panel.metrics.plugged ? Language.text("Fişe takılı") : Language.text("Pilde"); font.pixelSize: Look.captionSize; color: card.panel.charging || card.panel.metrics.full || card.panel.metrics.plugged ? "#30d158" : Look.warm("#b8a797") }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 9
                        radius: 4.5
                        color: "#24ffe4c8"
                        Rectangle { width: Math.max(height, parent.width * card.panel.batteryPercent / 100 * card.stage(6)); height: parent.height; radius: 4.5; color: card.panel.batteryPercent <= 20 && !card.panel.charging ? "#ff453a" : "#30d158" }
                    }
                    Button {
                        id: saver
                        objectName: "quickSaver"
                        visible: Array.from(card.devices.powerProfiles ?? []).includes("power-saver")
                        Layout.preferredHeight: 32
                        leftPadding: Look.inset; rightPadding: Look.inset; topPadding: 0; bottomPadding: 0
                        hoverEnabled: true
                        text: Language.text("Tasarruf")
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        onClicked: card.session.setPowerProfile(card.saving ? "balanced" : "power-saver")
                        background: Rectangle { radius: Look.controlRadius; color: card.saving ? "#30d158" : saver.hovered ? Look.warm("#3dffe4c8") : "#26ffe4c8" }
                        contentItem: Words { text: saver.text; verticalAlignment: Text.AlignVCenter; color: card.saving ? "#0b2412" : Look.warm("#fbf4ec") }
                    }
                }
            }
        }
        Section {
            key: "buttons"; place: 6
            RowLayout {
                width: parent.width
                spacing: 7
                Small { objectName: "quickMic"; visible: !card.panel.nativeShell || card.devices.micReady === true; text: Language.text("Mikrofon"); symbol: on ? "mic-muted" : "microphone"; enabled: card.devices.micReady === true; on: card.devices.micMuted === true; onClicked: card.session.toggleDevice("microphone") }
                Small { objectName: "quickSnip"; visible: !card.panel.nativeShell; text: Language.text("Alan seç"); symbol: "scan"; enabled: card.panel.tools?.captureAvailable === true; onClicked: card.leave(() => card.panel.tools.captureScreenshot(true)) }
                Small { objectName: "quickNight"; text: card.panel.nativeShell && card.actions?.softwareDimmer !== false ? Language.text("Sıcak filtre") : Language.text("Gece"); symbol: "night"; on: card.actions?.nightLight ?? false; enabled: card.actions?.nightAvailable === true; onClicked: card.actions.toggleNightLight() }
                Small { objectName: "quickAwake"; text: Language.text("Uyanık"); symbol: "cup"; on: card.actions?.awake ?? false; enabled: !!card.actions; onClicked: card.actions.awake = !card.actions.awake }
                Small { objectName: "quickOutput"; text: card.panel.nativeShell ? Language.text("Mikser") : Language.text("Çıkış"); symbol: "headphones"; enabled: card.session.audioReady === true; onClicked: card.mixerRequested() }
            }
        }
        Section {
            key: "programs"; place: 7
            wanted: card.waiting.length > 0 && !card.panel.presentationMode
            Rectangle {
                id: background
                objectName: "quickBackground"
                width: parent.width; height: programs.implicitHeight + 40
                radius: Look.corner(15)
                color: Look.warm("#1fffe4c8")
                property string pointed: ""
                Words { x: 14; y: 10; width: parent.width - 28; text: card.editing ? Language.text("Göstermek istemediğine tıkla") : background.pointed || Language.text("Arka planda"); font.pixelSize: Look.captionSize; color: background.pointed ? Look.warm("#fbf4ec") : Look.warm("#cbbbab") }
                Flow {
                    id: programs
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 9; rightMargin: 9; topMargin: 31 }
                    spacing: 2
                    Repeater {
                        model: card.waiting
                        Button {
                            id: program
                            required property var modelData
                            required property int index
                            readonly property bool silent: card.muted.includes(modelData.name)
                            // Thin drawings made for a light panel are redrawn in white.
                            readonly property bool thin: !modelData.picture && /^(?:microphone|audio|network|battery|camera|bluetooth|input|notifications)|-(?:symbolic|panel|tray)$/.test(modelData.icon ?? "")
                            readonly property string known: thin ? "" : desktop.appIcon?.(modelData.name) ?? ""
                            opacity: silent ? 0.3 : 1
                            objectName: "quickProgram" + index
                            width: 36; height: 36
                            padding: 0
                            hoverEnabled: true
                            Accessible.name: modelData.name
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            onHoveredChanged: if (hovered) background.pointed = modelData.name; else if (background.pointed === modelData.name) background.pointed = ""
                            onClicked: {
                                if (!card.editing) card.leave(() => card.tray.activate(modelData.id))
                                else card.panel.quickHiddenPrograms = silent ? card.muted.filter(name => name !== modelData.name) : card.muted.concat([modelData.name])
                            }
                            background: Rectangle { radius: Look.corner(11); color: program.hovered ? Look.warm("#30ffe4c8") : "transparent"; border { width: program.visualFocus ? 1.5 : 0; color: Look.warm("#fbf4ec") } }
                            contentItem: Item {
                                Image {
                                    id: picture
                                    anchors.centerIn: parent
                                    width: 24; height: 24
                                    sourceSize: Qt.size(72, 72)
                                    fillMode: Image.PreserveAspectFit
                                    source: program.known ? "image://desktop-icons/app/" + program.known : program.modelData.picture
                                        || (program.modelData.icon ? "image://desktop-icons/" + (program.thin ? "symbol/" : "app/") + program.modelData.icon : "")
                                }
                                Words { anchors.centerIn: parent; visible: picture.status !== Image.Ready; text: program.modelData.name.charAt(0).toLocaleUpperCase(); font.pixelSize: Look.type(14) }
                            }
                        }
                    }
                }
            }
        }
        Flow {
            objectName: "quickAdd"
            Layout.fillWidth: true
            visible: card.editing && card.hiddenSections.length > 0
            spacing: 6
            Repeater {
                model: card.editing ? card.hiddenSections.filter(entry => card.sections[entry]) : []
                Button {
                    id: adder
                    required property string modelData
                    objectName: "quickAdd-" + modelData
                    height: 28
                    leftPadding: 11; rightPadding: 11; topPadding: 0; bottomPadding: 0
                    hoverEnabled: true
                    text: "+ " + card.sections[modelData]
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: card.showSection(modelData, true)
                    background: Rectangle { radius: Look.corner(11); color: adder.hovered ? Look.warm("#3dffe4c8") : Look.warm("#1fffe4c8") }
                    contentItem: Words { text: adder.text; font.pixelSize: Look.captionSize; verticalAlignment: Text.AlignVCenter }
                }
            }
        }
    }
    }

    // Networks, devices and the ways to leave slide in over the sections.
    Item {
        id: lists
        objectName: "quickDetail"
        anchors { fill: parent; margins: 14 }
        visible: opacity > 0
        opacity: card.detail ? 1 : 0
        transform: Translate { x: card.detail ? 0 : 44; Behavior on x { NumberAnimation { duration: Look.time(210); easing.type: Easing.OutCubic } } }
        Behavior on opacity { NumberAnimation { duration: Look.time(160) } }
        property string shown: ""
        Connections { target: card; function onDetailChanged() { if (card.detail) lists.shown = card.detail } }
        readonly property var rows: shown === "wifi" ? Array.from(card.actions?.networks ?? []).map(row => ({ id: row.name, name: row.name, on: row.active, symbol: "wifi", strength: row.signal,
                detail: row.active ? Language.text("Bağlı") : row.known ? Language.text("Kayıtlı") : row.secure ? Language.text("Parola ister") : Language.text("Açık ağ") }))
            : shown === "bluetooth" ? Array.from(card.actions?.bluetooth ?? []).map(row => ({ id: row.address, name: row.name, on: row.connected, symbol: "bluetooth", strength: 100,
                detail: row.connected ? Language.text("Bağlı, kesmek için tıkla") : Language.text("Bağlanmak için tıkla") }))
            : [{ id: "lock", name: Language.text("Ekranı kilitle"), symbol: "lock" }, { id: "suspend", name: Language.text("Uykuya al"), symbol: "night" },
                { id: "restart", name: Language.text("Yeniden başlat"), symbol: "refresh" }, { id: "shutdown", name: Language.text("Kapat"), symbol: "power" }]
                .map(row => Object.assign({ on: false, strength: 100, detail: "" }, row))
        function use(row) {
            if (shown === "wifi") card.actions.join(row.id)
            else if (shown === "bluetooth") card.actions.toggleBluetooth(row.id)
            else card.leave(() => row.id === "lock" ? desktop.sessionActions.lock() : row.id === "suspend" ? desktop.sessionActions.suspend()
                : row.id === "restart" ? desktop.restartComputer() : desktop.shutdownComputer())
        }
        RowLayout {
            id: top
            width: parent.width
            height: 34
            spacing: 10
            Round { objectName: "quickBack"; text: Language.text("Geri"); symbol: "back"; onClicked: card.detail = "" }
            Words { Layout.fillWidth: true; font.pixelSize: Look.type(15); font.weight: Font.Bold; text: lists.shown === "wifi" ? "Wi-Fi" : lists.shown === "bluetooth" ? "Bluetooth" : Language.text("Oturum") }
            Round { visible: lists.shown !== "power"; text: Language.text("Ağ ve cihaz ayarları"); symbol: "gear"; onClicked: card.leave(() => card.panel.launch(lists.shown === "wifi" ? "kcm_networkmanagement.desktop" : "kcm_bluetooth.desktop")) }
        }
        ListView {
            id: choices
            objectName: "quickChoices"
            anchors { left: parent.left; right: parent.right; top: top.bottom; bottom: parent.bottom; topMargin: 11 }
            clip: true
            spacing: 5
            boundsBehavior: Flickable.StopAtBounds
            model: lists.rows
            delegate: Button {
                id: choice
                required property var modelData
                required property int index
                readonly property bool busy: card.actions?.working === modelData.id
                objectName: "quickChoice" + index
                width: ListView.view.width
                height: 46
                padding: 0
                hoverEnabled: true
                Accessible.name: modelData.name + ", " + modelData.detail
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: lists.use(modelData)
                background: Rectangle { radius: Look.corner(14); color: choice.modelData.on ? Look.warm("#d99f63") : choice.hovered ? Look.warm("#30ffe4c8") : Look.warm("#1fffe4c8") }
                contentItem: Item {
                    SymbolIcon { id: sign; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; name: choice.modelData.symbol; opacity: 0.35 + 0.65 * choice.modelData.strength / 100; ink: choice.modelData.on ? Look.warm("#1c120b") : Look.warm("#fbf4ec") }
                    Column {
                        anchors { left: sign.right; leftMargin: 13; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        Words { width: parent.width; text: choice.modelData.name; font.pixelSize: Look.type(13); color: choice.modelData.on ? Look.warm("#1c120b") : Look.warm("#fbf4ec") }
                        Words { width: parent.width; visible: text !== ""; text: choice.busy ? Language.text("Bağlanıyor…") : choice.modelData.detail; font.pixelSize: Look.type(10); font.weight: Font.Medium; color: choice.modelData.on ? Look.warm("#5c3d1f") : Look.warm("#b8a797") }
                    }
                }
            }
            Words { anchors.centerIn: parent; visible: choices.count === 0; text: lists.shown === "wifi" ? Language.text("Ağlar aranıyor…") : Language.text("Eşleşmiş cihaz yok"); color: Look.warm("#b8a797") }
        }
    }
}
