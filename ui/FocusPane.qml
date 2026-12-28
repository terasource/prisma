import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// The focus timer and what may interrupt it.
ColumnLayout {
    id: activity
    required property var panel
    readonly property bool watch: panel.showStopwatch
    readonly property bool running: watch ? panel.watchStarted > 0 : panel.timerRunning
    spacing: 9
    SectionHeading { panel: activity.panel; title: Language.text("Odak"); Layout.fillWidth: true }
    RowLayout {
        Layout.fillWidth: true
        PanelButton {
            objectName: "watchMode"
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            text: Language.text("Kronometre")
            symbol: "timer"
            selected: activity.watch
            accent: activity.panel.accent
            onClicked: activity.panel.showStopwatch = true
        }
        PanelButton {
            objectName: "countdownMode"
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            text: Language.text("Geri sayım")
            symbol: "clock"
            selected: !activity.watch
            accent: activity.panel.accent
            onClicked: activity.panel.showStopwatch = false
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !activity.watch && (!!activity.panel.focusProjectName || activity.panel.timerFinished)
        Text {
            Layout.fillWidth: true
            text: activity.panel?.focusProjectName ? Language.text("Odak · %1").arg(activity.panel.focusProjectName) : Language.text("Odak sayacı")
            color: activity.panel.muted
            font { family: activity.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
        }
        Text {
            visible: activity.panel.timerFinished
            text: Language.text("Süre doldu")
            color: activity.panel.accent
            font { family: activity.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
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
        Layout.preferredHeight: activity.watch ? 117 : 151
        radius: Look.controlRadius
        light: activity.running || activity.panel.timerFinished ? 0.8 : 0

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 9
            spacing: 6
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    objectName: "focusReading"
                    text: activity.watch ? activity.panel.watchText : activity.panel.timerText
                    color: activity.panel.ink
                    font { family: activity.panel.typeface; pixelSize: Look.type(33); weight: Font.DemiBold; letterSpacing: -1.7 }
                    Accessible.name: activity.watch ? Language.text("Kronometre") + " " + text : activity.panel.timerFinished ? Language.text("Odak süresi doldu") : Language.text("Kalan süre ") + text
                }
                PanelButton {
                    objectName: "timerReset"
                    text: Language.text("Sıfırla")
                    symbol: "refresh"
                    iconOnly: true
                    accent: activity.panel.accent
                    onClicked: activity.watch ? activity.panel.toggleStopwatch(true) : activity.panel.selectTime(activity.panel.timerMinutes)
                }
                PanelButton {
                    objectName: "timerToggle"
                    text: activity.running ? Language.text("Duraklat") : Language.text("Başlat")
                    symbol: activity.running ? "pause" : "play"
                    selected: true
                    accent: activity.panel.accent
                    onClicked: activity.watch ? activity.panel.toggleStopwatch(false) : activity.panel.toggleTimer()
                }
            }
            GlowBar {
                visible: !activity.watch
                Layout.fillWidth: true
                Layout.preferredHeight: 4
                tone: activity.panel.accent
                progress: activity.panel.remainingSeconds / (activity.panel.timerMinutes * 60)
            }
            RowLayout {
                Layout.fillWidth: true
                visible: !activity.watch
                spacing: 6
                Repeater {
                    model: [5, 15, 25, 50]
                    delegate: Button {
                        id: option
                        required property int modelData
                        objectName: "focusPreset" + modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 25
                        hoverEnabled: true
                        text: modelData + Language.text(" dk")
                        onClicked: activity.panel.selectTime(modelData)
                        background: PanelCard {
                            radius: Look.smallRadius
                            lit: activity.panel.timerMinutes === option.modelData
                            hovered: option.hovered
                            focused: option.activeFocus
                        }
                        contentItem: Text {
                            text: option.text
                            color: activity.panel.ink
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            font { family: activity.panel.typeface; pixelSize: Look.bodySize; weight: Font.Medium }
                        }
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: !activity.watch
                spacing: 6
                Text {
                    Layout.fillWidth: true
                    text: Language.text("Özel süre")
                    color: activity.panel.muted
                    font { family: activity.panel.typeface; pixelSize: Look.captionSize }
                }
                PanelTextField {
                    id: customMinutes
                    objectName: "focusCustomMinutes"
                    Layout.preferredWidth: 96
                    Layout.preferredHeight: 28
                    enabled: !activity.running
                    placeholderText: Language.text("1–180 dk")
                    Accessible.name: Language.text("Özel süre (1–180 dakika)")
                    inputMethodHints: Qt.ImhDigitsOnly
                    maximumLength: 3
                    validator: IntValidator { bottom: 1; top: 180 }
                    readonly property bool validMinutes: acceptableInput && /^[0-9]{1,3}$/.test(text)
                        && Number(text) >= 1 && Number(text) <= 180
                    function applyDuration() {
                        if (!activity.watch && !activity.running && validMinutes) {
                            activity.panel.selectTime(Number(text))
                            clear()
                        }
                    }
                    onAccepted: applyDuration()
                }
                PanelButton {
                    objectName: "focusCustomApply"
                    Layout.preferredHeight: 28
                    text: Language.text("Uygula")
                    enabled: customMinutes.enabled && customMinutes.validMinutes
                    accent: activity.panel.accent
                    onClicked: customMinutes.applyDuration()
                }
            }
        }
    }
    Item { Layout.fillHeight: true }
}
