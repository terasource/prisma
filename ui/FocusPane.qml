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
    readonly property bool durationEditable: !watch && !running
    property bool editingDuration: false
    onDurationEditableChanged: if (!durationEditable) editingDuration = false
    // A draft only changes the timer on Enter, never on blur or outside click.
    TapHandler {
        enabled: activity.editingDuration
        onTapped: point => {
            if (!activity.editingDuration) return
            const p = customMinutes.mapFromItem(activity, point.position.x, point.position.y)
            if (p.x < 0 || p.y < 0 || p.x >= customMinutes.width || p.y >= customMinutes.height)
                activity.editingDuration = false
        }
    }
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
        Layout.preferredHeight: 117
        radius: Look.controlRadius
        light: activity.running || activity.panel.timerFinished ? 0.8 : 0

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 9
            spacing: 6
            RowLayout {
                Layout.fillWidth: true
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: reading.implicitHeight
                    Button {
                        id: reading
                        objectName: "focusReading"
                        anchors.fill: parent
                        padding: 0
                        text: activity.watch ? activity.panel.watchText : activity.panel.timerText
                        enabled: activity.durationEditable
                        visible: !activity.editingDuration
                        hoverEnabled: enabled
                        Accessible.name: activity.watch ? Language.text("Kronometre") + " " + text
                            : activity.durationEditable ? Language.text("Özel süre (1–180 dakika)") + " · " + text
                            : activity.panel.timerFinished ? Language.text("Odak süresi doldu") : Language.text("Kalan süre ") + text
                        Accessible.description: activity.durationEditable ? Language.text("Özel süre (1–180 dakika)") : ""
                        background: Rectangle {
                            radius: Look.smallRadius
                            color: reading.hovered ? Qt.alpha(activity.panel.accent, 0.08) : "transparent"
                            border.width: reading.visualFocus ? 1 : 0
                            border.color: activity.panel.accent
                        }
                        contentItem: Text {
                            text: reading.text
                            color: activity.panel.ink
                            verticalAlignment: Text.AlignVCenter
                            font { family: activity.panel.typeface; pixelSize: Look.type(33); weight: Font.DemiBold; letterSpacing: -1.7 }
                        }
                        HoverHandler { cursorShape: reading.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
                        PanelToolTip { parent: reading; text: Language.text("Özel süre (1–180 dakika)"); visible: reading.enabled && reading.hovered && !reading.down }
                        onClicked: {
                            if (!activity.durationEditable) return
                            customMinutes.text = String(activity.panel.timerMinutes)
                            activity.editingDuration = true
                            customMinutes.forceActiveFocus()
                            customMinutes.selectAll()
                        }
                    }
                    PanelTextField {
                        id: customMinutes
                        objectName: "focusCustomMinutes"
                        anchors.fill: parent
                        visible: activity.editingDuration
                        enabled: activity.durationEditable
                        leftPadding: 2
                        rightPadding: minutesUnit.implicitWidth + Look.unit * 2
                        font { family: activity.panel.typeface; pixelSize: Look.type(33); weight: Font.DemiBold; letterSpacing: -1.7 }
                        placeholderText: "1–180"
                        Accessible.name: Language.text("Özel süre (1–180 dakika)")
                        inputMethodHints: Qt.ImhDigitsOnly
                        maximumLength: 3
                        validator: IntValidator { bottom: 1; top: 180 }
                        readonly property bool validMinutes: acceptableInput && /^[0-9]{1,3}$/.test(text)
                            && Number(text) >= 1 && Number(text) <= 180
                        onActiveFocusChanged: if (!activeFocus) activity.editingDuration = false
                        onAccepted: {
                            if (!activity.durationEditable || !validMinutes) return
                            activity.panel.selectTime(Number(text))
                            activity.editingDuration = false
                            reading.forceActiveFocus()
                        }
                        Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Escape) event.accepted = true }
                        Keys.onEscapePressed: event => {
                            activity.editingDuration = false
                            reading.forceActiveFocus()
                            event.accepted = true
                        }
                    }
                    Text {
                        id: minutesUnit
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: Look.unit }
                        visible: activity.editingDuration
                        text: Language.text(" dk")
                        color: activity.panel.muted
                        font { family: activity.panel.typeface; pixelSize: Look.captionSize }
                    }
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
                objectName: "focusProgress"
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
        }
    }
    Item { Layout.fillHeight: true }
}
