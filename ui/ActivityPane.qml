import QtQuick
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: activity
    required property var panel
    readonly property var media: panel.session.media ?? ({})
    readonly property real duration: media.duration ?? 0
    readonly property real position: {
        const reported = media.position ?? -1
        if (reported < 0)
            return -1
        const sinceSample = media.playing && media.sampledAt
            ? Math.max(0, panel.clock.getTime() - media.sampledAt) * (media.rate ?? 1) : 0
        return duration > 0 ? Math.min(duration, reported + sinceSample) : reported + sinceSample
    }
    spacing: 7

    function formatPosition(milliseconds) {
        const seconds = Math.floor(milliseconds / 1000)
        return Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0")
    }

    SectionHeading { panel: activity.panel; title: Language.text("Medya ve odak"); Layout.fillWidth: true }
    PanelCard {
        Layout.fillWidth: true
        Layout.preferredHeight: activity.position >= 0 ? 126 : 102
        radius: 13
        light: activity.media.playing ? 0.8 : 0

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 9
            spacing: 7
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Rectangle {
                    Layout.preferredWidth: 44
                    Layout.preferredHeight: 44
                    radius: 9
                    color: Qt.alpha(activity.panel.accent, 0.15)
                    clip: true
                    Image {
                        id: cover
                        anchors.fill: parent
                        source: activity.panel.cover?.image?.toString() || (activity.media.artwork ?? "")
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(96, 96)
                        visible: status === Image.Ready
                    }
                    SymbolIcon {
                        anchors.centerIn: parent
                        width: 22
                        height: width
                        visible: !cover.visible
                        name: "disc"
                        ink: activity.panel.ink
                        opacity: 0.78
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: activity.media.title || (activity.media.available ? activity.media.player || Language.text("Medya") : Language.text("Medya"))
                        color: activity.panel.ink
                        font { family: activity.panel.typeface; pixelSize: 14; weight: Font.DemiBold }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        AppBadge {
                            Layout.preferredWidth: 15
                            Layout.preferredHeight: 15
                            visible: known
                            brand: activity.media.brand ?? ""
                            app: activity.media.app ?? ""
                        }
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: activity.media.available
                                ? [activity.media.artist, activity.media.album].filter(Boolean).join(" · ")
                                    || activity.panel.mediaSource || Language.text("Bağlı oynatıcı")
                                : Language.text("Bir uygulamada oynatmayı başlat")
                            color: activity.panel.muted
                            font { family: activity.panel.typeface; pixelSize: 11 }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                visible: activity.position >= 0
                spacing: 8
                Text {
                    objectName: "mediaElapsed"
                    text: activity.formatPosition(Math.max(0, activity.position))
                    color: activity.panel.muted
                    font { family: activity.panel.typeface; pixelSize: 10 }
                }
                PanelSlider {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                    visible: activity.duration > 0
                    enabled: !!activity.media.canSeek
                    from: 0; to: Math.max(1, activity.duration); follows: Math.max(0, activity.position)
                    live: false
                    Accessible.name: Language.text("Oynatma konumu")
                    onChosen: target => activity.panel.session.seekMedia(target)
                }
                Item { Layout.fillWidth: true; visible: activity.duration <= 0 }
                Text {
                    objectName: "mediaDuration"
                    visible: activity.duration > 0
                    text: activity.formatPosition(activity.duration)
                    color: activity.panel.muted
                    font { family: activity.panel.typeface; pixelSize: 10 }
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 7
                visible: activity.media.available === true
                PanelButton {
                    enabled: activity.media.previous === true
                    text: Language.text("Önceki parça")
                    symbol: "previous"
                    iconOnly: true
                    iconSize: 16
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 27
                    onClicked: activity.panel.session.mediaCommand("Previous")
                }
                PanelButton {
                    objectName: "mediaToggle"
                    enabled: activity.media.playing ? activity.media.pausable === true : activity.media.playable === true
                    text: activity.media.playing ? Language.text("Duraklat") : Language.text("Oynat")
                    symbol: activity.media.playing ? "pause" : "play"
                    iconOnly: true
                    iconSize: 17
                    selected: true
                    accent: activity.panel.accent
                    Layout.preferredWidth: 37
                    Layout.preferredHeight: 27
                    onClicked: activity.panel.session.mediaCommand("PlayPause")
                }
                PanelButton {
                    enabled: activity.media.next === true
                    text: Language.text("Sonraki parça")
                    symbol: "next"
                    iconOnly: true
                    iconSize: 16
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 27
                    onClicked: activity.panel.session.mediaCommand("Next")
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            text: activity.panel?.focusProjectName ? Language.text("Odak · %1").arg(activity.panel.focusProjectName) : Language.text("Odak sayacı")
            color: activity.panel.muted
            font { family: activity.panel.typeface; pixelSize: 11; weight: Font.DemiBold }
        }
        Text {
            visible: activity.panel.timerFinished
            text: Language.text("Süre doldu")
            color: activity.panel.accent
            font { family: activity.panel.typeface; pixelSize: 11; weight: Font.DemiBold }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        CompactCheckBox {
            text: Language.text("Sessiz odak")
            checked: activity.panel.focusQuietEnabled ?? false
            onToggled: activity.panel.focusQuietEnabled = checked
        }
        CompactCheckBox {
            text: Language.text("Onaylar")
            enabled: activity.panel.focusQuietEnabled ?? false
            checked: activity.panel.focusApprovals ?? true
            onToggled: activity.panel.focusApprovals = checked
        }
        CompactCheckBox {
            text: Language.text("Tamamlananlar")
            enabled: activity.panel.focusQuietEnabled ?? false
            checked: activity.panel.focusCompletions ?? false
            onToggled: activity.panel.focusCompletions = checked
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: activity.panel.focusQuietEnabled
        CompactCheckBox {
            objectName: "focusBuildFailuresToggle"
            text: Language.text("Derleme/test hataları")
            checked: activity.panel.focusBuildFailures
            onToggled: activity.panel.focusBuildFailures = checked
        }
        CompactCheckBox {
            objectName: "focusObsStatusToggle"
            text: Language.text("OBS durumu")
            checked: activity.panel.focusObsStatus
            onToggled: activity.panel.focusObsStatus = checked
        }
    }
    PanelCard {
        Layout.fillWidth: true
        Layout.preferredHeight: 117
        radius: 12
        light: activity.panel.timerRunning || activity.panel.timerFinished ? 0.8 : 0

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 9
            spacing: 6
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: activity.panel.timerText
                    color: activity.panel.ink
                    font { family: activity.panel.typeface; pixelSize: 33; weight: Font.DemiBold; letterSpacing: -1.7 }
                    Accessible.name: activity.panel.timerFinished ? Language.text("Odak süresi doldu") : Language.text("Kalan süre ") + text
                }
                PanelButton {
                    objectName: "timerReset"
                    text: Language.text("Sıfırla")
                    symbol: "refresh"
                    iconOnly: true
                    accent: activity.panel.accent
                    onClicked: activity.panel.selectTime(activity.panel.timerMinutes)
                }
                PanelButton {
                    objectName: "timerToggle"
                    text: activity.panel.timerRunning ? Language.text("Duraklat") : Language.text("Başlat")
                    symbol: activity.panel.timerRunning ? "pause" : "play"
                    selected: true
                    accent: activity.panel.accent
                    onClicked: activity.panel.toggleTimer()
                }
            }
            GlowBar {
                Layout.fillWidth: true
                Layout.preferredHeight: 4
                tone: activity.panel.accent
                progress: activity.panel.remainingSeconds / (activity.panel.timerMinutes * 60)
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: [5, 15, 25, 50]
                    delegate: Button {
                        id: option
                        required property int modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 25
                        hoverEnabled: true
                        text: modelData + Language.text(" dk")
                        onClicked: activity.panel.selectTime(modelData)
                        background: PanelCard {
                            radius: 8
                            lit: activity.panel.timerMinutes === option.modelData
                            hovered: option.hovered
                            focused: option.activeFocus
                        }
                        contentItem: Text {
                            text: option.text
                            color: activity.panel.ink
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            font { family: activity.panel.typeface; pixelSize: 12; weight: Font.Medium }
                        }
                    }
                }
            }
        }
    }
    Item { Layout.fillHeight: true }
}
