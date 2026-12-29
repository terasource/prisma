pragma ComponentBehavior: Bound
import QtQuick
import "."
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import "Language.js" as Language
import "Reminders.js" as Reminders

ColumnLayout {
    id: home
    objectName: "homeDashboard"
    required property var panel
    // A dock-hosted dashboard shares the panel's real providers and timer.
    // It routes supported destinations within the existing dock popup.
    property bool dockHosted: false
    readonly property bool sideDashboard: dockHosted && Look.refractLayout
    property var navigate: (name, centered) => panel.toggle(name, centered)
    // Smooth's tall, three-section home is shared by its dock and notch.
    // Refract's smaller resource-card dashboard remains independent.
    readonly property bool smoothHome: Look.layoutId === "smooth"
    readonly property bool compactHosted: dockHosted && !smoothHome
    readonly property bool fullHome: !compactHosted
    readonly property bool expandedHome: Look.dashboardExpanded || smoothHome
    property bool moreSections: false
    function weekDay(index) {
        const now = panel.clock
        const offset = smoothHome ? (now.getDay() + 6) % 7 : 0
        return new Date(now.getFullYear(), now.getMonth(), now.getDate() - offset + index)
    }
    readonly property var media: panel.session.media ?? ({})
    readonly property bool localClipboard: panel.nativeShell || panel.tools?.clipboardEnabled === true
    readonly property var clips: localClipboard || panel.tools?.clipboardPrivate === true || panel.presentationMode ? null : panel.clips
    // The same planner records appear here and in CalendarPane. Respect its
    // tasksPrivate policy even when the dashboard remains visible.
    readonly property bool planningPrivate: panel.presentationMode === true || panel.safeMode === true
        || panel.tools?.presentationMode === true || panel.tools?.clipboardPrivate === true
    readonly property bool plannerInteractive: !planningPrivate && visible && enabled && !!panel.planner
        && (dockHosted || panel.mode === "dashboard")
    readonly property var tasks: planningPrivate ? [] : (panel.planner?.tasks ?? []).filter(t => !t.completed)
    readonly property var alerts: panel.visibleDesktopNotices ?? []
    readonly property var agenda: planningPrivate ? [] : panel.plannerEvents.filter(e => panel.eventStart(e) >= panel.minute - 600000)
    readonly property var draft: planningPrivate ? null : Reminders.appointment(entry.text, panel.minute)
    onPlanningPrivateChanged: entry?.clear()
    function completeTask(identifier) {
        if (!plannerInteractive || !tasks.some(task => task.id === identifier)
            || typeof panel.planner.setCompleted !== "function") return false
        panel.planner.setCompleted(identifier, true)
        return true
    }
    function submitPlannerDraft() {
        if (!plannerInteractive || !entry.text.trim()) return false
        const parsed = draft
        const when = new Date(parsed?.at ?? 0)
        const ok = parsed ? panel.planner.addEvent?.(Qt.formatDate(when, "yyyy-MM-dd"), Qt.formatTime(when, "HH:mm"), parsed.text, "")
            : panel.planner.addTask?.(entry.text)
        if (ok) { entry.clear(); section = 1 }
        else panel.report(Language.text("Kayıt eklenemedi."))
        return !!ok
    }
    function openMail() { if (!panel.mailActivity.blocked) navigate("mail", true) }
    property int section: 1
    property var githubEvents: []
    property var request: null
    property string githubStatus: ""
    function readActivity() {
        const user = account.text.trim()
        if (!/^[a-zA-Z0-9][a-zA-Z0-9-]{0,38}$/.test(user) || request || panel.presentationMode) return
        const xhr = new XMLHttpRequest()
        request = xhr
        githubEvents = []
        githubStatus = "loading"
        xhr.open("GET", "https://api.github.com/users/" + user + "/events/public?per_page=30")
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || home.request !== xhr) return
            home.request = null
            try {
                if (xhr.status !== 200) throw new Error()
                const rows = JSON.parse(xhr.responseText)
                home.githubEvents = rows.filter(e => /^[a-zA-Z0-9_.-]+\/[a-zA-Z0-9_.-]+$/.test(e.repo?.name ?? ""))
                    .map(e => ({repo:e.repo.name, title:e.repo.name + " · " + e.type.replace(/Event$/, "")
                        + " · " + Language.locale().toString(new Date(e.created_at), "d MMM")}))
                home.githubStatus = ""
                home.panel.customize("githubUser", user)
            } catch (_) { home.githubStatus = "error" }
        }
        xhr.send()
        timeout.restart()
    }
    function cancelActivity() {
        const xhr = request
        request = null
        if (xhr) { xhr.abort(); githubStatus = "error" }
    }
    Timer { id: timeout; interval: 12000; onTriggered: home.cancelActivity() }
    spacing: home.expandedHome ? Look.gap : 6
    function timestamp(ms) {
        const t = Math.floor(Math.max(0, ms || 0) / 1000)
        return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0")
    }
    function focusFor(minutes) { panel.startFocusTimer(minutes) }
    readonly property bool clipboardActive: fullHome && section === 0 && (dockHosted ? visible : panel.mode === "dashboard")
        && !panel.presentationMode && !panel.safeMode && panel.tools?.clipboardPrivate !== true
    property var subscribedClips: null
    function updateClipboardSubscription() {
        const source = clipboardActive ? clips : null
        if (source === subscribedClips) return
        const old = subscribedClips
        subscribedClips = source
        old?.forget?.()
        source?.refresh?.()
    }
    onClipboardActiveChanged: updateClipboardSubscription()
    onClipsChanged: updateClipboardSubscription()
    Component.onCompleted: updateClipboardSubscription()
    Component.onDestruction: { cancelActivity(); subscribedClips?.forget?.() }
    component LabelText: Text {
        color: Look.ink
        font { family: Look.family; pixelSize: Look.bodySize; weight: Font.Medium }
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
    }
    component Seek: MediaSeekSlider {
        objectName: "dashboardSeek"
        session: home.panel.session
        interactionAllowed: !home.panel.presentationMode
        millisecondsPerUnit: home.media.duration ?? 0
        waveform: home.media.available === true && home.panel.mediaProgress >= 0
        playing: home.media.playing === true
        Layout.fillWidth: true
        Layout.minimumWidth: 40
        slim: home.expandedHome
        accent: Look.smoothPanels ? (Look.light ? "#985429" : "#e5b78b") : home.panel.accent
        showsWhenDisabled: home.expandedHome && home.panel.mediaProgress >= 0
        enabled: seekReady && home.panel.mediaProgress >= 0
        from: 0; to: 1; follows: Math.max(0, home.panel.mediaProgress)
        live: false
        Accessible.name: Language.text("Oynatma konumu")
    }
    component Key: PanelButton {
        Layout.preferredHeight: 28
        fontSize: 11
        iconSize: 15
    }
    component ReadingRing: Item {
        id: readingRing
        required property real fraction
        required property color tone
        property string glyph: ""
        Shape {
            anchors.fill: parent
            ShapePath {
                strokeColor: Look.chip; strokeWidth: 4; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                PathAngleArc { centerX: readingRing.width / 2; centerY: readingRing.height / 2; radiusX: Math.max(0, readingRing.width / 2 - 3); radiusY: radiusX; startAngle: -90; sweepAngle: 359.9 }
            }
            ShapePath {
                strokeColor: readingRing.tone; strokeWidth: 4; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                PathAngleArc { centerX: readingRing.width / 2; centerY: readingRing.height / 2; radiusX: Math.max(0, readingRing.width / 2 - 3); radiusY: radiusX; startAngle: -90; sweepAngle: Math.max(0.1, Math.min(359.9, readingRing.fraction * 359.9)) }
            }
        }
        SymbolIcon { visible: !!readingRing.glyph; anchors.centerIn: parent; width: parent.width * 0.47; height: width; name: readingRing.glyph; ink: Look.ink }
    }
    RowLayout {
        Layout.fillWidth: true
        LabelText {
            visible: home.compactHosted
            text: home.panel.timeText()
            font { pixelSize: Look.type(25); weight: Font.Bold; features: ({ "tnum": 1 }) }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            LabelText {
                Layout.fillWidth: true
                readonly property int hour: home.panel.clock.getHours()
                readonly property string greeting: Language.text(hour < 6 ? "İyi geceler" : hour < 12 ? "Günaydın" : hour < 18 ? "İyi günler" : "İyi akşamlar")
                text: home.smoothHome && !home.panel.presentationMode && home.panel.tools?.clipboardPrivate !== true && desktop.accountName
                    ? greeting + ", " + String(desktop.accountName).slice(0, 60) : greeting
                font { pixelSize: Look.type(home.compactHosted ? 12 : 17); weight: Font.Bold }
            }
            LabelText { Layout.fillWidth: home.compactHosted; color: Look.quiet; font.pixelSize: home.compactHosted ? Look.type(10) : Look.bodySize; text: Language.locale().toString(home.panel.clock, "dddd, d MMMM") }
        }
        LabelText { objectName: "homeGreetingClock"; visible: !home.compactHosted; text: home.panel.timeText(); font { pixelSize: Look.type(home.smoothHome ? 28 : 21); weight: Font.DemiBold } }
        Key { visible: !home.dockHosted && (home.expandedHome || Look.smoothStructure); iconOnly: true; symbol: "grid"; text: Language.text("Sekmeler"); onClicked: home.panel.showPanelTabs = !home.panel.showPanelTabs }
        Key {
            objectName: "dashboardStash"
            visible: home.panel.tools?.stashAvailable === true && !home.panel.safeMode
            iconOnly: true; symbol: "folder"; text: Language.text("Geçici raf")
            hasIndicator: (home.panel.tools?.stashEntries?.length ?? 0) > 0
            onClicked: home.navigate("stash", true)
        }
        Key {
            objectName: "refractDashboardControls"
            visible: home.sideDashboard
            iconOnly: true
            symbol: "sliders"
            text: Language.text("Hızlı ayarlar")
            onClicked: home.navigate("controls", true)
        }
        Key {
            visible: home.smoothHome
            iconOnly: true; symbol: "dots"; text: Language.text("Diğer işlemler")
            selected: home.moreSections || home.section === 4
            hasIndicator: !home.panel.mailActivity.blocked && home.panel.mailActivity.rows.length > 0
            onClicked: home.moreSections = !home.moreSections
        }
        Key { iconOnly: true; symbol: "gear"; text: Language.text("Ayarlar"); onClicked: {
            if (home.dockHosted) { home.panel.settingsSection = 0; home.navigate("appearance", true) }
            else home.panel.openSettings(0)
        } }
    }
    PanelCard {
        Layout.fillWidth: true
        id: player
        objectName: home.sideDashboard ? "refractDashboardPlayer" : "homeMediaCard"
        visible: home.fullHome || home.media.available === true
        readonly property real artSize: home.smoothHome ? Math.min(92, Math.max(52, Math.floor(width / 4.5)))
            : home.expandedHome ? Math.min(104, Math.max(68, Math.floor(width / 14) * Look.unit)) : 60
        Layout.preferredHeight: home.sideDashboard ? 105 : home.smoothHome ? artSize + 24 : home.expandedHome ? artSize + 2 * Look.gap : 78
        gradient: home.smoothHome || Look.smoothPanels || home.sideDashboard ? albumTint : null
        Gradient {
            id: albumTint
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.tint(Look.ground, Qt.alpha(home.panel.coverColors[0], Look.light ? 0.12 : 0.58)) }
            GradientStop { position: 1; color: Qt.tint(Look.ground, Qt.alpha(home.panel.coverColors[2], Look.light ? 0.05 : 0.24)) }
        }
        Loader {
            anchors.fill: parent
            anchors.margins: Look.gap
            active: home.sideDashboard
            sourceComponent: ColumnLayout {
                spacing: 1
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Look.gap
                    Item {
                        Layout.preferredWidth: 58
                        Layout.preferredHeight: 58
                        Image {
                            id: tileArt
                            anchors.fill: parent
                            source: home.panel.cover?.image?.toString() || home.media.artwork || ""
                            sourceSize: Qt.size(116, 116)
                            fillMode: Image.PreserveAspectCrop
                        }
                        CoverStandIn { anchors.fill: parent; visible: tileArt.status !== Image.Ready; media: home.media }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 2
                        LabelText { Layout.fillWidth: true; text: home.media.title || Language.text("Medya"); font.weight: Font.Bold; font.pixelSize: Look.type(14) }
                        LabelText { Layout.fillWidth: true; text: home.media.artist || home.media.player || ""; color: Look.quiet; font.pixelSize: Look.captionSize }
                    }
                    Repeater {
                        model: [["Previous", "previous", home.media.previous, Language.text("Önceki parça")],
                                ["PlayPause", home.media.playing ? "pause" : "play", home.media.playing ? home.media.pausable : home.media.playable, home.media.playing ? Language.text("Duraklat") : Language.text("Oynat")],
                                ["Next", "next", home.media.next, Language.text("Sonraki parça")]]
                        delegate: Key {
                            required property var modelData
                            Layout.preferredWidth: modelData[0] === "PlayPause" ? 38 : 24
                            Layout.preferredHeight: Layout.preferredWidth
                            iconOnly: true
                            selected: modelData[0] === "PlayPause"
                            accent: Look.ink
                            symbol: modelData[1]
                            text: modelData[3]
                            enabled: !!modelData[2]
                            onClicked: home.panel.session.mediaCommand(modelData[0])
                        }
                    }
                }
                Seek { Layout.preferredHeight: 12; waveform: false }
                RowLayout {
                    Layout.fillWidth: true
                    LabelText { Layout.fillWidth: true; color: Look.quiet; font.pixelSize: Look.captionSize; text: home.panel.mediaProgress >= 0 && home.media.duration > 0 ? home.timestamp(home.panel.mediaProgress * home.media.duration) : "—" }
                    LabelText { color: Look.quiet; font.pixelSize: Look.captionSize; text: home.panel.mediaProgress >= 0 && home.media.duration > 0 ? "-" + home.timestamp((1 - home.panel.mediaProgress) * home.media.duration) : "—" }
                }
            }
        }
        RowLayout {
            visible: !home.sideDashboard
            anchors.fill: parent
            anchors.margins: Look.gap
            spacing: Look.inset
            Item {
                Layout.preferredWidth: player.artSize
                Layout.preferredHeight: player.artSize
                Image {
                    id: cover
                    anchors.fill: parent
                    source: home.panel.cover?.image?.toString() || home.media.artwork || ""
                    sourceSize: Qt.size(208,208)
                    fillMode: Image.PreserveAspectCrop
                }
                CoverStandIn { anchors.fill: parent; visible: cover.status !== Image.Ready; media: home.media }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                LabelText { Layout.fillWidth: true; text: home.media.title || Language.text("Medya"); font.pixelSize: Look.type(home.expandedHome ? 16 : 12); font.weight: Font.Bold }
                LabelText { Layout.fillWidth: true; text: home.media.artist || home.media.player || ""; color: Look.quiet; font.pixelSize: Look.type(10) }
                Seek { visible: home.expandedHome; Layout.preferredHeight: 16 }
                RowLayout {
                    Layout.fillWidth: true
                    LabelText {
                        visible: home.expandedHome
                        Layout.fillWidth: true
                        font.pixelSize: Look.type(10)
                        color: Look.soft
                        horizontalAlignment: Text.AlignLeft
                        text: home.timestamp(home.panel.mediaProgress * home.media.duration)
                    }
                    spacing: 2
                    Repeater {
                        model: [["Previous","previous",home.media.previous,Language.text("Önceki parça")],
                                ["PlayPause",home.media.playing ? "pause" : "play",home.media.playing ? home.media.pausable : home.media.playable, home.media.playing ? Language.text("Duraklat") : Language.text("Oynat")],
                                ["Next","next",home.media.next,Language.text("Sonraki parça")]]
                        Key {
                            required property var modelData
                            Layout.preferredWidth: 28
                            selected: (home.smoothHome || Look.smoothPanels) && modelData[0] === "PlayPause"
                            accent: Look.light ? "#342a44" : "#ffffff"
                            iconOnly: true
                            symbol: modelData[1]
                            text: modelData[3]
                            enabled: !!modelData[2]
                            onClicked: home.panel.session.mediaCommand(modelData[0])
                        }
                    }
                    LabelText {
                        visible: home.expandedHome
                        Layout.fillWidth: true
                        font.pixelSize: Look.type(10)
                        color: Look.soft
                        horizontalAlignment: Text.AlignRight
                        text: home.timestamp(home.media.duration)
                    }
                    Seek { visible: !home.expandedHome }
                }
            }
        }
    }
    RowLayout {
        visible: home.compactHosted
        Layout.fillWidth: true
        spacing: Look.gap
        PanelCard {
            objectName: "refractDashboardTimerCard"
            Layout.fillWidth: home.sideDashboard
            Layout.preferredWidth: home.sideDashboard ? 1 : 126
            Layout.minimumWidth: 0
            Layout.preferredHeight: home.sideDashboard ? 128 : 142
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Look.gap
                spacing: 3
                RowLayout {
                    Layout.fillWidth: true
                    LabelText { Layout.fillWidth: true; text: Language.text("Odak"); color: Look.quiet; font.pixelSize: Look.captionSize }
                    Key {
                        objectName: "refractDashboardFocus"
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: 24
                        iconOnly: true
                        symbol: "timer"
                        text: Language.text("Odak")
                        onClicked: home.navigate("focus", true)
                    }
                }
                Item {
                    id: focusRing
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: home.sideDashboard ? 86 : 68
                    Layout.preferredHeight: Layout.preferredWidth
                    readonly property real fraction: Math.max(0, Math.min(1,
                        home.panel.remainingSeconds / Math.max(1, home.panel.timerMinutes * 60)))
                    Shape {
                        anchors.fill: parent
                        ShapePath {
                            strokeColor: Look.chip; strokeWidth: 4; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                            PathAngleArc { centerX: focusRing.width / 2; centerY: focusRing.height / 2; radiusX: centerX - 4; radiusY: radiusX; startAngle: -90; sweepAngle: 359.9 }
                        }
                        ShapePath {
                            strokeColor: home.panel.accent; strokeWidth: 4; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                            PathAngleArc { centerX: focusRing.width / 2; centerY: focusRing.height / 2; radiusX: centerX - 4; radiusY: radiusX; startAngle: -90; sweepAngle: Math.max(0.1, focusRing.fraction * 359.9) }
                        }
                    }
                    LabelText {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -9
                        text: home.panel.timerText
                        font { pixelSize: Look.type(home.sideDashboard ? 17 : 14); weight: Font.Bold; features: ({ "tnum": 1 }) }
                    }
                }
                Key {
                    parent: focusRing
                    objectName: "refractDashboardStartFocus"
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 13
                    width: 27; height: 27
                    iconOnly: true
                    selected: true
                    symbol: "play"
                    text: Language.text("Başlat")
                    enabled: !home.panel.timerRunning
                    onClicked: home.focusFor(home.panel.timerMinutes)
                }
            }
        }
        PanelCard {
            objectName: "refractDashboardTasksCard"
            Layout.fillWidth: true
            Layout.preferredWidth: home.sideDashboard ? 1 : implicitWidth
            Layout.minimumWidth: 0
            Layout.preferredHeight: home.sideDashboard ? 128 : 142
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Look.gap
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    LabelText { Layout.fillWidth: true; text: Language.text("Görevler"); color: Look.quiet; font.pixelSize: Look.captionSize }
                    LabelText { visible: !home.planningPrivate; text: String(home.tasks.length); color: Look.quiet; font.pixelSize: Look.captionSize }
                }
                Repeater {
                    model: home.compactHosted ? home.tasks.slice(0, 3) : []
                    Key {
                        id: taskButton
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        Layout.minimumWidth: 0
                        quiet: true
                        text: String(modelData.title || modelData.text || "").slice(0, 120)
                        contentItem: RowLayout {
                            spacing: Look.unit + 2
                            Rectangle {
                                Layout.preferredWidth: 14; Layout.preferredHeight: 14
                                radius: 7; color: "transparent"; border.width: 1.5; border.color: Look.quiet
                            }
                            LabelText { Layout.fillWidth: true; text: taskButton.text; font.pixelSize: Look.captionSize }
                        }
                        enabled: home.plannerInteractive
                        onClicked: home.completeTask(modelData.id)
                    }
                }
                LabelText {
                    visible: home.tasks.length === 0
                    Layout.fillWidth: true
                    text: Language.text(home.planningPrivate ? "Görevler özel modda gizli." : "Henüz kayıt yok")
                    color: Look.quiet
                    font.pixelSize: Look.captionSize
                }
                Item { Layout.fillHeight: true }
                Key {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 23
                    text: Language.text("Yeni görev")
                    symbol: "plus"
                    enabled: home.plannerInteractive
                    onClicked: if (home.plannerInteractive) entry.forceActiveFocus()
                }
            }
        }
    }
    RowLayout {
        visible: home.compactHosted && metricRepeater.count > 0
        Layout.fillWidth: true
        spacing: Look.gap
        Repeater {
            id: metricRepeater
            model: !home.compactHosted ? [] : [
                { label: Language.text("Bellek"), value: home.panel.memoryPercent, text: home.panel.memoryPercent + "%", hue: "#a99bff" },
                { label: Language.text("Disk") + " · " + Language.text("Kullanılabilir"), value: home.panel.homeVolume ? home.panel.homeVolume.free * 100 / home.panel.homeVolume.total : -1,
                    text: home.panel.homeVolume ? Language.locale().formattedDataSize(home.panel.homeVolume.free, 1) : "", hue: "#62d999" },
                { label: Language.text("İşlemci"), value: home.panel.cpuPercent, text: home.panel.cpuPercent + "%", hue: "#62b8e8" }
            ].filter(row => Number.isFinite(row.value) && row.value >= 0 && row.value <= 100).slice(0, 2)
            PanelCard {
                id: metric
                required property var modelData
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredHeight: home.sideDashboard ? 54 : 58
                RowLayout {
                    visible: home.sideDashboard
                    anchors.fill: parent
                    anchors.margins: Look.gap
                    spacing: Look.gap
                    ReadingRing {
                        objectName: "refractDashboardMetricRing"
                        Layout.preferredWidth: 35
                        Layout.preferredHeight: 35
                        fraction: metric.modelData.value / 100
                        tone: metric.modelData.hue
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 1
                        LabelText { Layout.fillWidth: true; text: metric.modelData.text; font.weight: Font.Bold; font.pixelSize: Look.type(15) }
                        LabelText { Layout.fillWidth: true; text: metric.modelData.label; color: Look.quiet; font.pixelSize: Look.captionSize }
                    }
                }
                ColumnLayout {
                    visible: !home.sideDashboard
                    anchors.fill: parent
                    anchors.margins: Look.gap
                    spacing: 2
                    LabelText { Layout.fillWidth: true; text: metric.modelData.label; color: Look.quiet; font.pixelSize: Look.captionSize }
                    LabelText { Layout.fillWidth: true; text: metric.modelData.text; font.pixelSize: Look.type(14); font.weight: Font.Bold }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 3
                        radius: 1.5; color: Look.chip
                        Rectangle { width: parent.width * metric.modelData.value / 100; height: parent.height; radius: parent.radius; color: metric.modelData.hue }
                    }
                }
            }
        }
    }
    PanelCard {
        objectName: "refractDashboardDeviceRow"
        visible: home.sideDashboard && deviceRows.count > 0
        Layout.fillWidth: true
        Layout.preferredHeight: 44
        RowLayout {
            anchors.fill: parent
            anchors.margins: Look.gap
            spacing: Look.gap
            Repeater {
                id: deviceRows
                model: home.sideDashboard ? [
                    { label: Language.text("Pil"), value: home.panel.batteryPercent, glyph: home.panel.charging ? "charging" : "battery", tone: "#62d999" },
                    { label: Language.text("Ses çıkışı"), value: home.panel.session.audioReady === true ? home.panel.session.volume : -1,
                      glyph: home.panel.session.muted ? "muted" : "volume", tone: home.panel.accent }
                ].filter(row => Number.isFinite(row.value) && row.value >= 0 && row.value <= 100) : []
                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    ReadingRing { Layout.preferredWidth: 30; Layout.preferredHeight: 30; fraction: modelData.value / 100; tone: modelData.tone; glyph: modelData.glyph }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 1
                        LabelText { Layout.fillWidth: true; text: modelData.label; font.weight: Font.Bold }
                        LabelText { Layout.fillWidth: true; text: modelData.value + "%"; color: Look.quiet; font.pixelSize: Look.captionSize }
                    }
                }
            }
        }
    }
    Rectangle {
        objectName: "homeTimerStrip"
        visible: home.fullHome
        Layout.fillWidth: true
        Layout.preferredHeight: home.smoothHome ? 52 : home.expandedHome ? 38 : 28
        color: home.smoothHome || Look.smoothPanels ? Look.card : "transparent"
        radius: 12
        RowLayout {
            anchors.fill: parent
            anchors.margins: home.expandedHome ? 5 : 0
            Key {
                Layout.fillWidth: true
                text: home.panel.timerRunning ? home.panel.timerText : Language.text("Odak")
                quiet: Look.smoothPanels
                symbol: "timer"
                onClicked: home.navigate("focus", true)
            }
            Repeater {
                model: [5, 15, 25]
                Key {
                    required property int modelData
                    objectName: "homeTimer" + modelData
                    text: home.expandedHome && modelData === 25 ? Language.text("Odak") + " 25" : modelData + Language.text(" dk")
                    selected: modelData === 25
                    accent: home.smoothHome ? home.panel.accent : (Look.bright || home.panel.accent)
                    enabled: !home.panel.timerRunning
                    onClicked: home.focusFor(modelData)
                }
            }
        }
    }
    Rectangle {
        objectName: "homeSectionStrip"
        visible: home.fullHome
        Layout.fillWidth: true
        Layout.preferredHeight: home.smoothHome ? 36 : 28
        radius: 9
        color: home.smoothHome || Look.smoothPanels ? Look.card : "transparent"
        RowLayout {
            anchors.fill: parent
            spacing: 3
            Repeater {
                objectName: "homeSections"
                model: home.smoothHome ? [Language.text("Pano"), Language.text("Görevler") + (home.tasks.length ? " " + home.tasks.length : ""),
                    Language.text("Bildirimler") + (home.alerts.length ? " " + home.alerts.length : "")]
                    : [Language.text("Pano"), Language.text("Görevler"), Language.text("Bildirimler"), Language.text("Posta"), "GitHub"]
                Key {
                    required property int index
                    required property string modelData
                    objectName: "homeSection" + index
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    text: modelData
                    fontSize: 10
                    selected: home.section === index
                    soft: home.smoothHome || Look.smoothPanels
                    ground: home.smoothHome || Look.smoothPanels ? "transparent" : Look.card
                    enabled: index !== 3 || !home.panel.mailActivity.blocked
                    hasIndicator: index === 3 && home.panel.mailActivity.rows.length > 0
                    onClicked: index === 3 ? home.openMail() : home.section = index
                }
            }
        }
    }
    RowLayout {
        visible: home.smoothHome && home.moreSections
        Layout.fillWidth: true
        Key {
            Layout.fillWidth: true
            text: Language.text("Posta")
            symbol: "note"
            enabled: !home.panel.mailActivity.blocked
            hasIndicator: home.panel.mailActivity.rows.length > 0
            onClicked: home.openMail()
        }
        Key {
            Layout.fillWidth: true
            text: "GitHub"
            symbol: "terminal"
            selected: home.section === 4
            onClicked: { home.section = home.section === 4 ? 1 : 4; home.moreSections = false }
        }
    }
    RowLayout {
        visible: home.fullHome && home.section === 4
        Layout.fillWidth: true
        PanelTextField {
            id: account
            Layout.fillWidth: true
            Layout.minimumWidth: 10
            placeholderText: Language.text("GitHub kullanıcı adı")
            maximumLength: 39
            text: Look.get("githubUser")
            onAccepted: home.readActivity()
        }
        Key {
            text: Language.text("Etkinlik")
            enabled: !!account.text.trim() && !home.request
            onClicked: home.readActivity()
        }
    }
    ListView {
        id: items
        objectName: "homeItems"
        visible: home.fullHome
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 38
        clip: true
        spacing: 3
        model: !home.fullHome ? [] : home.section === 0 ? (home.panel.tools?.clipboardPrivate === true || home.panel.presentationMode ? [] : home.localClipboard ? home.panel.tools?.clipboardEntries ?? [] : home.clips?.entries ?? []) : home.section === 1 ? home.tasks : home.section === 2 ? home.alerts : home.githubEvents
        delegate: PanelButton {
            id: homeRow
            required property var modelData
            width: items.width
            clip: true
            height: home.smoothHome ? 42 : 30
            tipEnabled: false
            enabled: home.section !== 1 || home.plannerInteractive
            text: String(modelData.title || modelData.summary || modelData.text || Language.text("Resim")).slice(0, 120)
            contentItem: RowLayout {
                spacing: home.smoothHome ? 9 : 0
                Rectangle {
                    visible: home.smoothHome
                    Layout.leftMargin: 6
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28
                    radius: Look.inset
                    color: Look.chip
                    SymbolIcon {
                        anchors.centerIn: parent; width: 15; height: 15; ink: Look.ink
                        name: home.section === 0 ? ({link:"link", image:"picture", color:"dropper", file:"folder"})[homeRow.modelData.kind] ?? "text"
                            : home.section === 1 ? "check" : home.section === 2 ? "bell" : "terminal"
                    }
                }
                LabelText {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    leftPadding: home.smoothHome ? 0 : 10
                    rightPadding: 10
                    verticalAlignment: Text.AlignVCenter
                    text: homeRow.text
                }
            }
            onClicked: {
                if (home.section === 4) Qt.openUrlExternally("https://github.com/" + modelData.repo)
                else if (home.section === 0 && home.localClipboard) home.panel.tools?.restoreClipboard(modelData.id)
                else if (home.section === 0) home.clips?.choose?.(modelData.index, false)
                else if (home.section === 1) home.completeTask(modelData.id)
                else if (modelData.actionable) home.panel.openDesktopNotice(modelData)
                else { home.panel.sessionHistory = true; home.navigate("sessions", true) }
            }
        }
        LabelText {
            objectName: "homeEmptyStatus"
            anchors.centerIn: parent
            color: Look.quiet
            visible: items.count === 0
            text: home.section === 1 && home.planningPrivate ? Language.text("Görevler özel modda gizli.")
                : home.section === 4 && home.githubStatus === "loading" ? Language.text("Yükleniyor…")
                : home.section === 4 && home.githubStatus === "error" ? Language.text("GitHub etkinliği alınamadı")
                : Language.text("Henüz kayıt yok")
        }
    }
    RowLayout {
        Layout.fillWidth: true
        LabelText { Layout.fillWidth: true; text: home.expandedHome || home.dockHosted ? Language.locale().toString(home.panel.clock, "MMMM yyyy") : Language.text("Takvim"); font.weight: Font.Bold }
        Key { iconOnly: true; symbol: "calendar"; text: Language.text("Takvim"); onClicked: home.navigate("calendar", true) }
    }
    RowLayout {
        visible: home.expandedHome || home.dockHosted
        Layout.fillWidth: true
        Repeater {
            model: 7
            LabelText {
                required property int index
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Look.type(10)
                color: Look.quiet
                objectName: "homeWeekHeader-" + index
                text: Language.locale().toString(home.weekDay(index), "ddd")
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Repeater {
            model: 7
            Key {
                required property int index
                objectName: "homeWeekDay-" + index
                readonly property date date: home.weekDay(index)
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: String(date.getDate())
                ground: Look.smoothPanels ? "transparent" : Look.card
                accent: home.smoothHome ? home.panel.accent : (Look.bright || home.panel.accent)
                selected: date.getFullYear() === home.panel.clock.getFullYear() && date.getMonth() === home.panel.clock.getMonth()
                    && date.getDate() === home.panel.clock.getDate()
                onClicked: {
                    home.panel.calendarYear = date.getFullYear()
                    home.panel.calendarMonth = date.getMonth()
                    home.panel.dashboardDay = date.getDate()
                    home.navigate("calendar", true)
                }
            }
        }
    }
    Repeater {
        model: home.agenda.slice(0, home.expandedHome ? 3 : 2)
        Key {
            required property var modelData
            Layout.fillWidth: true
            clip: true
            id: appointment
            contentItem: LabelText {
                text: appointment.text
                leftPadding: home.expandedHome ? 12 : 0
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: home.expandedHome ? Text.AlignLeft : Text.AlignHCenter
                font.pixelSize: Look.captionSize
                Rectangle {
                    visible: home.expandedHome
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3; height: 16; radius: 1.5
                    color: home.smoothHome ? home.panel.accent : Look.bright
                }
            }
            text: home.panel.momentText(home.panel.eventStart(modelData)) + " · " + modelData.title
            enabled: home.plannerInteractive
            onClicked: if (home.plannerInteractive) home.navigate("calendar", true)
        }
    }
    Item { visible: home.compactHosted; Layout.fillHeight: true; Layout.minimumHeight: 0 }
    LabelText {
        Layout.fillWidth: true
        visible: !!home.draft
        color: Look.quiet
        text: home.draft ? home.panel.momentText(home.draft.at) + " · " + home.draft.text : ""
    }
    RowLayout {
        Layout.fillWidth: true
        PanelTextField {
            id: entry
            objectName: "homeEntry"
            Layout.fillWidth: true
            Layout.minimumWidth: 10
            enabled: home.plannerInteractive
            placeholderText: Language.text(home.planningPrivate ? "Özel modda kapalı" : "Görev veya yarın 15:00 toplantı")
            onTextChanged: if (home.planningPrivate && text !== "") clear()
            onAccepted: home.submitPlannerDraft()
        }
        Key {
            id: add
            iconOnly: true
            text: home.draft ? Language.text("Takvim") : Language.text("Yeni görev")
            symbol: home.draft ? "calendar" : "plus"
            enabled: home.plannerInteractive && !!entry.text.trim()
            onClicked: home.submitPlannerDraft()
        }
    }
}
