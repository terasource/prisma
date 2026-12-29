pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// The microphone: whether anyone listens, whether it hears, and which devices are used.
RowLayout {
    id: page
    required property var panel
    readonly property var studio: panel.studio
    readonly property var audio: studio?.audio ?? ({})
    readonly property bool muted: audio.inputMuted === true
    readonly property var listeners: Array.from(audio.apps ?? [])
    readonly property bool live: listeners.length > 0
    readonly property color tone: muted ? "#ff453a" : live ? "#30d158" : Look.quiet
    readonly property bool compactCall: panel.cloneReferenceDensity === true
    spacing: compactCall ? 12 : 22
    Component.onCompleted: if (studio) studio.refreshAudio()
    Component.onDestruction: studio?.stopMeter()

    ColumnLayout {
        Layout.preferredWidth: page.compactCall ? 110 : 128
        Layout.maximumWidth: Layout.preferredWidth
        Layout.alignment: Qt.AlignVCenter
        spacing: page.compactCall ? 5 : 9
        Button {
            id: talk
            objectName: "callMute"
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: page.compactCall ? 84 : 104; Layout.preferredHeight: Layout.preferredWidth
            padding: 0
            hoverEnabled: true
            enabled: !!page.studio && page.audio.available === true
            Accessible.name: page.muted ? Language.text("Mikrofonu aç") : Language.text("Mikrofonu kapat")
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            onClicked: page.studio.muteAudio(true)
            background: Item {
                Rectangle { anchors.centerIn: parent; property real reach: page.studio?.measuring ? 14 * Math.min(1, (page.studio.level ?? 0) * 3) : page.live && !page.muted ? 6 : 0
                    width: (page.compactCall ? 64 : 88) + 2 * reach; height: width; radius: width / 2; color: Qt.alpha(page.tone, 0.2)
                    Behavior on reach { NumberAnimation { duration: Look.time(90) } } }
                Rectangle { anchors.centerIn: parent; width: page.compactCall ? 64 : 88; height: width; radius: width / 2; color: Qt.rgba(page.tone.r * 0.3, page.tone.g * 0.3, page.tone.b * 0.3, 1)
                    border { width: 2.5; color: page.tone } }
            }
            contentItem: Item { SymbolIcon { anchors.centerIn: parent; width: page.compactCall ? 26 : 34; height: width; name: page.muted ? "mic-muted" : "microphone"; ink: "#ffffff" } }
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: page.muted ? Language.text("Mikrofon kapalı") : page.live ? Language.text("Seni duyuyor") : Language.text("Mikrofon boşta")
            color: page.tone
            font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
        }
        Text {
            Layout.fillWidth: true
            Layout.topMargin: page.compactCall ? -3 : -7
            horizontalAlignment: Text.AlignHCenter
            text: page.muted ? Language.text("Açmak için tıkla") : Language.text("Kapatmak için tıkla")
            color: Look.quiet
            font { family: page.panel.typeface; pixelSize: Look.captionSize }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        spacing: page.compactCall ? 4 : Look.gap
        RowLayout {
            spacing: 10
            Text {
                objectName: "callTime"
                text: page.live && page.panel.callSince > 0 ? page.panel.spanText(page.panel.clock.getTime() - page.panel.callSince) : "0:00"
                color: page.live ? "#ffffff" : "#5a5a5f"
                font { family: page.panel.typeface; pixelSize: Look.type(page.compactCall ? 26 : 29); weight: Look.heavy; features: ({ "tnum": 1 }) }
            }
            Rectangle {
                visible: page.live
                implicitWidth: liveText.implicitWidth + 28; implicitHeight: page.compactCall ? 19 : 22
                radius: Look.corner(11)
                color: "#12351d"
                Rectangle { x: 9; anchors.verticalCenter: parent.verticalCenter; width: 6; height: 6; radius: 3; color: "#30d158" }
                Text { id: liveText; anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter } text: Language.text("Açık"); color: "#30d158"; font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold } }
            }
        }
        Text {
            Layout.fillWidth: true
            text: page.live ? page.listeners.join(", ") : Language.text("Şu an mikrofonu kullanan yok")
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Look.soft
            font { family: page.panel.typeface; pixelSize: page.compactCall ? Look.type(10) : Look.bodySize; weight: Font.Medium }
        }
        component Device: Rectangle {
            id: device
            required property bool input
            Layout.fillWidth: true
            Layout.preferredHeight: page.compactCall ? 27 : 38
            radius: Look.corner(13)
            color: Look.card
            clip: true
            Rectangle {
                visible: device.input && page.studio?.measuring === true
                anchors { left: parent.left; bottom: parent.bottom }
                width: parent.width * Math.min(1, (page.studio?.level ?? 0) * 2.5)
                height: 3
                color: "#30d158"
                Behavior on width { NumberAnimation { duration: Look.time(80) } }
            }
            SymbolIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16; name: device.input ? "microphone" : "headphones"; ink: "#d5d5d9" }
            PanelComboBox {
                objectName: device.input ? "callInput" : "callOutput"
                anchors { left: parent.left; leftMargin: 34; right: test.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                height: page.compactCall ? 24 : 32
                flat: true
                textRole: "label"; valueRole: "name"
                model: (device.input ? page.audio.inputs : page.audio.outputs) ?? []
                currentIndex: model.findIndex(entry => entry.name === (device.input ? page.audio.input : page.audio.output))
                displayText: currentText || (device.input ? Language.text("Mikrofon bulunamadı") : Language.text("Hoparlör bulunamadı"))
                onActivated: page.studio.selectAudio(device.input, currentValue)
            }
            PanelButton {
                id: test
                objectName: device.input ? "callTestInput" : "callTestOutput"
                anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
                height: page.compactCall ? 22 : 28
                fontSize: 11
                text: device.input && page.studio?.measuring ? Language.text("Durdur") : Language.text("Dene")
                selected: device.input && page.studio?.measuring === true
                onClicked: if (!device.input) page.studio.testSpeaker(); else if (page.studio.measuring) page.studio.stopMeter(); else page.studio.startMeter()
            }
        }
        Device { input: false }
        Device { input: true }
        RowLayout {
            spacing: 7
            PanelButton { objectName: "callCamera"; Layout.preferredHeight: page.compactCall ? 25 : 30; text: Language.text("Kamerayı dene"); symbol: "camera"; iconSize: 14; onClicked: page.panel.openStudio(1) }
            PanelButton { objectName: "callMixer"; Layout.preferredHeight: page.compactCall ? 25 : 30; iconOnly: page.compactCall; text: Language.text("Ses karıştırıcısı"); symbol: "sliders"; iconSize: 14; onClicked: page.panel.toggle("mixer", true) }
        }
    }
}
