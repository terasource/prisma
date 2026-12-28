import QtQuick
import "."
import "Language.js" as Language
import "IslandAttention.js" as IslandAttention
import QtQuick.Controls
import QtQuick.Layouts

PanelWidgetSurface {
    id: island
    objectName: "activityIsland"
    readonly property bool coverPage: expanded && panel.mode === "activity" && panel.coverBackdrop && panel.session.media?.available === true
    readonly property color headerInk: coverPage ? "#f5f5f7" : panel.ink
    readonly property color headerMuted: coverPage ? "#d7dae3" : panel.muted
    readonly property var prompt: panel.promptActivity
    readonly property bool recentFinish: prompt?.phase === "finished"
        && panel.clock.getTime() - prompt.updated < 10000
    readonly property bool timerAttention: IslandAttention.timerHeader({finished: panel.timerFinished, expanded,
        approvalId: panel.approvalId, phase: prompt?.phase, flash: panel.flashed,
        voiceFeedback: voiceMessage.running && voiceStreams.length > 0})
    onTimerAttentionChanged: if (timerAttention && panel.covered) panel.noticeUntil = Date.now() + 5000
    readonly property bool showsPrompt: !timerAttention && (!!prompt?.active || recentFinish)
    readonly property bool showsCapture: !panel.presentationMode && !showsPrompt && !panel.timerRunning && !panel.timerFinished
        && panel.captureUntil > 0
    readonly property var microphoneApps: panel.presentationMode ? [] : panel.nativeShell
        ? (panel.session.devices?.micApps ?? [])
        : typeof prizmaDeviceStudio === "undefined" ? [] : (prizmaDeviceStudio.audio.apps ?? [])
    readonly property bool hardwareNotice: panel.flashed?.target === "systemMic"
    readonly property var flashed: hardwareNotice || timerAttention ? null : panel.flashed
    onHardwareNoticeChanged: if (hardwareNotice) voiceMessage.stop()
    // A new track: its cover and the player's buttons, for a few seconds.
    readonly property bool showsTrackCard: flashed?.target === "music" && panel.mode === ""
    readonly property bool showsTrackTime: showsTrackCard && panel.mediaProgress >= 0
    readonly property var job: panel.jobs[0] ?? null
    readonly property bool showsJob: !!job && !showsPrompt && !showsCapture && !panel.timerRunning && !panel.timerFinished
    // Voice applications whose microphone can be silenced on its own, such as Discord in a call.
    readonly property var voiceStreams: panel.presentationMode ? [] : panel.nativeShell
        ? (panel.session.devices?.micReady && (microphoneApps.length || panel.session.devices.micMuted)
            ? [{index: -1, name: Language.text("Sistem mikrofonu"), muted: panel.session.devices.micMuted}] : [])
        : (panel.studio?.audio?.streams ?? [])
    readonly property string voiceIds: voiceStreams.map(stream => stream.index).sort().join(",")
    property int pendingMute: -1
    readonly property bool voiceMuted: pendingMute >= 0 ? pendingMute === 1
        : voiceStreams.length > 0 && voiceStreams.every(stream => stream.muted)
    readonly property bool confirmedMuted: voiceStreams.length > 0 && voiceStreams.every(stream => stream.muted)
    readonly property bool mixedMute: !confirmedMuted && voiceStreams.some(stream => stream.muted)
    readonly property bool voiceNotice: hardwareNotice || (voiceMessage.running && !flashed && voiceStreams.length > 0)
    readonly property string voiceStatus: pendingMute >= 0 && (mixedMute || confirmedMuted !== (pendingMute === 1))
        ? Language.text("Mikrofon ayarlanıyor…") : mixedMute ? Language.text("Kısmen sessiz")
        : confirmedMuted ? Language.text("mikrofon kapalı") : Language.text("mikrofon açık")
    onVoiceIdsChanged: { pendingMute = -1; voiceMessage.stop() }
    Timer { id: voiceMessage; interval: 650 }
    // Keep the button in place while the audio server catches up with rapid clicks.
    Timer { id: voiceFeedback; interval: 350; onTriggered: island.pendingMute = -1 }
    function toggleVoice() {
        const mute = !voiceMuted
        if (panel.nativeShell) {
            panel.session.toggleDevice("microphone")
            voiceMessage.restart()
            return
        }
        pendingMute = mute ? 1 : 0
        voiceFeedback.restart()
        voiceMessage.restart()
        for (const stream of voiceStreams)
            panel.studio.muteStream(stream.index, mute)
    }
    readonly property bool showsMusic: panel.track !== "" && !panel.presentationMode && !showsPrompt && !showsCapture && !showsJob
        && !panel.timerRunning && !panel.timerFinished
    // The playing position under the small header. An open page has its own.
    readonly property bool showsSeek: showsMusic && !expanded && !flashed && panel.mediaProgress >= 0
    // The line being sung takes the place of the title, when that was asked for.
    readonly property string sung: showsMusic && !expanded && panel.lyricsInIsland === true ? panel.lyricLine ?? "" : ""
    readonly property bool showsMicrophone: microphoneApps.length > 0 && !showsMusic && !showsPrompt && !showsCapture && !showsJob
        && !panel.timerRunning && !panel.timerFinished
    readonly property var brand: panel.providerBrand(prompt?.source)
    readonly property bool waiting: ["approval", "question"].includes(prompt?.phase) || panel.awaitingPromptEvent
    readonly property int otherActive: Math.max(0, panel.promptActivities.filter(activity => activity.active).length
        - (prompt?.active ? 1 : 0))
    readonly property bool multipleApprovals: panel.promptActivities.filter(activity => activity.phase === "approval").length > 1
    property color signalColor: recentFinish ? "#a5edc5" : waiting ? "#f2c583"
        : prompt?.phase === "writing" ? "#d0c3ff" : "#b3d8fa"
    readonly property int limitUsed: showsPrompt ? panel.limitFor(prompt?.source) : -1
    readonly property string stateText: showsPrompt ? panel.promptStatus(prompt)
        + (limitUsed >= 70 ? " · " + Language.text("limit %%1").arg(limitUsed) : "")
        + (otherActive > 0 ? " · " + otherActive + (multipleApprovals ? Language.text(" oturum daha") : Language.text(" iş sürüyor")) : "") : ""
    readonly property bool quietHeader: !showsPrompt && !showsMusic && !showsCapture && !showsJob && !showsMicrophone
        && !panel.timerRunning && !panel.timerFinished && !(panel.watchStarted > 0 && !panel.songPlaying)
        && !flashed && !voiceNotice
    readonly property int clockGap: 6
    readonly property int clockPadding: 8
    readonly property int minimumClockWidth: Math.ceil(clockTimeWidth.advanceWidth) + clockGap + Math.ceil(clockNumericWidth.advanceWidth) + 6
    // Reserve from requested actions, never a child item's effective
    // visibility or anchored width. A hidden/animating island inherits
    // visible=false through its children; using that here feeds the
    // header height back into the island's hide/show binding.
    readonly property bool focusWanted: showsPrompt && !flashed && compactWidth >= 145
    readonly property bool historyWanted: !panel.presentationMode && !flashed && !showsPrompt && !showsCapture
        && (!!panel.promptNotifications || panel.rightHistoryAvailable && !!panel.alertFeed)
    readonly property bool microphoneWanted: (voiceStreams.length > 0 || (panel.session.headsetMuted ?? false)) && !flashed
    readonly property bool recordingWanted: panel.recording && !flashed
    readonly property bool flashActionWanted: !!flashRow.shown.action && !panel.overlaid
    readonly property real recordingWidth: recordClock.implicitWidth + 28
    readonly property real reservedActionWidth: (focusWanted ? 32 : historyWanted ? 28 : 0)
        + (microphoneWanted ? 27 : 0) + (recordingWanted ? recordingWidth + 4 : 0)
    readonly property real primaryRoom: Math.max(0, compactWidth - reservedActionWidth)
    // If the existing record/history/microphone buttons leave too little
    // horizontal room, give the clock a separate full-width row.
    readonly property bool clockInIdleHeader: !expanded && quietHeader && primaryRoom >= minimumClockWidth
    readonly property real clockPreferredWidth: Math.ceil(clockTimeWidth.advanceWidth) + clockGap + Math.ceil(clockDateWidth.advanceWidth)
        + 2 * clockPadding + (!expanded && quietHeader && panel.quietExtra ? clockGap + Math.ceil(clockExtraWidth.advanceWidth) : 0)
    readonly property real preferredWidth: Math.max(clockPreferredWidth, showsTrackCard ? 336 : flashed ? (flashed.value >= 0 && !flashed.text ? 210
            : Math.max(190, Math.min(330, flashText.implicitWidth + (flashed.value >= 0 ? 150 : 54) + (flashActionWanted ? flashAction.implicitWidth + 8 : 0))))
        : Math.max(contentWidth, hardwareNotice ? 180 : 0) + (microphoneWanted ? 27 : 0) + (recordingWanted ? recordingWidth + 4 : 0))
    readonly property real contentWidth: showsPrompt
        ? (panel.narrow ? 218 : panel.width < 880 ? 248 : 288) + (otherActive > 0 ? 28 : 0)
        : (showsCapture ? 229 : showsJob ? 236 : showsMusic ? (panel.width < 1000 ? 158 : panel.lyricsInIsland && panel.lyricsTimed ? 340 : 256) : showsMicrophone ? 180 : panel.songPlaying && !panel.timerRunning ? (panel.narrow ? 106 : 146)
            : panel.timerRunning || panel.timerFinished ? 108 : Math.max(98, clockPreferredWidth)) + (historyWanted ? 29 : 0)

    TextMetrics { id: clockTimeWidth; text: island.panel.timeText(); font: clockTime.font }
    TextMetrics { id: clockDateWidth; text: island.panel.preferredDateText; font: clockDate.font }
    TextMetrics { id: clockDayWidth; text: island.panel.shortDateText; font: clockDate.font }
    TextMetrics { id: clockMonthWidth; text: Language.locale().toString(island.panel.clock, "d MMM"); font: clockDate.font }
    TextMetrics { id: clockNumericWidth; text: Language.locale().toString(island.panel.clock, "d/M"); font: clockDate.font }
    TextMetrics { id: clockExtraWidth; text: "· " + island.panel.quietExtra; font: clockDate.font }
    property bool expanded: false
    property real expandedWidth: compactWidth
    property real expandedHeight: compactHeight
    property real compactWidth: Math.min(preferredWidth, Math.max(90, panel.width - (panel.narrow ? 236 : 248)))
    HoverHandler { id: revealStrip }
    readonly property bool strip: !hardwareNotice && !panel.notchMode && panel.slimWhenMaximized && panel.layouts.maximizedOutput === panel.outputName
        && panel.outputName !== "" && !panel.mode && !revealStrip.hovered && !showsPrompt && !showsMicrophone && !showsCapture && !timerAttention
    // An open page brings its own band of tabs. A question keeps the header of the session that asks, and the search
    // needs neither. A message, such as the volume, takes the band's place for its few seconds.
    readonly property bool plainPage: ["search", "tour"].includes(panel.mode)
        || (Look.smoothPanels && !panel.showPanelTabs && ["dashboard", "controls"].includes(panel.mode) && !flashed && !hardwareNotice)
    readonly property bool headed: !expanded || ((!!flashed || hardwareNotice) && !plainPage) || panel.mode === "approval"
    readonly property bool banded: expanded && !headed && !plainPage
    // Idle uses the whole compact header for the clock. Active statuses keep
    // their original space; a slim separate clock row never crowds out the
    // media, focus or alert action. Plain search/tour and fullscreen feedback
    // preserve their deliberately small existing surface.
    readonly property bool clockAllowed: !strip && !(expanded && plainPage) && !panel.overlaid
    readonly property real baseHeaderHeight: expanded ? (plainPage ? 14 : 46) : strip ? 6 : showsTrackCard ? (showsTrackTime ? 78 : 56) : showsPrompt ? 40 : showsMusic ? (showsSeek ? 43 : 34) : hardwareNotice ? 34 : 28
    readonly property real clockBandHeight: clockAllowed && !clockInIdleHeader
        ? Math.max(20, Math.ceil(Math.max(clockTime.implicitHeight, clockDate.implicitHeight) + 4)) : 0
    property real compactHeight: baseHeaderHeight + clockBandHeight
    width: expanded ? expandedWidth : compactWidth
    height: expanded ? expandedHeight : compactHeight
    radius: Look.ownCorners ? Look.outer(0) : Look.cut ? (expanded ? 28 : 11) : expanded ? panel.glassRadius(24, 34) : panel.glassRadius(showsPrompt ? 12 : 9, showsTrackCard ? 26 : height / 2) // An open page keeps its corners clear of the text.
    tint: showsPrompt ? Qt.tint(panel.accent, Qt.alpha(signalColor, 0.33)) : panel.accent
    shade: Qt.tint(panel.glass, "#b312131a")
    luminous: true
    panelWash: expanded && Look.smoothPanels && !Look.hex(Look.get("ground"))
    polished: true
    // The island breathes in the colour of the session it shows.
    glowColor: flashed?.tone ? flashed.tone : showsPrompt ? signalColor : panel.timerFinished ? "#ffd39a" : panel.glowTone
    property real breath: 0
    readonly property bool breathing: visible && showsPrompt && !!prompt?.active && !panel.motionDisabled && panel.glow > 0
    onBreathingChanged: if (!breathing) breath = 0
    // Stepped on purpose: a glow this slow looks the same, and a real animation would redraw the
    // panel at the display's full rate for as long as a session runs.
    Timer {
        property real phase: 0
        interval: 66
        repeat: true
        running: island.breathing
        onTriggered: {
            phase = (phase + interval / (island.waiting ? 1500 : 3000)) % 1
            island.breath = 0.5 - 0.5 * Math.cos(2 * Math.PI * phase)
        }
    }
    glowBoost: flashed ? 0.9 : showsPrompt ? 0.35 + breath * (waiting ? 1.1 : 0.7) : recentFinish || panel.timerFinished ? 1 : 0
    emphasis: primary.hovered || primary.activeFocus || focusButton.hovered || focusButton.activeFocus
        || historyButton.hovered || historyButton.activeFocus
        || panel.mode === "activity" || panel.mode === "sessions" ? 1 : 0

    Behavior on width { NumberAnimation { duration: island.panel.motionDisabled ? 0 : Look.time(225); easing.type: Easing.InOutCubic } }
    Behavior on height { NumberAnimation { duration: island.panel.motionDisabled ? 0 : Look.time(225); easing.type: Easing.InOutCubic } }
    Behavior on radius { NumberAnimation { duration: island.panel.motionDisabled ? 0 : Look.time(225); easing.type: Easing.InOutCubic } }
    Behavior on signalColor { ColorAnimation { duration: island.panel.motionDisabled ? 0 : Look.time(180) } }

    function activate() {
        // The visible timer owns its click. Hidden incidental flashes must not
        // route this action to a track, notification, or history page instead.
        if (timerAttention) { panel.openStopwatch(); return }
        if (panel.flashed?.target === "shelf") {
            panel.flashed = null
            if (!panel.presentationMode) panel.mode = "tools"
            return
        }
        if (panel.flashed?.target === "alert") {
            const alert = panel.flashed
            panel.flashed = null
            if (!panel.currentDesktopNotice(alert)) return
            if (alert.code) {
                if (panel.copyDesktopNoticeCode(alert))
                    panel.flash("check", Language.text("Panoya alındı"), -1, "#a5edc5", 900)
            } else if (!panel.openDesktopNotice(alert)) {
                panel.sessionHistory = true
                panel.toggle("sessions", true)
            }
            return
        }
        if (panel.flashed?.target === "reminder") {
            panel.flashed = null
            return
        }
        if (panel.flashed?.target === "dictation") {
            if (panel.dictation?.stage === "listening") panel.dictate()
            return
        }
        if (panel.flashed?.target === "limits") {
            panel.flashed = null
            panel.toggle("limits", true)
            return
        }
        if (panel.flashed?.target === "support") {
            panel.flashed = null
            panel.openSettings(9)
            return
        }
        if (panel.flashed?.target === "system") {
            panel.systemPart = panel.flashed.part ?? ""
            panel.flashed = null
            panel.toggle("system", true)
            return
        }
        if (panel.flashed?.target === "metrics") {
            panel.flashed = null
            panel.showMetrics("resources")
            return
        }
        if (panel.flashed?.target === "error") {
            panel.clips?.copy(panel.flashed.error)
            panel.flash("clipboard", Language.text("Hata panoya alındı"), -1, "#a5edc5", 1800)
            return
        }
        if (panel.flashed?.target === "file") {
            const file = panel.flashed.file
            panel.flashed = null
            if (!panel.recorder?.open(file))
                panel.flash("record", Language.text("Kayıt artık yerinde değil"), -1, "#ffad9d", 4000)
            return
        }
        if (panel.flashed?.target === "event") {
            const id = panel.flashed.event
            const joins = !!panel.flashed.action
            panel.flashed = null
            if (joins) panel.joinEvent(id)
            else if (panel.mode !== "calendar") panel.toggle("calendar", true)
            return
        }
        if (showsTrackCard) {
            panel.flashed = null
            // The preview already plays music; its body opens the same chosen
            // landing page as the ordinary header, rather than forcing Music.
            panel.openIdleIsland()
            return
        }
        if (panel.flashed?.target === "history") {
            panel.flashed = null
            panel.sessionHistory = true
            panel.mode = "sessions"
            return
        }
        // An open question comes before everything else the header could lead to.
        if (panel.approvalId && panel.mode !== "approval") {
            panel.mode = "approval"
            return
        }
        // The header is the island's handle: while it is open, a click folds it back.
        // A running session shown there is a destination of its own, so other pages lead to it first.
        const onSessions = island.panel.mode === "sessions" && !island.panel.sessionHistory
        if (island.expanded && (!island.showsPrompt || onSessions)) {
            island.panel.mode = ""
            return
        }
        if (!island.showsPrompt) {
            if (island.showsCapture) {
                if (Qt.openUrlExternally(island.panel.recentCapture))
                    island.panel.captureUntil = 0
                return
            }
            if (panel.timerRunning || panel.timerFinished || (panel.watchStarted > 0 && !island.showsMusic)) {
                panel.openStopwatch()
                return
            }
            island.panel.openIdleIsland()
            return
        }
        island.panel.sessionHistory = false
        if (island.panel.mode !== "sessions")
            island.panel.toggle("sessions")
    }

    // The music page lets the cover colour the whole island.
    Loader {
        objectName: "mediaCoverBackdrop"
        anchors.fill: parent
        active: island.coverPage
        opacity: active ? 1 : 0
        sourceComponent: CoverBackdrop {
            colors: island.panel.coverColors
            cornerRadius: Look.cut ? 0 : island.radius
            attached: island.attached
        }
    }
    Item {
        id: clockBand
        objectName: "islandClockBand"
        visible: island.clockAllowed
        x: island.clockInIdleHeader ? Math.max(0, compactHeader.x) : 0
        width: island.clockInIdleHeader
            ? Math.max(0, Math.min(island.primaryRoom, island.width - island.reservedActionWidth)) : island.width
        height: island.clockInIdleHeader ? island.baseHeaderHeight : island.clockBandHeight
        // Fixed time font and tabular digits; shorten the date, not the
        // status/action or the user's time format, when the screen narrows.
        readonly property int sidePadding: width >= island.minimumClockWidth + 2 * (island.clockPadding - 3)
            ? island.clockPadding : 3
        readonly property real dateRoom: Math.floor(width - 2 * sidePadding - Math.ceil(clockTimeWidth.advanceWidth) - island.clockGap)
        readonly property string dateShown: dateRoom >= Math.ceil(clockDateWidth.advanceWidth) ? clockDateWidth.text
            : dateRoom >= Math.ceil(clockDayWidth.advanceWidth) ? clockDayWidth.text
            : dateRoom >= Math.ceil(clockMonthWidth.advanceWidth) ? clockMonthWidth.text
            : dateRoom >= Math.ceil(clockNumericWidth.advanceWidth) ? clockNumericWidth.text : ""
        readonly property bool extraFits: island.clockInIdleHeader && !!island.panel.quietExtra
            && dateShown === clockDateWidth.text
            && dateRoom >= Math.ceil(clockDateWidth.advanceWidth) + island.clockGap + Math.ceil(clockExtraWidth.advanceWidth)
        Row {
            anchors.centerIn: parent
            spacing: island.clockGap
            Text {
                id: clockTime
                objectName: "islandClockTime"
                text: island.panel.timeText()
                color: island.headerInk
                width: Math.min(Math.ceil(clockTimeWidth.advanceWidth), Math.max(0, clockBand.width - 2 * clockBand.sidePadding))
                elide: Text.ElideRight
                font { family: island.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold; features: ({ "tnum": 1 }) }
                anchors.verticalCenter: parent.verticalCenter
                Accessible.ignored: island.clockInIdleHeader
            }
            Text {
                id: clockDate
                objectName: "islandClockDate"
                text: clockBand.dateShown
                visible: text !== ""
                color: island.headerMuted
                font { family: island.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
                anchors.verticalCenter: parent.verticalCenter
                Accessible.ignored: island.clockInIdleHeader
            }
            Text {
                visible: clockBand.extraFits
                text: clockExtraWidth.text
                color: island.headerMuted
                font: clockDate.font
                anchors.verticalCenter: parent.verticalCenter
                Accessible.ignored: true
            }
        }
        // Idle text lies over the existing keyboard-operable primary button.
        // A separate active row has exactly the same pointer destination.
        TapHandler {
            enabled: !island.expanded && !island.clockInIdleHeader
            acceptedButtons: Qt.LeftButton
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: island.activate()
        }
    }
    NotchNavigation {
        objectName: "islandTabs"
        anchors { top: parent.top; topMargin: island.clockBandHeight; horizontalCenter: parent.horizontalCenter }
        width: island.expandedWidth
        height: 46
        panel: island.panel
        ink: island.headerInk
        quietInk: island.coverPage ? island.headerMuted : Look.faint
        visible: opacity > 0
        enabled: island.banded
        opacity: island.banded ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: island.panel.motionDisabled ? 0 : Look.time(150) } }
    }

    Item {
        id: compactHeader
        visible: !island.strip && opacity > 0
        opacity: island.headed ? 1 : 0
        enabled: island.headed
        Behavior on opacity { NumberAnimation { duration: island.panel.motionDisabled ? 0 : Look.time(120) } }
        anchors.top: parent.top
        anchors.topMargin: island.clockBandHeight
        anchors.horizontalCenter: parent.horizontalCenter
        width: island.compactWidth
        height: island.baseHeaderHeight
        Button {
            id: primary
            objectName: "activityButton"
            anchors.fill: parent
            anchors.rightMargin: island.reservedActionWidth
            // A message that leads somewhere stays clickable.
            opacity: island.flashed || island.voiceNotice ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Look.time(110) } }
            Accessible.name: island.showsPrompt ? Language.text("Oturumlar · ") + island.prompt.source + " · " + island.stateText
                : island.showsCapture ? Language.text("Ekran görüntüsünü aç") : island.showsMicrophone ? Language.text("Mikrofon · ") + island.microphoneApps.join(", ")
                : island.clockInIdleHeader ? island.panel.quietText : Language.text("Odak ve medya")
            padding: 0
            hoverEnabled: true
            background: null
            onClicked: island.activate()
            Drag.active: captureDrag.active
            Drag.dragType: Drag.Automatic
            Drag.supportedActions: Qt.CopyAction
            Drag.mimeData: ({ "text/uri-list": String(island.panel.recentCapture) + "\r\n" })
            DragHandler {
                id: captureDrag
                enabled: island.showsCapture && !island.flashed && !island.voiceNotice
                    && String(island.panel.recentCapture).startsWith("file:")
                target: null
            }
            Popup {
                id: capturePeek
                visible: primary.hovered && island.showsCapture && !captureDrag.active && !island.flashed && !island.expanded
                y: primary.height + 6
                x: (primary.width - width) / 2
                width: 218
                height: 130
                padding: 5
                focus: false
                popupType: Popup.Window
                background: Rectangle { color: Look.ground; radius: Look.controlRadius; border.color: Look.quiet }
                contentItem: Image {
                    source: capturePeek.visible ? island.panel.recentCapture : ""
                    asynchronous: true
                    cache: false
                    sourceSize: Qt.size(420, 240)
                    fillMode: Image.PreserveAspectFit
                }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }

            contentItem: Item {
                clip: true
                RowLayout {
                    opacity: island.showsPrompt || island.showsMusic || island.clockInIdleHeader ? 0 : 1
                    visible: opacity > 0 && !island.clockInIdleHeader
                    Behavior on opacity { NumberAnimation { duration: Look.time(120) } }
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 9
                    spacing: 5

                    Item {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        Rectangle {
                            anchors.centerIn: parent
                            width: 17
                            height: width
                            radius: 5
                            color: Qt.alpha(island.panel.accent, 0.07)
                        }
                        PrismMark {
                            anchors.centerIn: parent
                            width: 12
                            height: 12
                            tint: island.panel.accent
                            visible: !island.showsJob && !island.showsMicrophone && !island.showsCapture && !island.panel.timerRunning
                        }
                        AppBadge {
                            id: headerApp
                            anchors.centerIn: parent
                            width: 17
                            height: 17
                            app: island.showsJob ? island.panel.jobApp(island.job) : island.showsMicrophone ? island.microphoneApps[0] ?? "" : ""
                        }
                        SymbolIcon {
                            anchors.centerIn: parent
                            width: 13
                            height: 13
                            visible: (island.showsJob || island.showsMicrophone || island.showsCapture || island.panel.timerRunning) && !headerApp.known
                            name: island.showsJob ? island.job.icon : island.showsMicrophone ? "microphone" : island.showsCapture ? "picture" : island.panel.timerRunning ? "timer" : "play"
                            ink: island.showsMicrophone ? "#eabe79" : island.showsCapture ? "#bdb3ff" : island.headerInk
                        }
                    }

                    Text {
                        objectName: "islandIdleTitle"
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: island.showsJob ? island.job.title + (island.job.progress >= 0 ? " · " + island.job.progress + "%" : "")
                            : island.showsCapture ? Language.text("Kopyalandı · ") + island.panel.recentCapture.toString().split("/").pop()
                            : island.showsMicrophone ? island.microphoneApps.join(", ")
                            : island.quietHeader ? Language.text("Aç") : island.panel.activityTitle
                        textFormat: Text.PlainText
                        color: island.headerInk
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        font { family: island.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                    }

                    SymbolIcon {
                        Layout.preferredWidth: 9
                        Layout.preferredHeight: 9
                        name: island.showsCapture ? "check" : "down"
                        opacity: island.showsCapture || primary.hovered || island.expanded ? 0.75 : 0
                        rotation: island.expanded ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: Look.time(230); easing.type: Easing.InOutCubic } }
                    }
                }

                RowLayout {
                    objectName: "islandMusic"
                    opacity: island.showsMusic ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Look.time(150) } }
                    anchors.fill: parent
                    anchors.bottomMargin: island.showsSeek ? 9 : 0
                    anchors.leftMargin: 6
                    anchors.rightMargin: 7
                    spacing: Look.gap
                    Item {
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        Image {
                            id: coverThumb
                            anchors.fill: parent
                            source: island.panel.cover?.image ?? ""
                            sourceSize: Qt.size(72, 72)
                            fillMode: Image.PreserveAspectFit
                            visible: status === Image.Ready
                        }
                        CoverStandIn { id: thumbStandIn; anchors.fill: parent; visible: !coverThumb.visible; media: island.panel.session.media ?? ({}) }
                        // Where it is playing: the program, or the site inside a browser.
                        AppBadge {
                            objectName: "islandMediaSource"
                            visible: !(thumbStandIn.visible && thumbStandIn.hasSourceMark)
                            anchors { right: parent.right; bottom: parent.bottom; rightMargin: -4; bottomMargin: -3 }
                            width: 13
                            height: 13
                            brand: island.panel.session.media?.brand ?? ""
                            app: island.panel.session.media?.app ?? ""
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            objectName: "islandTrack"
                            Layout.fillWidth: true
                            text: island.sung || (island.panel.session.media?.title ?? "")
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            color: island.headerInk
                            font { family: island.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: island.sung ? [island.panel.session.media?.title, island.panel.session.media?.artist].filter(Boolean).join(" · ")
                                : island.panel.session.media?.artist || island.panel.mediaSource
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            color: island.headerMuted
                            font { family: island.panel.typeface; pixelSize: Look.type(9) }
                        }
                    }
                    WaveBars {
                        compact: true
                        Layout.preferredWidth: 13
                        Layout.preferredHeight: 14
                        running: island.showsMusic && !island.panel.session.muted && !island.voiceNotice && !island.flashed && island.panel.session.media?.playing === true && !island.expanded && island.visible && !island.panel.motionDisabled
                        tone: island.panel.coverLit ? island.panel.glowTone : island.panel.accent
                    }
                }

                RowLayout {
                    opacity: island.showsPrompt ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Look.time(165) } }
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 5
                    spacing: 6

                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: 23
                        Layout.preferredHeight: 23
                        radius: Look.corner(7)
                        color: Qt.alpha(island.brand.color, 0.11)
                        SymbolIcon {
                            anchors.centerIn: parent
                            objectName: "promptProviderIcon"
                            width: 15
                            height: 15
                            name: island.brand.icon
                            ink: island.brand.color
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Look.unit
                            Text {
                                Layout.minimumWidth: 0
                                Layout.maximumWidth: project.visible ? Math.max(48, Math.floor((island.compactWidth - 130) * 0.64)) : Infinity
                                text: island.prompt?.source ?? ""
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                color: island.headerInk
                                font { family: island.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
                            }
                            Rectangle {
                                visible: project.visible
                                Layout.preferredWidth: 2
                                Layout.preferredHeight: 2
                                radius: 1
                                color: "#858591"
                            }
                            Text {
                                id: project
                                visible: text !== "" && island.compactWidth >= 190
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                text: island.prompt?.project || island.prompt?.model || ""
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                color: "#bdbbc8"
                                font { family: island.panel.typeface; pixelSize: Look.type(10) }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 5
                            Item {
                                Layout.preferredWidth: 10
                                Layout.preferredHeight: 10
                                Rectangle {
                                    anchors.centerIn: parent
                                    visible: !island.recentFinish
                                    width: 9
                                    height: width
                                    radius: width / 2
                                    color: Qt.alpha(island.signalColor, 0.16)
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 4
                                        height: width
                                        radius: width / 2
                                        color: island.signalColor
                                    }
                                    opacity: 1 - 0.5 * island.breath
                                }
                                SymbolIcon {
                                    anchors.fill: parent
                                    visible: island.recentFinish
                                    name: "check"
                                    ink: island.signalColor
                                }
                            }
                            Text {
                                objectName: "islandState"
                                Layout.fillWidth: true
                                text: island.stateText
                                color: island.signalColor
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                font { family: island.panel.typeface; pixelSize: Look.type(10); weight: Font.Medium }
                            }
                        }
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: 47
                        Layout.preferredHeight: 27
                        visible: island.compactWidth >= (island.otherActive > 0 ? 270 : 175)
                        radius: Look.corner(island.panel.glassRadius(7, height / 2))
                        color: "#48060910"
                        border.color: "#14e2e8ff"

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 3
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: island.prompt ? island.panel.promptElapsed(island.prompt) : ""
                                color: island.headerInk
                                font { family: "monospace"; pixelSize: Look.captionSize; weight: Font.Medium }
                            }
                            ProgressBar {
                                id: progress
                                objectName: "islandProgress"
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 2
                                visible: (island.prompt?.planTotal ?? 0) > 0
                                Accessible.name: Language.text("Tamamlanan plan adımları")
                                value: (island.prompt?.planTotal ?? 0) > 0
                                    ? (island.prompt.planDone ?? 0) / island.prompt.planTotal : 0
                                padding: 0
                                background: Rectangle { radius: 1.5; color: "#33e9eaff" }
                                contentItem: Item {
                                    Rectangle {
                                        width: parent.width * progress.visualPosition
                                        height: parent.height
                                        radius: height / 2
                                        color: island.signalColor
                                        Behavior on width { NumberAnimation { duration: Look.time(180); easing.type: Easing.OutCubic } }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Column {
            visible: island.voiceNotice
            anchors.left: primary.left
            anchors.leftMargin: 6
            anchors.right: primary.right
            anchors.verticalCenter: primary.verticalCenter
            Text {
                objectName: "voiceNoticeStatus"
                width: parent.width
                text: island.hardwareNotice
                    ? (island.panel.flashed?.symbol === "mic-muted" ? Language.text("mikrofon kapalı") : Language.text("mikrofon açık"))
                    : island.voiceStatus
                horizontalAlignment: Text.AlignHCenter
                color: island.hardwareNotice ? island.panel.flashed.tone : island.confirmedMuted ? "#ffad9d" : island.headerInk
                font { family: island.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 8
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                objectName: "voiceNoticeApps"
                text: island.hardwareNotice
                    ? (island.microphoneApps.join(", ") || Language.text("Sistem mikrofonu"))
                    : island.voiceStreams.map(stream => stream.name + (island.mixedMute ? (stream.muted ? " ✓" : " ○") : "")).join(", ")
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                color: island.headerMuted
                elide: Text.ElideRight
                font { family: island.panel.typeface; pixelSize: Look.type(10) }
            }
        }

        PanelButton {
            id: focusButton
            objectName: "islandFocusButton"
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 25
            height: 25
            visible: island.focusWanted
            iconOnly: true
            iconSize: 13
            text: island.panel.timerRunning || island.panel.focusSessionStarted ? Language.text("Odak sayacı") : Language.text("Kronometre")
            symbol: "timer"
            accent: island.panel.accent
            selected: island.panel.mode === "focus"
            onClicked: island.panel.openStopwatch()
            background: Rectangle {
                radius: Look.corner(island.panel.glassRadius(8, height / 2))
                color: focusButton.down ? Qt.alpha(island.panel.accent, 0.26)
                    : focusButton.hovered || focusButton.selected ? Qt.alpha(island.panel.accent, 0.13) : "#0cecedff"
                border.color: focusButton.activeFocus ? island.panel.accent : "#20ecedff"
                Behavior on color { ColorAnimation { duration: Look.time(150) } }
            }
        }

        // While the screen is being recorded: how long, and a click ends it.
        Button {
            id: recordButton
            objectName: "islandRecording"
            anchors.right: island.microphoneWanted ? micButton.left : island.focusWanted ? focusButton.left : island.historyWanted ? historyButton.left : parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: island.showsSeek ? -4 : 0
            width: island.recordingWidth
            height: 22
            visible: island.recordingWanted
            padding: 0
            hoverEnabled: true
            focusPolicy: Qt.TabFocus
            Accessible.name: Language.text("Durdur ve kaydet")
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            onClicked: island.panel.toggleRecording()
            background: Rectangle { radius: Look.corner(11); color: recordButton.hovered ? "#66ff4d4f" : "#38ff4d4f"; border.color: recordButton.visualFocus ? "#ffffff" : "transparent" }
            contentItem: Item {
                Rectangle {
                    x: 9
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8; height: 8
                    radius: recordButton.hovered ? 1.5 : 4
                    color: "#ff5c5c"
                }
                Text {
                    id: recordClock
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    text: island.panel.recordTime
                    color: "#ffffff"
                    font { family: island.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold; features: ({ "tnum": 1 }) }
                }
            }
            PanelToolTip { parent: recordButton; text: Language.text("Durdur ve kaydet"); visible: recordButton.hovered && !recordButton.down }
        }

        PanelButton {
            id: micButton
            readonly property bool headsetClosed: island.panel.session.headsetMuted ?? false
            objectName: "islandMicButton"
            anchors.right: island.focusWanted ? focusButton.left : island.historyWanted ? historyButton.left : parent.right
            anchors.rightMargin: 3
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: island.showsSeek ? -4 : 0
            width: 24
            height: 24
            visible: island.microphoneWanted
            iconOnly: true
            iconSize: 13
            text: headsetClosed ? Language.text("Kulaklık mikrofonu kapalı") : island.voiceStreams.map(stream => stream.name).join(", ") + " · " + island.voiceStatus + " · "
                + (island.voiceMuted ? Language.text("Mikrofonu aç") : Language.text("Mikrofonu kapat"))
            symbol: headsetClosed || island.voiceMuted || island.hardwareNotice && island.panel.flashed.symbol === "mic-muted" ? "mic-muted" : "microphone"
            iconInk: symbol === "mic-muted" ? "#ff9d8f" : island.hardwareNotice ? island.panel.flashed.tone : "#eabe79"
            accent: island.panel.accent
            onClicked: if (!headsetClosed) island.toggleVoice()
        }

        RowLayout {
            id: flashRow
            objectName: "islandFlash"
            anchors.fill: parent
            anchors.leftMargin: 11
            anchors.rightMargin: 12
            spacing: 9
            readonly property bool hiddenByPrivacy: shown.target === "alert" && island.panel.allowDesktopNotice?.(shown) === false
            visible: opacity > 0 && !hiddenByPrivacy
            opacity: island.flashed && !island.showsTrackCard ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Look.time(130) } }
            // Keep the last message while it fades.
            property var shown: ({ symbol: "spark", text: "", value: -1, tone: "" })
            onHiddenByPrivacyChanged: if (hiddenByPrivacy) shown = ({ symbol: "spark", text: "", value: -1, tone: "" })
            Connections {
                target: island
                function onFlashedChanged() { if (island.flashed) flashRow.shown = island.flashed }
            }
            AppBadge {
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
                brand: flashRow.shown.brand ?? ""
                app: flashRow.shown.app ?? ""
                symbol: flashRow.shown.symbol
                tone: flashRow.shown.tone || island.headerInk
            }
            Text {
                id: flashText
                objectName: "islandFlashText"
                Layout.fillWidth: flashRow.shown.value < 0
                Layout.maximumWidth: flashRow.shown.value < 0 ? 300 : 170
                visible: text !== ""
                text: flashRow.shown.text
                textFormat: Text.PlainText
                elide: Text.ElideRight
                maximumLineCount: 1
                color: island.headerInk
                font { family: island.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
            }
            Rectangle {
                id: flashAction
                visible: island.flashActionWanted
                implicitWidth: flashActionText.implicitWidth + 18
                implicitHeight: 20
                radius: Look.corner(10)
                color: flashRow.shown.tone || island.panel.accent
                Text {
                    id: flashActionText
                    objectName: "islandFlashAction"
                    anchors.centerIn: parent
                    text: flashRow.shown.action ?? ""
                    color: "#1a1a20"
                    font { family: island.panel.typeface; pixelSize: Look.captionSize; weight: Font.Bold }
                }
            }
            GlowBar {
                Layout.fillWidth: true
                Layout.preferredHeight: 5
                visible: flashRow.shown.value >= 0
                tone: flashRow.shown.tone || island.panel.accent
                progress: Math.min(100, flashRow.shown.value) / 100
            }
            Text {
                objectName: "islandFlashLevel"
                Layout.preferredWidth: flashRow.shown.volumeLevel ? 42 : 26
                visible: flashRow.shown.value >= 0
                horizontalAlignment: Text.AlignRight
                text: Math.round(flashRow.shown.value) + (flashRow.shown.volumeLevel ? "%" : "")
                color: island.headerInk
                font { family: island.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
            }
        }

        RowLayout {
            id: trackCard
            objectName: "islandTrackCard"
            clip: true
            readonly property var media: island.panel.session.media ?? ({})
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.bottomMargin: island.showsTrackTime ? 22 : 0
            spacing: 10
            visible: opacity > 0
            enabled: island.showsTrackCard
            opacity: island.showsTrackCard ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Look.time(150) } }
            component MediaButton: PanelButton {
                property string command
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                iconOnly: true
                iconSize: 15
                accent: island.panel.glowTone
                onClicked: island.panel.session.mediaCommand(command)
            }
            Item {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                Image {
                    id: cardCover
                    objectName: "islandCardCover"
                    anchors.fill: parent
                    source: island.panel.cover?.image?.toString() || (trackCard.media.artwork ?? "")
                    sourceSize: Qt.size(120, 120)
                    fillMode: Image.PreserveAspectFit
                    visible: status === Image.Ready
                }
                CoverStandIn { id: cardStandIn; anchors.fill: parent; visible: !cardCover.visible; media: trackCard.media ?? ({}) }
                AppBadge {
                    visible: !(cardStandIn.visible && cardStandIn.hasSourceMark)
                    anchors { right: parent.right; bottom: parent.bottom; rightMargin: -4; bottomMargin: -3 }
                    width: 16
                    height: 16
                    brand: trackCard.media.brand ?? ""
                    app: trackCard.media.app ?? ""
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    objectName: "islandCardTitle"
                    text: trackCard.media.title ?? ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: island.headerInk
                    font { family: island.panel.typeface; pixelSize: Look.type(13); weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: trackCard.media.artist || island.panel.mediaSource
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    color: island.headerMuted
                    font { family: island.panel.typeface; pixelSize: Look.captionSize }
                }
            }
            RowLayout {
                spacing: 3
                MediaButton {
                    objectName: "islandPrevious"
                    enabled: trackCard.media.previous === true
                    text: Language.text("Önceki parça")
                    symbol: "previous"
                    command: "Previous"
                }
                MediaButton {
                    objectName: "islandPlayPause"
                    enabled: trackCard.media.playing ? trackCard.media.pausable === true : trackCard.media.playable === true
                    text: trackCard.media.playing ? Language.text("Duraklat") : Language.text("Oynat")
                    symbol: trackCard.media.playing ? "pause" : "play"
                    selected: true
                    command: "PlayPause"
                }
                MediaButton {
                    objectName: "islandNext"
                    enabled: trackCard.media.next === true
                    text: Language.text("Sonraki parça")
                    symbol: "next"
                    command: "Next"
                }
            }
        }

        RowLayout {
            id: trackTime
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 12; rightMargin: 12; bottomMargin: 7 }
            height: 16
            spacing: Look.gap
            visible: opacity > 0
            enabled: island.showsTrackTime
            opacity: island.showsTrackTime ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Look.time(150) } }
            readonly property real duration: island.panel.session.media?.duration ?? 0
            component TimeText: Text {
                property real at
                readonly property int seconds: Math.floor(Math.max(0, at) / 1000)
                text: Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0")
                color: island.headerMuted
                font { family: island.panel.typeface; pixelSize: Look.type(10); features: ({ "tnum": 1 }) }
            }
            TimeText { objectName: "islandElapsed"; at: Math.max(0, island.panel.mediaProgress) * trackTime.duration }
            MediaSeekSlider {
                objectName: "islandSeek"
                session: island.panel.session
                interactionAllowed: !island.panel.presentationMode
                waveform: true
                playing: island.panel.session.media?.playing === true
                showsWhenDisabled: true
                Layout.fillWidth: true
                Layout.preferredHeight: 16
                accent: island.panel.glowTone
                enabled: seekReady
                from: 0; to: Math.max(1, trackTime.duration)
                follows: Math.max(0, island.panel.mediaProgress) * trackTime.duration
                live: false
                Accessible.name: Language.text("Oynatma konumu")
            }
            TimeText { at: trackTime.duration }
        }

        // Work in progress stays visible as a line even while a session has the header.
        GlowBar {
            id: jobLine
            objectName: "islandJobLine"
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14; bottomMargin: 1.5 }
            height: 2
            visible: (island.job?.progress ?? -1) >= 0 && !island.flashed
            tone: island.panel.accent
            progress: Math.max(0, island.job?.progress ?? 0) / 100
        }

        MediaSeekSlider {
            objectName: "islandCompactSeek"
            session: island.panel.session
            interactionAllowed: !island.panel.presentationMode
            waveform: true
            playing: island.panel.session.media?.playing === true
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 10; rightMargin: 10; bottomMargin: 2 }
            height: 13
            visible: island.showsSeek && !island.voiceNotice
            slim: true
            focusPolicy: Qt.NoFocus
            showsWhenDisabled: true
            enabled: visible && seekReady
            accent: island.panel.glowTone
            readonly property real duration: Math.max(1, island.panel.session.media?.duration ?? 0)
            from: 0; to: duration
            follows: Math.max(0, island.panel.mediaProgress) * duration
            live: false
            Accessible.name: Language.text("Oynatma konumu")
        }

        WheelHandler {
            enabled: !island.expanded && island.panel.session.audioReady === true
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            property real carried: 0
            onWheel: event => {
                carried += event.angleDelta.y
                const steps = Math.trunc(carried / 60)
                if (!steps) return
                carried -= steps * 60
                const from = island.panel.flashed?.wheel ? island.panel.flashed.value : (island.panel.session.volume ?? 0)
                const level = Math.max(0, Math.min(100, from + steps * 2))
                island.panel.session.setVolume(level)
                island.panel.showVolume(level, false)
                island.panel.flashed = Object.assign({ wheel: true }, island.panel.flashed)
            }
        }
        TapHandler {
            acceptedButtons: Qt.MiddleButton
            onTapped: if (island.panel.session.media?.available) island.panel.session.mediaCommand("PlayPause")
        }

        PanelButton {
            id: historyButton
            objectName: "islandHistoryButton"
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: island.showsSeek ? -4 : 0
            width: 23
            height: 22
            visible: island.historyWanted
            iconOnly: true
            iconSize: 12
            text: Language.text("Bildirim geçmişi")
            symbol: "history"
            accent: island.panel.accent
            selected: island.panel.mode === "sessions" && island.panel.sessionHistory
            onClicked: {
                if (island.panel.mode === "sessions" && !island.panel.sessionHistory)
                    island.panel.sessionHistory = true
                else {
                    island.panel.sessionHistory = true
                    island.panel.toggle("sessions")
                }
            }
        }

    }

    // An island drop is temporary by design; persistent files still belong in the explicit file shelf.
    DropArea {
        id: temporaryDrop
        anchors.fill: parent
        enabled: !island.expanded && !captureDrag.active && !island.panel.safeMode
            && island.panel.tools?.stashAvailable === true
        onEntered: drag => { drag.accepted = drag.hasUrls && (drag.supportedActions & Qt.CopyAction) !== 0 && Array.from(drag.urls).some(url => String(url).startsWith("file:///")) }
        onDropped: drop => {
            if (!drop.hasUrls || !(drop.supportedActions & Qt.CopyAction) || !island.panel.tools?.stashAvailable) return
            const count = island.panel.tools.addStashFiles(drop.urls)
            if (count <= 0) return
            drop.accept(Qt.CopyAction)
            island.panel.flashed = null
            island.panel.mode = "stash"
        }
        Rectangle {
            anchors.fill: parent
            visible: temporaryDrop.containsDrag
            radius: height / 2
            color: Qt.alpha(island.panel.accent, 0.2)
            border.color: island.panel.accent
        }
    }
}
