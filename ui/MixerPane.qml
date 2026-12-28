pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "ViewPresence.js" as ViewPresence
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: mixer
    required property var panel
    readonly property var studio: panel.nativeHub ?? panel.studio
    readonly property var audio: studio?.audio ?? ({})
    readonly property var players: Array.from(audio.players ?? [])
    // The list changes only when a program comes or goes, so a slider being dragged is never rebuilt.
    property var keys: []
    onPlayersChanged: {
        const next = players.map(player => player.key)
        if (next.join("\n") !== keys.join("\n")) keys = next
    }
    spacing: Look.gap
    Component.onCompleted: if (studio) { ViewPresence.acquire(studio, "mixing"); studio.refreshAudio() }
    Component.onDestruction: if (studio) ViewPresence.release(studio, "mixing")

    component Level: RowLayout {
        id: level
        required property string label
        required property int reading
        property bool silent: false
        property string app: ""
        property string symbol: "volume"
        property string sliderName: ""
        signal adjusted(int percent)
        signal toggled()
        spacing: 10
        AppBadge {
            Layout.preferredWidth: 26
            Layout.preferredHeight: 26
            app: level.app
            symbol: level.symbol
            opacity: level.silent ? 0.45 : 1
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: level.label
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: mixer.panel.ink
                    font { family: mixer.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                }
                Text {
                    text: level.silent ? Language.text("Sessiz") : Math.round(slider.pressed ? slider.value : level.reading) + "%"
                    color: mixer.panel.muted
                    font { family: mixer.panel.typeface; pixelSize: Look.captionSize }
                }
            }
            PanelSlider {
                id: slider
                objectName: level.sliderName
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                accent: mixer.panel.accent
                opacity: level.silent ? 0.45 : 1
                from: 0; to: 100; stepSize: 1
                Accessible.name: level.label
                Binding on value {
                    when: !slider.pressed && !sending.running
                    value: Math.min(100, level.reading)
                }
                // Heard while dragging, without a command for every pixel.
                onMoved: if (!sending.running) sending.start()
                Timer { id: sending; interval: 110; onTriggered: level.adjusted(Math.round(slider.value)) }
            }
        }
        PanelButton {
            objectName: level.sliderName + "Mute"
            Layout.preferredWidth: 30
            Layout.preferredHeight: 30
            iconOnly: true
            iconSize: 15
            symbol: level.silent ? "muted" : "volume"
            iconInk: level.silent ? "#ff9d8f" : mixer.panel.ink
            text: level.silent ? Language.text("Sesi aç") : Language.text("Sessize al")
            accent: mixer.panel.accent
            onClicked: level.toggled()
        }
    }

    SectionHeading { panel: mixer.panel; title: Language.text("Ses karıştırıcısı"); Layout.fillWidth: true }

    PanelCard {
        Layout.fillWidth: true
        Layout.preferredHeight: 56
        Level {
            anchors { fill: parent; leftMargin: 11; rightMargin: 9 }
            enabled: mixer.panel.session.audioReady === true
            sliderName: "mixerMaster"
            label: Language.text("Genel ses")
            reading: mixer.panel.session.volume ?? 0
            silent: mixer.panel.session.muted === true
            onAdjusted: percent => mixer.panel.session.setVolume(percent)
            onToggled: mixer.panel.session.toggleMute()
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        ListView {
            id: list
            objectName: "mixerApps"
            anchors.fill: parent
            anchors.leftMargin: 11
            clip: true
            spacing: 6
            boundsBehavior: Flickable.StopAtBounds
            model: mixer.keys
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Level {
                required property string modelData
                readonly property var player: mixer.players.find(entry => entry.key === modelData) ?? ({})
                width: ListView.view.width - 9
                sliderName: "mixer-" + modelData
                app: player.app ?? ""
                symbol: "disc"
                label: desktop.windowApp?.("", player.app ?? "")?.name || player.name || player.app || ""
                reading: player.volume ?? 0
                silent: player.muted === true
                onAdjusted: percent => mixer.studio.setPlayerVolume(player.indexes, percent)
                onToggled: mixer.studio.mutePlayer(player.indexes, !silent)
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: "volume"
            title: Language.text("Şu an ses çıkaran uygulama yok.")
        }
    }

    Text {
        Layout.fillWidth: true
        visible: mixer.panel.nativeShell && text !== ""
        text: mixer.panel.statusText ?? ""
        color: mixer.panel.muted
        wrapMode: Text.WordWrap
        font.pixelSize: Look.bodySize
    }
    Flow {
        Layout.fillWidth: true
        visible: outputs.count > 1
        spacing: 6
        Repeater {
            id: outputs
            model: mixer.audio.outputs ?? []
            PanelButton {
                required property var modelData
                width: Math.min(implicitWidth, mixer.width)
                height: 27
                text: modelData.label.length > 34 ? modelData.label.slice(0, 33) + "…" : modelData.label
                symbol: /head|kulak|buds|airpod/i.test(modelData.label) ? "headphones" : "volume"
                iconSize: 13
                accent: mixer.panel.accent
                selected: mixer.audio.output === modelData.name
                Accessible.description: Language.text("Ses çıkışı olarak seç")
                onClicked: if (!selected) mixer.studio.selectAudio(false, modelData.name)
            }
        }
    }
}
