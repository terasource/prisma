pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "ViewPresence.js" as ViewPresence
import "Tones.js" as Tones
import QtQuick.Controls
import QtQuick.Layouts

// What one wants to reach without leaving a game: readings, sound, capture and the counter of frames.
ColumnLayout {
    id: page
    required property var panel
    readonly property var game: panel.game
    readonly property var graphics: game?.graphics ?? ({})
    readonly property var metrics: panel.metrics ?? ({})
    readonly property var studio: panel.studio
    // The loudest two; the full mixer is a page of its own.
    readonly property var players: Array.from(studio?.audio?.players ?? []).slice(0, 2)
    property var keys: []
    onPlayersChanged: { const next = players.map(player => player.key); if (next.join("\n") !== keys.join("\n")) keys = next }
    spacing: 9
    Component.onCompleted: { if (game) { game.hold(true); game.watching = true } if (studio) { ViewPresence.acquire(studio, "mixing"); studio.refreshAudio() } }
    Component.onDestruction: { if (game) { game.hold(false); game.watching = false } if (studio) ViewPresence.release(studio, "mixing") }

    component Gauge: PanelCard {
        id: gauge
        property string name
        property int value: -1
        property string detail: ""
        property color tone: "#0a84ff"
        Layout.fillWidth: true
        Layout.preferredWidth: 100
        Layout.preferredHeight: 74
        Column {
            anchors { fill: parent; margins: 11 }
            spacing: 3
            Row {
                width: parent.width
                Text { width: parent.width - amount.width; text: gauge.name; elide: Text.ElideRight; color: Look.soft; font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold } }
                Text { id: amount; text: gauge.detail; color: Look.soft; font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium } }
            }
            Text { text: gauge.value >= 0 ? gauge.value + "%" : "–"; color: page.panel.ink; font { family: page.panel.typeface; pixelSize: Look.type(21); weight: Look.heavy; features: ({ "tnum": 1 }) } }
            Rectangle {
                width: parent.width; height: 4; radius: 2
                color: Look.chip
                Rectangle { height: 4; radius: 2; width: parent.width * Math.max(0, Math.min(100, gauge.value)) / 100; color: gauge.value >= 95 ? "#ff453a" : gauge.tone; Behavior on width { NumberAnimation { duration: Look.time(300) } } }
            }
        }
    }
    component Volume: RowLayout {
        id: level
        required property string label
        required property int reading
        property string app: ""
        signal adjusted(int percent)
        spacing: 10
        AppBadge { Layout.preferredWidth: 22; Layout.preferredHeight: 22; app: level.app; symbol: "volume" }
        Text { Layout.preferredWidth: 104; text: level.label; textFormat: Text.PlainText; elide: Text.ElideRight; color: page.panel.ink; font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold } }
        PanelSlider {
            id: slider
            Layout.fillWidth: true
            Layout.preferredHeight: 22
            accent: page.panel.accent
            from: 0; to: 100; stepSize: 1
            Accessible.name: level.label
            Binding on value { when: !slider.pressed && !sending.running; value: Math.min(100, level.reading) }
            onMoved: if (!sending.running) sending.start()
            Timer { id: sending; interval: 110; onTriggered: level.adjusted(Math.round(slider.value)) }
        }
    }
    component Action: PanelButton {
        property color tone: Tones.of(symbol)
        Layout.fillWidth: true
        Layout.preferredWidth: 100
        Layout.preferredHeight: 42
        iconSize: 17
        iconInk: tone
    }

    SectionHeading { panel: page.panel; title: Language.text("Oyun paneli"); Layout.fillWidth: true }
    RowLayout {
        Layout.fillWidth: true
        spacing: Look.gap
        Gauge { name: Language.text("İşlemci"); value: page.metrics.cpu ?? -1; detail: page.metrics.cpuTemp >= 0 ? page.metrics.cpuTemp + "°" : ""; tone: "#0a84ff" }
        Gauge {
            objectName: "gameGraphics"
            readonly property bool known: page.graphics.use >= 0
            name: Language.text("Ekran kartı"); tone: "#30d158"
            value: known ? page.graphics.use : page.metrics.gpu ?? -1
            detail: known ? page.graphics.temperature + "°" : page.metrics.gpuTemp >= 0 ? page.metrics.gpuTemp + "°" : ""
        }
        Gauge {
            readonly property bool known: page.graphics.memoryTotal > 0
            name: known ? Language.text("Kart belleği") : Language.text("Bellek"); tone: "#ff9f0a"
            value: known ? Math.round(100 * page.graphics.memory / page.graphics.memoryTotal) : page.metrics.memory ?? -1
            detail: known ? Language.locale().toString(page.graphics.memory / 1024, "f", 1) + " GB" : ""
        }
    }
    PanelCard {
        Layout.fillWidth: true
        Layout.fillHeight: true
        ColumnLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 12; topMargin: 6; bottomMargin: 6 }
            spacing: 2
            Volume { Layout.fillWidth: true; label: Language.text("Genel ses"); reading: page.panel.session.volume ?? 0; onAdjusted: percent => page.panel.session.setVolume(percent) }
            Repeater {
                model: page.keys
                Volume {
                    required property string modelData
                    readonly property var player: page.players.find(entry => entry.key === modelData) ?? ({})
                    Layout.fillWidth: true
                    app: player.app ?? ""
                    label: desktop.windowApp?.("", player.app ?? "")?.name || player.name || ""
                    reading: player.volume ?? 0
                    onAdjusted: percent => page.studio.setPlayerVolume(player.indexes, percent)
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Look.gap
        Action { objectName: "gameFps"; text: "FPS"; symbol: "cpu"; selected: page.game?.showsFps ?? false; onClicked: page.game.showsFps = !page.game.showsFps }
        Action {
            objectName: "gameRecord"
            text: page.panel.recording ? page.panel.recordTime : Language.text("Kaydet")
            symbol: page.panel.recording ? "stop" : "dot"
            enabled: page.panel.recorder?.available ?? false
            onClicked: page.panel.toggleRecording()
        }
        Action {
            objectName: "gameMoment"
            text: Language.text("Son %1 sn").arg(page.panel.momentSeconds)
            symbol: "history"
            enabled: page.panel.canSaveMoment
            tipEnabled: true
            tipText: enabled ? Language.text("Son anı kaydet") : Language.text("Son an saklanmıyor")
            onClicked: { page.panel.mode = ""; page.panel.saveMoment() }
        }
        Action { objectName: "gameShot"; text: Language.text("Görüntü"); symbol: "camera"; enabled: page.panel.tools?.captureAvailable === true; onClicked: { page.panel.mode = ""; page.panel.tools.captureScreenshot(false) } }
        Action { objectName: "gameQuiet"; text: Language.text("Sessiz"); symbol: "bell-off"; selected: page.game?.manual ?? false; tipText: Language.text("Oyun modunu elle aç"); tipEnabled: true; onClicked: page.game.manual = !page.game.manual }
    }
}
