pragma ComponentBehavior: Bound
import QtQuick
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
    readonly property var waiting: Array.from(tray?.items ?? [])
    readonly property bool saving: devices.powerProfile === "power-saver"
    signal finished()
    function leave(action) { finished(); action() }
    implicitWidth: 306
    implicitHeight: body.implicitHeight + 28
    radius: 24
    gradient: Gradient {
        GradientStop { position: 0; color: "#1c120b" }
        GradientStop { position: 0.55; color: "#24170d" }
        GradientStop { position: 1; color: "#4a301a" }
    }
    border { width: 1; color: "#1fffd9b0" }

    component Words: Text {
        color: "#fbf4ec"
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: card.panel.typeface; pixelSize: 12; weight: Font.DemiBold }
    }
    component Round: Button {
        id: round
        property string symbol
        property bool on: false
        implicitWidth: 34; implicitHeight: 34
        padding: 0
        hoverEnabled: true
        Accessible.name: text
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle { radius: 17; color: round.on ? "#d99f63" : round.hovered ? "#3dffe4c8" : "#1fffe4c8"; border { width: round.visualFocus ? 1.5 : 0; color: "#fbf4ec" } }
        contentItem: Item { SymbolIcon { anchors.centerIn: parent; width: 17; height: 17; name: round.symbol; ink: round.on ? "#1c120b" : "#fbf4ec" } }
    }
    component Link: Button {
        id: link
        property string symbol
        property string detail
        property bool on: false
        Layout.fillWidth: true
        Layout.preferredWidth: 100
        Layout.preferredHeight: 92
        padding: 0
        hoverEnabled: true
        opacity: enabled ? 1 : 0.5
        Accessible.name: text + ", " + detail
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Rectangle {
            radius: 17
            color: link.on ? (link.hovered ? "#e5ad74" : "#d99f63") : link.hovered ? "#30ffe4c8" : "#1fffe4c8"
            border { width: link.visualFocus ? 1.5 : 0; color: "#fbf4ec" }
            Behavior on color { ColorAnimation { duration: 130 } }
        }
        contentItem: Item {
            Rectangle {
                x: 12; y: 11
                width: 34; height: 34; radius: 17
                color: link.on ? "#150d07" : "#2bffe4c8"
                SymbolIcon { anchors.centerIn: parent; width: 18; height: 18; name: link.symbol; ink: link.on ? "#e8ae74" : "#fbf4ec" }
            }
            Column {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 13; rightMargin: 8; bottomMargin: 9 }
                Words { width: parent.width; text: link.text; font.pixelSize: 13; color: link.on ? "#1c120b" : "#fbf4ec" }
                Words { width: parent.width; text: link.detail; font.pixelSize: 11; font.weight: Font.Medium; color: link.on ? "#5c3d1f" : "#b8a797" }
            }
        }
    }
    component Level: RowLayout {
        id: row
        property string symbol
        property color tone
        property int reading
        property int least: 0
        property alias name: level.objectName
        property string label
        signal adjusted(int percent)
        Layout.fillWidth: true
        opacity: enabled ? 1 : 0.45
        spacing: 9
        Slider {
            id: level
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            from: row.least; to: 100; stepSize: 1
            padding: 0
            hoverEnabled: true
            Accessible.name: row.label
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            Binding on value { when: !level.pressed && !sending.running; value: Math.max(row.least, Math.min(100, row.reading)); restoreMode: Binding.RestoreNone }
            onMoved: if (!sending.running) sending.start()
            Timer { id: sending; interval: 110; onTriggered: row.adjusted(Math.round(level.value)) }
            WheelHandler { onWheel: event => row.adjusted(Math.max(row.least, Math.min(100, row.reading + (event.angleDelta.y > 0 ? 5 : -5)))) }
            background: Rectangle {
                radius: 12
                color: "#1fffe4c8"
                border { width: level.visualFocus ? 1.5 : 0; color: "#fbf4ec" }
                Item {
                    width: parent.width * level.value / 100
                    height: parent.height
                    clip: true
                    Rectangle { width: level.width; height: level.height; radius: 12; color: row.tone }
                }
                SymbolIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 17; height: 17; name: row.symbol; ink: level.value > 12 ? "#1c120b" : "#fbf4ec" }
            }
            handle: Item {}
        }
        Words { Layout.preferredWidth: 25; horizontalAlignment: Text.AlignRight; text: Math.round(level.value); color: "#b8a797"; font.features: ({ "tnum": 1 }) }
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
        background: Rectangle { radius: 14; color: small.on ? "#d99f63" : small.hovered ? "#30ffe4c8" : "#1fffe4c8"; border { width: small.visualFocus ? 1.5 : 0; color: "#fbf4ec" } }
        contentItem: Item {
            SymbolIcon { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 10 } width: 18; height: 18; name: small.symbol; ink: small.on ? "#1c120b" : "#fbf4ec" }
            Words { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 7 } horizontalAlignment: Text.AlignHCenter; text: small.text; font.pixelSize: 10; color: small.on ? "#1c120b" : "#cbbbab" }
        }
    }

    ColumnLayout {
        id: body
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: 3
            spacing: 10
            Rectangle {
                Layout.preferredWidth: 38; Layout.preferredHeight: 34
                radius: 13
                gradient: Gradient { GradientStop { position: 0; color: "#ffc48a" } GradientStop { position: 1; color: "#d98a4a" } }
                Words { anchors.centerIn: parent; text: (desktop.accountName ?? "").charAt(0).toLocaleUpperCase() || "P"; color: "#2a1508"; font.pixelSize: 17; font.weight: Font.Bold }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Words { Layout.fillWidth: true; text: desktop.accountName || "Prizma"; font.pixelSize: 14; font.weight: Font.Bold }
                Words { Layout.fillWidth: true; text: Language.locale().toString(card.panel.clock, "d MMMM dddd"); font.pixelSize: 11; font.weight: Font.Medium; color: "#b8a797" }
            }
            Round { objectName: "quickQuiet"; text: Language.text("Oyun modu"); symbol: on ? "bell-off" : "gamepad"; on: card.panel.gameMode; enabled: !!card.panel.game; onClicked: card.panel.game.manual = !card.panel.game.manual }
            Round { objectName: "quickSettings"; text: Language.text("Ayarlar"); symbol: "gear"; onClicked: card.leave(() => card.panel.toggle("appearance", true)) }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Link {
                objectName: "quickWifi"
                text: "Wi-Fi"; symbol: "wifi"
                enabled: card.devices.wifiReady === true
                on: card.devices.wifiOn === true
                detail: !enabled ? Language.text("Yok") : on ? Language.text("Açık") : Language.text("Kapalı")
                onClicked: card.session.toggleDevice("wifi")
            }
            Link {
                objectName: "quickBluetooth"
                text: "Bluetooth"; symbol: "bluetooth"
                enabled: card.devices.bluetoothReady === true
                on: card.devices.bluetoothOn === true
                detail: !enabled ? Language.text("Yok") : on ? Language.text("Açık") : Language.text("Kapalı")
                onClicked: card.session.toggleDevice("bluetooth")
            }
        }
        Level {
            name: "quickBrightness"; label: Language.text("Parlaklık")
            symbol: "sun"; tone: "#e2f56b"; least: 1
            enabled: (card.devices.brightness ?? -1) >= 0
            reading: card.devices.brightness ?? 0
            onAdjusted: percent => card.session.setBrightness(percent)
        }
        Level {
            name: "quickVolume"; label: Language.text("Ses çıkışı")
            symbol: card.session.muted ? "muted" : "volume"; tone: "#f8e9dd"
            enabled: card.session.audioReady === true
            reading: card.session.volume ?? 0
            onAdjusted: percent => card.session.setVolume(percent)
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            visible: card.panel.batteryPercent >= 0
            radius: 15
            color: "#1fffe4c8"
            RowLayout {
                anchors { fill: parent; leftMargin: 14; rightMargin: 9 }
                spacing: 12
                ColumnLayout {
                    spacing: 0
                    Words { text: card.panel.batteryPercent + "%"; font.pixelSize: 16; font.weight: Font.Bold }
                    Words { text: card.panel.charging ? Language.text("Şarj oluyor") : card.panel.metrics.full ? Language.text("Dolu") : card.panel.metrics.plugged ? Language.text("Fişe takılı") : Language.text("Pilde"); font.pixelSize: 11; color: card.panel.charging || card.panel.metrics.full || card.panel.metrics.plugged ? "#30d158" : "#b8a797" }
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 9
                    radius: 4.5
                    color: "#24ffe4c8"
                    Rectangle { width: Math.max(height, parent.width * card.panel.batteryPercent / 100); height: parent.height; radius: 4.5; color: card.panel.batteryPercent <= 20 && !card.panel.charging ? "#ff453a" : "#30d158" }
                }
                Button {
                    id: saver
                    objectName: "quickSaver"
                    visible: Array.from(card.devices.powerProfiles ?? []).includes("power-saver")
                    Layout.preferredHeight: 32
                    leftPadding: 12; rightPadding: 12; topPadding: 0; bottomPadding: 0
                    hoverEnabled: true
                    text: Language.text("Tasarruf")
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: card.session.setPowerProfile(card.saving ? "balanced" : "power-saver")
                    background: Rectangle { radius: 12; color: card.saving ? "#30d158" : saver.hovered ? "#3dffe4c8" : "#26ffe4c8" }
                    contentItem: Words { text: saver.text; verticalAlignment: Text.AlignVCenter; color: card.saving ? "#0b2412" : "#fbf4ec" }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 7
            Small { objectName: "quickMic"; text: Language.text("Mikrofon"); symbol: on ? "mic-muted" : "microphone"; enabled: card.devices.micReady === true; on: card.devices.micMuted === true; onClicked: card.session.toggleDevice("microphone") }
            Small { objectName: "quickSnip"; text: Language.text("Alan seç"); symbol: "scan"; enabled: card.panel.tools?.captureAvailable === true; onClicked: card.leave(() => card.panel.tools.captureScreenshot(true)) }
            Small { text: Language.text("Gece"); symbol: "night"; onClicked: card.leave(() => card.panel.launch("kcm_nightlight.desktop")) }
            Small { objectName: "quickOutput"; text: Language.text("Çıkış"); symbol: "headphones"; onClicked: card.leave(() => card.panel.toggle("mixer", true)) }
            Small { objectName: "quickLock"; text: Language.text("Kilitle"); symbol: "lock"; enabled: desktop.sessionActions?.canLock ?? false; onClicked: card.leave(() => desktop.sessionActions.lock()) }
        }
        Rectangle {
            id: background
            objectName: "quickBackground"
            Layout.fillWidth: true
            Layout.preferredHeight: programs.implicitHeight + 46
            visible: card.waiting.length > 0 && !card.panel.presentationMode
            radius: 15
            color: "#1fffe4c8"
            property string pointed: ""
            Words { x: 14; y: 10; width: parent.width - 28; text: background.pointed || Language.text("Arka planda"); font.pixelSize: 11; color: background.pointed ? "#fbf4ec" : "#cbbbab" }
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
                        readonly property string known: desktop.appIcon?.(modelData.name) ?? ""
                        objectName: "quickProgram" + index
                        width: 36; height: 36
                        padding: 0
                        hoverEnabled: true
                        Accessible.name: modelData.name
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        onHoveredChanged: if (hovered) background.pointed = modelData.name; else if (background.pointed === modelData.name) background.pointed = ""
                        onClicked: card.leave(() => card.tray.activate(modelData.id))
                        background: Rectangle { radius: 11; color: program.hovered ? "#30ffe4c8" : "transparent"; border { width: program.visualFocus ? 1.5 : 0; color: "#fbf4ec" } }
                        contentItem: Item {
                            Image {
                                id: picture
                                anchors.centerIn: parent
                                width: 24; height: 24
                                sourceSize: Qt.size(72, 72)
                                fillMode: Image.PreserveAspectFit
                                source: program.known ? "image://desktop-icons/app/" + program.known : program.modelData.picture
                                    || (program.modelData.icon ? "image://desktop-icons/" + (/^(?:microphone|audio|network|battery|camera|bluetooth|input|notifications)-|-(?:symbolic|panel|tray)$/.test(program.modelData.icon) ? "symbol/" : "app/") + program.modelData.icon : "")
                            }
                            Words { anchors.centerIn: parent; visible: picture.status !== Image.Ready; text: program.modelData.name.charAt(0).toLocaleUpperCase(); font.pixelSize: 14 }
                        }
                    }
                }
            }
        }
    }
}
