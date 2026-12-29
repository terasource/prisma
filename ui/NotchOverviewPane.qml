pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "Reminders.js" as Reminders
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    readonly property var planner: typeof prizmaPlanner === "undefined" ? null : prizmaPlanner
    readonly property var tasks: (planner?.tasks ?? []).filter(task => !task.completed)
    readonly property var notices: panel.visibleDesktopNotices ?? []
    readonly property var weather: panel.overview?.weather ?? ({})
    readonly property int builtinCount: panel.overviewShownCards?.length ?? 4
    readonly property var cities: panel.overview?.cities ?? []
    readonly property var buildResults: panel.overview?.buildResults ?? []
    readonly property var buildRunning: panel.overview?.buildRunning ?? []
    readonly property var pastBuilds: (panel.overview?.buildHistory ?? []).filter(row => !buildResults.some(latest => latest.log === row.log))
    readonly property bool buildPrivate: isPresentation || panel.tools?.clipboardPrivate === true
    property bool buildHistoryExpanded: false
    readonly property var studio: typeof prizmaDeviceStudio === "undefined" ? null : prizmaDeviceStudio
    readonly property var library: typeof prizmaWorkspaceLibrary === "undefined" ? null : prizmaWorkspaceLibrary
    readonly property string projectPath: panel.layouts?.projectContext?.path || ""
    readonly property string projectName: panel.layouts?.projectContext?.name || ""
    readonly property bool isPresentation: panel.tools?.presentationMode === true
    readonly property var recentFile: !projectPath || isPresentation ? null
        : (library?.recentFiles ?? []).find(file => file.path.startsWith(projectPath + "/"))
    property string projectTabRequest: ""
    property var projectTabs: ({})
    property string buildLogError: ""
    property string sessionRouteError: ""
    readonly property double attentionMinute: Math.floor(panel.clock.getTime() / 60000) * 60000
    readonly property string projectTabStatus: {
        if (projectTabRequest) return Language.text("Kontrol ediliyor…")
        const result = projectTabs
        if (result.state === "no-profile") return Language.text("Bu projeye bağlı tek bir profilde kayıtlı sekme yok.")
        if (result.state === "busy") return Language.text("Başka bir sekme kontrolü sürüyor. Biraz sonra yeniden dene.")
        if (result.state === "expired") return Language.text("Sonuç güncel değil. Açık sekmeler için yeniden kontrol et.")
        if (result.state === "unavailable") return Language.text("Hiçbir tarayıcı canlı yanıt vermedi.")
        if (result.state === "ready" || result.state === "partial") {
            const summary = Language.text("Eşleşen açık adres: %1").arg(result.count)
            const note = result.state === "partial" ? Language.text(" · Kısmi sonuç") : ""
            return summary + note + (result.hosts?.length ? " · " + result.hosts.join(", ") : "")
        }
        return ""
    }
    onBuildResultsChanged: buildLogError = ""

    function openBuildLog(name) {
        if (buildPrivate || !visible) return
        buildLogError = panel.overview?.openBuildLog(name) ? "" : Language.text("Sonuç günlüğü açılamadı.")
        if (buildLogError)
            Qt.callLater(page.revealItem, buildError)
    }

    function revealItem(item) {
        if (!item.visible)
            return
        const flick = dashboard.contentItem
        const top = item.mapToItem(flick.contentItem, 0, 0).y
        const bottom = top + item.height
        if (top < flick.contentY)
            flick.contentY = top
        else if (bottom > flick.contentY + flick.height)
            flick.contentY = bottom - flick.height
    }

    function clearProjectTabs() {
        projectTabExpiry?.stop()
        projectTabRequest = ""
        projectTabs = ({})
    }
    function checkProjectTabs() {
        if (isPresentation || !projectPath || projectTabRequest) return
        const urls = panel.layouts?.projectBrowserUrls?.() ?? []
        if (!urls.length) {
            projectTabs = {state: "no-profile"}
            return
        }
        if (!panel.overview?.checkProjectTabs) {
            projectTabs = {state: "unavailable"}
            return
        }
        projectTabs = ({})
        projectTabRequest = panel.overview.checkProjectTabs(urls)
        if (!projectTabRequest) projectTabs = {state: "busy"}
    }
    Connections {
        target: page.panel.overview
        function onProjectTabsChecked(id, result) {
            if (page.isPresentation || id !== page.projectTabRequest) return
            page.projectTabRequest = ""
            page.projectTabs = result
            projectTabExpiry.restart()
        }
    }
    Timer {
        id: projectTabExpiry
        interval: 60000
        onTriggered: page.projectTabs = {state: "expired"}
    }
    function refreshBuildCards() {
        if (buildPrivate) panel.overview?.clearBuildResults?.()
        else panel.overview?.refreshBuildResult(projectPath)
    }
    onVisibleChanged: {
        if (!visible) { clearProjectTabs(); panel.overview?.clearBuildResults?.(); buildHistoryExpanded = false }
        else refreshBuildCards()
    }
    onBuildPrivateChanged: {
        buildHistoryExpanded = false
        buildLogError = ""
        if (visible) refreshBuildCards()
    }
    Connections {
        target: page.panel.layouts
        ignoreUnknownSignals: true
        function onProfilesChanged() { page.clearProjectTabs() }
        function onProjectChanged() { page.clearProjectTabs() }
    }
    onIsPresentationChanged: if (isPresentation) clearProjectTabs()
    readonly property var projectTask: !projectPath || isPresentation ? null
        : tasks.filter(task => task.projectPath === projectPath).pop()
    function addProjectTask() {
        if (isPresentation || !planner || !projectPath || !projectTaskInput.text.trim()) return
        if (planner.addProjectTask(projectTaskInput.text, projectPath))
            projectTaskInput.clear()
        else
            panel.report(Language.text("Proje görevi eklenemedi."))
    }
    function openAttention(item) {
        if (item.target === "build") {
            openBuildLog(item.log)
        } else if (item.target === "studio") {
            panel.openStudio(2)
        } else if (item.activity) {
            const event = item.activity
            if (event.agentFeed) { panel.sessionHistory = false; panel.toggle("sessions", true); return }
            if (panel.promptNotifications?.openSession(event.source || "", event.session || "", event.cwd || "")) {
                sessionRouteError = ""
                panel.mode = ""
            } else {
                sessionRouteError = Language.text("Oturum açılamadı.")
                Qt.callLater(page.revealItem, sessionError)
            }
        }
    }

    readonly property var attentionPriority: ({ approval: 0, question: 0, failed: 1, finished: 2 })
    readonly property bool showBuildAttention: !panel.focusQuiet || panel.focusBuildFailures
    readonly property bool showObsAttention: !panel.focusQuiet || panel.focusObsStatus
    readonly property var attention: [
        ...(panel.promptActivities ?? [])
            .filter(activity => ["approval", "question", "failed", "finished"].includes(activity.phase)
                && Number(activity.updated) > Math.max(panel.clearedHistoryAt || 0, attentionMinute - 30 * 60 * 1000))
            .sort((left, right) => attentionPriority[left.phase] - attentionPriority[right.phase]
                || Number(right.updated) - Number(left.updated))
            .slice(0, 2)
            .map(activity => ({
                text: (activity.source || "AI") + " · " + panel.promptStatus(activity),
                target: "sessions", activity,
                detail: [activity.project || Language.text("Oturum"), activity.agentFeed ? "" : (activity.session || "").slice(-8)].filter(Boolean).join(" · ")
            })),
        ...(!buildPrivate && showBuildAttention ? buildResults.filter(result => result.exitCode !== 0).map(result => ({
            text: result.kind === "test" ? Language.text("Son test başarısız") : Language.text("Son derleme başarısız"),
            target: "build", log: result.log
        })) : []),
        ...(showObsAttention && (studio?.recording || studio?.streaming)
            ? [{ text: studio.recording && studio.streaming ? Language.text("OBS kaydı ve yayın sürüyor")
                : studio.recording ? Language.text("OBS kaydı sürüyor") : Language.text("OBS yayını sürüyor"),
                target: "studio" }] : [])
    ]
    spacing: Look.gap
    Component.onCompleted: {
        panel.overview?.refreshWeather()
        refreshBuildCards()
        if (projectPath && !isPresentation) library?.refreshRecentFiles()
    }
    onProjectPathChanged: {
        clearProjectTabs()
        projectTaskInput?.clear()
        buildHistoryExpanded = false
        refreshBuildCards()
        if (projectPath && !isPresentation) library?.refreshRecentFiles()
    }
    Timer {
        running: page.visible && !page.buildPrivate
        repeat: true
        interval: 4000
        onTriggered: page.refreshBuildCards()
    }

    ScrollView {
        id: dashboard
        objectName: "overviewScroll"
        Layout.fillWidth: true; Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        ColumnLayout {
            width: dashboard.availableWidth
            spacing: Look.stained ? 6 : 9
    Rectangle {
        objectName: "overviewGreeting"
        visible: !page.panel.cloneReferenceDensity || page.isPresentation || page.builtinCount < 4
        Layout.fillWidth: true
        implicitHeight: greeting.implicitHeight + (Look.stained ? 18 : 0)
        radius: Look.cardRadius
        color: Look.stained ? Look.pane("plum") : "transparent"
    RowLayout {
        id: greeting
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: Look.stained ? 14 : 4; rightMargin: anchors.leftMargin }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Text {
                Layout.fillWidth: true
                readonly property int hour: page.panel.clock.getHours()
                readonly property string who: page.isPresentation ? "" : String(desktop.accountName ?? "").trim().split(/\s+/)[0]
                text: (hour < 6 ? Language.text("İyi geceler") : hour < 12 ? Language.text("Günaydın") : hour < 18 ? Language.text("İyi günler") : Language.text("İyi akşamlar"))
                    + (who ? ", " + who.charAt(0).toLocaleUpperCase() + who.slice(1) : "")
                elide: Text.ElideRight
                color: page.panel.ink
                font { family: page.panel.typeface; pixelSize: Look.type(17); weight: Look.heavy; letterSpacing: -0.2 }
            }
            Text {
                text: Language.locale().toString(page.panel.clock, "d MMMM dddd")
                color: Look.quiet
                font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium }
            }
        }
        Text {
            text: page.panel.timeText()
            color: page.panel.ink
            font { family: page.panel.typeface; pixelSize: Look.type(27); weight: Look.heavy; letterSpacing: -0.6; features: ({ "tnum": 1 }) }
        }
        PanelButton {
            objectName: "overviewCompactBell"
            visible: !page.isPresentation && (page.builtinCount < 4 || builtinGrid.stackCards)
            Layout.preferredWidth: 32; Layout.preferredHeight: 32
            text: Language.text("Bildirimler")
            iconOnly: true; symbol: "bell"
            onClicked: { page.panel.sessionHistory = true; page.panel.toggle("sessions", true) }
        }
    }
    }
    WidgetGrid {
        id: builtinGrid
        panel: page.panel
        visible: !page.isPresentation && page.builtinCount > 0
        Layout.fillWidth: true
        Layout.preferredHeight: implicitHeight
        onCityWanted: citySearch.forceActiveFocus()
    }
    RowLayout {
        Layout.fillWidth: true
        visible: page.panel.widgetPacksBlocked === false
        spacing: Look.gap
        Text {
            Layout.fillWidth: true
            text: Language.text("Widget paketleri")
            color: Look.quiet
            font { family: page.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
        }
        PanelButton {
            objectName: "overviewWidgetPacks"
            text: Language.text("Widget paketlerini yönet")
            symbol: "settings"
            iconOnly: true
            Layout.preferredWidth: 30; Layout.preferredHeight: 27
            onClicked: page.panel.toggle("widgetPacks", true)
        }
    }
    RowLayout {
        objectName: "overviewWidgetPackCards"
        Layout.fillWidth: true
        visible: page.panel.widgetPacksBlocked === false && page.panel.installedWidgetPacks.length > 0
        spacing: Look.gap
        Repeater {
            model: page.panel.installedWidgetPacks
            delegate: ManifestMetricCard {
                required property var modelData
                panel: page.panel
                pack: modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: implicitHeight
            }
        }
    }
    PanelCard {
        id: playing
        stain: "rose"
        objectName: "overviewMedia"
        readonly property var media: page.panel.session.media ?? ({})
        visible: !page.isPresentation && media.available === true && !!media.title
        Layout.fillWidth: true
        Layout.preferredHeight: 66
        radius: Look.corner(18)
        hovered: openMusicPage.containsMouse
        MouseArea { id: openMusicPage; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.panel.toggle("activity", true) }
        Item {
            id: art
            x: 9; anchors.verticalCenter: parent.verticalCenter
            width: 48; height: 48
            Image { id: cover; anchors.fill: parent; source: page.panel.cover?.image?.toString() || (playing.media.artwork ?? ""); sourceSize: Qt.size(144, 144); fillMode: Image.PreserveAspectCrop; visible: status === Image.Ready }
            CoverStandIn { anchors.fill: parent; visible: !cover.visible; media: playing.media }
        }
        Column {
            anchors { left: art.right; leftMargin: 12; right: buttons.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
            spacing: 2
            Text { width: parent.width; text: playing.media.title ?? ""; textFormat: Text.PlainText; elide: Text.ElideRight; color: page.panel.ink; font { family: page.panel.typeface; pixelSize: Look.type(13); weight: Font.DemiBold } }
            Text { width: parent.width; text: playing.media.artist || page.panel.mediaSource; textFormat: Text.PlainText; elide: Text.ElideRight; color: Look.soft; font { family: page.panel.typeface; pixelSize: Look.captionSize } }
        }
        Row {
            id: buttons
            anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
            component Key: PanelButton { width: 32; height: 32; iconOnly: true; iconSize: 17; tipEnabled: false }
            Key { text: Language.text("Önceki parça"); symbol: "rewind"; enabled: playing.media.previous === true; onClicked: page.panel.session.mediaCommand("Previous") }
            Key { objectName: "overviewPlay"; text: playing.media.playing ? Language.text("Duraklat") : Language.text("Oynat"); symbol: playing.media.playing ? "pause-filled" : "play-filled"; iconSize: 20; onClicked: page.panel.session.mediaCommand("PlayPause") }
            Key { text: Language.text("Sonraki parça"); symbol: "fast-forward"; enabled: playing.media.next === true; onClicked: page.panel.session.mediaCommand("Next") }
        }
    }
    PanelTextField {
        id: quickAdd
        objectName: "overviewQuickAdd"
        visible: !page.isPresentation && !!page.planner
        Layout.fillWidth: true
        Layout.preferredHeight: 36
        maximumLength: 240
        placeholderText: Language.text("Bugüne ekle: “15:00 dişçi” ya da yapılacak bir şey")
        Accessible.name: placeholderText
        onAccepted: {
            const words = text.trim()
            if (!words) return
            const reminder = Reminders.parse(words, Date.now())
            if (reminder ? !page.planner.addReminder(reminder.at, reminder.text) : !page.planner.addTask(words)) {
                page.panel.report(Language.text("Kaydedilemedi."))
                return
            }
            clear()
            page.panel.flash(reminder ? "timer" : "check", reminder ? page.panel.momentText(reminder.at) + " · " + reminder.text : Language.text("Görev eklendi"), -1, "#a5edc5", 2200)
        }
    }
    SummaryCard {
        objectName: "overviewNextEvent"
        readonly property var event: page.panel.nextEvent
        visible: !!event && !page.isPresentation
        Layout.fillWidth: true
        title: event ? event.time + " · " + event.title : ""
        detail: event?.link ? Language.text("Toplantıya katıl") : Language.text("Takvimi aç")
        symbol: "calendar"
        onClicked: if (event.link) page.panel.joinEvent(event.id); else page.panel.toggle("calendar", true)
    }
    // Pinned notes first, as on their own page; a click goes there.
    PanelCard {
        id: noteCard
        stain: "ochre"
        objectName: "overviewNotes"
        readonly property var latest: page.isPresentation ? [] : Array.from(page.panel.notes?.entries ?? []).slice(0, 3)
        visible: latest.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: noteLines.implicitHeight + 22
        hovered: openNotesPage.containsMouse
        MouseArea { id: openNotesPage; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: Language.text("Notlar"); onClicked: page.panel.toggle("notes", true) }
        Column {
            id: noteLines
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 12; rightMargin: 12 }
            spacing: 6
            Repeater {
                model: noteCard.latest
                Row {
                    id: noteLine
                    required property var modelData
                    required property int index
                    width: noteLines.width
                    spacing: 9
                    SymbolIcon { width: 14; height: 14; anchors.verticalCenter: parent.verticalCenter; name: noteLine.modelData.pinned ? "pin" : "note"; ink: "#ffcc00" }
                    Text {
                        objectName: "overviewNote" + noteLine.index
                        width: parent.width - 23
                        text: String(noteLine.modelData.text).split("\n").map(line => line.trim()).filter(Boolean).join(" · ")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: page.panel.ink
                        font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.Medium }
                    }
                }
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: page.attention.length > 0 && !page.isPresentation
        SectionHeading { panel: page.panel; title: Language.text("Dikkat isteyenler"); Layout.fillWidth: true }
        Repeater {
            model: page.attention
            SummaryCard {
                required property var modelData
                required property int index
                objectName: "overviewAttention" + index
                Layout.fillWidth: true
                title: modelData.text
                detail: modelData.activity ? modelData.detail
                    : modelData.target === "build" ? Language.text("Sonuç günlüğünü aç") : Language.text("Ayrıntılara git")
                Accessible.description: modelData.activity ? Language.text("Oturumu aç") : ""
                symbol: "history"
                onClicked: page.openAttention(modelData)
            }
        }
    }
    Repeater {
        model: page.isPresentation ? [] : page.panel.jobs
        PanelCard {
            id: jobCard
            required property var modelData
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            light: 0.45
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    AppBadge { Layout.preferredWidth: 17; Layout.preferredHeight: 17; app: page.panel.jobApp(jobCard.modelData); symbol: jobCard.modelData.icon }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideMiddle
                        textFormat: Text.PlainText
                        text: jobCard.modelData.title + (jobCard.modelData.detail ? " · " + jobCard.modelData.detail : "")
                        color: page.panel.ink
                        font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                    }
                    Text {
                        text: jobCard.modelData.progress >= 0 ? jobCard.modelData.progress + "%" : Language.text("sürüyor")
                        color: page.panel.muted
                        font { family: page.panel.typeface; pixelSize: Look.captionSize }
                    }
                }
                GlowBar {
                    Layout.fillWidth: true
                    visible: jobCard.modelData.progress >= 0
                    tone: page.panel.accent
                    progress: jobCard.modelData.progress / 100
                }
            }
        }
    }
    Flow {
        objectName: "overviewProjects"
        Layout.fillWidth: true
        spacing: 6
        visible: !page.panel.nativeShell && !page.isPresentation && page.panel.layouts?.available === true
        Repeater {
            model: page.panel.layouts?.profiles ?? []
            PanelButton {
                required property var modelData
                text: modelData.name
                symbol: "layouts"
                enabled: !page.panel.layouts.busy
                accent: page.panel.accent
                Accessible.description: Language.text("Uygulamaları aç ve pencereleri yerine koy")
                onClicked: page.panel.openProject(modelData.id)
            }
        }
        PanelButton {
            text: Language.text("Bu düzeni proje olarak kaydet")
            symbol: "plus"
            accent: page.panel.accent
            onClicked: page.panel.toggle("profiles")
        }
    }
    Text {
        id: sessionError
        objectName: "overviewSessionError"
        Layout.fillWidth: true
        visible: !page.isPresentation && text !== ""
        text: page.sessionRouteError
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: page.panel.ink
        font.pixelSize: Look.captionSize
    }
    Repeater {
        model: page.buildPrivate ? [] : page.buildRunning
        SummaryCard {
            required property var modelData
            required property int index
            objectName: "overviewRunningBuild" + index
            Layout.fillWidth: true
            title: (modelData.kind === "test" ? Language.text("Test") : Language.text("Derleme")) + " · " + Language.text("Çalışıyor")
            detail: (modelData.project || "") + " · " + (Number(modelData.durationMs || 0) / 1000).toFixed(1) + Language.text(" sn")
            symbol: "timer"
            focusPolicy: Qt.NoFocus
            enabled: false
            Accessible.description: Language.text("Güncel durum · Son ölçülen süre")
        }
    }
    Repeater {
        model: page.buildPrivate ? [] : page.buildResults
        SummaryCard {
            required property var modelData
            objectName: modelData.kind === "test" ? "overviewTestResult" : "overviewBuildResult"
            Layout.fillWidth: true
            title: (modelData.kind === "test" ? Language.text("Test") : Language.text("Derleme"))
                + " · " + (modelData.exitCode === 0 ? Language.text("Başarılı") : Language.text("Başarısız"))
            detail: Language.text("Son sonuç") + " · " + (modelData.project || "") + " · "
                + (Number(modelData.durationMs || 0) / 1000).toFixed(1) + Language.text(" sn")
            symbol: "check"
            Accessible.description: Language.text("Sonuç günlüğünü aç") +
                (modelData.exitCode ? ". " + Language.text("Çıkış kodu: %1").arg(modelData.exitCode) : "")
            onClicked: page.openBuildLog(modelData.log)
        }
    }
    PanelButton {
        objectName: "overviewBuildHistoryToggle"
        visible: !page.buildPrivate && page.pastBuilds.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: 28
        symbol: "history"
        text: Language.text("Önceki sonuçlar (%1)").arg(page.pastBuilds.length)
        selected: page.buildHistoryExpanded
        onClicked: page.buildHistoryExpanded = !page.buildHistoryExpanded
    }
    Repeater {
        model: !page.buildPrivate && page.buildHistoryExpanded ? page.pastBuilds : []
        SummaryCard {
            required property var modelData
            required property int index
            objectName: "overviewBuildHistory" + index
            Layout.fillWidth: true
            title: (modelData.kind === "test" ? Language.text("Test") : Language.text("Derleme"))
                + " · " + (modelData.exitCode === 0 ? Language.text("Başarılı") : Language.text("Başarısız"))
            detail: (modelData.project || "") + " · " + Language.locale().toString(new Date(modelData.finishedAt), "d MMM HH:mm")
                + " · " + (Number(modelData.durationMs || 0) / 1000).toFixed(1) + Language.text(" sn")
            symbol: "history"
            Accessible.description: Language.text("Sonuç günlüğünü aç")
            onClicked: page.openBuildLog(modelData.log)
        }
    }
    Text {
        id: buildError
        objectName: "overviewBuildError"
        Layout.fillWidth: true
        visible: !page.buildPrivate && text !== ""
        text: page.buildLogError
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: page.panel.ink
        font.pixelSize: Look.captionSize
    }
    SummaryCard {
        visible: !!page.projectPath && !page.isPresentation
        Layout.fillWidth: true
        title: Language.text("Devam et") + " · " + page.projectName
        detail: page.recentFile?.name || Language.text("Bu proje için yakın zamanda açılmış dosya yok")
        symbol: "folder"
        onClicked: {
            if (page.recentFile)
                page.library?.openRecentFile(page.recentFile.path)
            else
                page.panel.toggle("profiles", true)
        }
    }
    RowLayout {
        visible: !!page.projectPath && !!page.projectTask && !page.isPresentation
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            text: page.projectTask ? Language.text("Son görev: ") + page.projectTask.title : ""
            color: page.panel.ink
            textFormat: Text.PlainText
            elide: Text.ElideRight
        }
        PanelButton {
            text: Language.text("Tamamla")
            symbol: "check"
            onClicked: if (page.projectTask) page.planner?.setCompleted(page.projectTask.id, true)
        }
    }
    RowLayout {
        visible: !!page.projectPath && !!page.planner && !page.isPresentation
        Layout.fillWidth: true
        PanelTextField {
            id: projectTaskInput
            Layout.fillWidth: true
            placeholderText: Language.text("Bu projeye görev ekle")
            Accessible.name: placeholderText
            maximumLength: 240
            onAccepted: page.addProjectTask()
        }
        PanelButton {
            text: Language.text("Ekle")
            symbol: "plus"
            enabled: projectTaskInput.text.trim() !== ""
            onClicked: page.addProjectTask()
        }
        PanelButton {
            objectName: "overviewProject"
            text: Language.text("Proje sayfası")
            symbol: "folder"
            onClicked: page.panel.toggle("project", true)
        }
    }
    ColumnLayout {
        visible: !!page.projectPath && !page.isPresentation
        Layout.fillWidth: true
        GridLayout {
            id: tabActions
            Layout.fillWidth: true
            columnSpacing: 6
            rowSpacing: 2
            columns: diagnostics.visible && width >= checkTabs.implicitWidth + diagnostics.implicitWidth + columnSpacing ? 2 : 1
            DashboardAction {
                id: checkTabs
                objectName: "projectTabCheck"
                Layout.fillWidth: tabActions.columns === 1
                Layout.preferredHeight: 32
                text: Language.text("Proje sekmelerini kontrol et")
                symbol: "globe"
                Accessible.description: page.projectTabStatus
                onClicked: page.checkProjectTabs()
            }
            DashboardAction {
                id: diagnostics
                objectName: "projectTabDiagnostics"
                Layout.fillWidth: tabActions.columns === 1
                Layout.preferredHeight: 32
                text: Language.text("Tarayıcı tanısı")
                symbol: "check"
                visible: ["unavailable", "partial"].includes(page.projectTabs.state)
                onClicked: page.panel.openStudio(4)
            }
        }
        Text {
            Layout.fillWidth: true
            visible: text !== ""
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            color: page.panel.muted
            text: page.projectTabStatus
        }
        Text {
            Layout.fillWidth: true
            visible: text !== ""
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            color: page.panel.muted
            font.pixelSize: Look.captionSize
            text: {
                const browsers = page.projectTabs.browsers
                if (!browsers) return ""
                const labels = {replied: Language.text("yanıtladı"), partial: Language.text("kısmi yanıt"),
                    "no-reply": Language.text("yanıt yok"), "not-checked": Language.text("kontrol edilemedi"),
                    "no-endpoint": Language.text("dinleyen köprü yok")}
                return [["Chrome", "chrome"], ["Chromium", "chromium"], ["Firefox", "firefox"]]
                    .map(entry => entry[0] + ": " + labels[browsers[entry[1]]]).join(" · ")
            }
        }
    }
    GridLayout {
        Layout.fillWidth: true
        columns: 2
        rowSpacing: 6
        columnSpacing: 6

        SummaryCard {
            objectName: "overviewDay"
            visible: !page.panel.nativeShell
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            readonly property var log: typeof prizmaDay === "undefined" ? null : prizmaDay
            readonly property var first: log?.entries?.[0] ?? null
            title: Language.text("Gün özeti")
            detail: !log?.enabled ? Language.text("Süre tutma kapalı.") : [page.panel.durationText(log.seconds),
                first ? first.name || desktop.windowApp?.("", first.app)?.name || first.app : ""].filter(Boolean).join(" · ")
            symbol: "timer"
            onClicked: page.panel.toggle("day", true)
        }
        SummaryCard {
            Layout.fillWidth: true
            visible: !page.isPresentation
            title: Language.text("Bildirimler")
            detail: page.notices[0]?.summary || Language.text("Bildirim geçmişi")
            symbol: "history"
            onClicked: { page.panel.sessionHistory = true; page.panel.toggle("sessions", true) }
        }
        SummaryCard {
            Layout.fillWidth: true
            title: Language.text("Dosya rafı")
            detail: (page.panel.tools?.shelfEntries?.length ?? 0) + Language.text(" öğe")
            symbol: "folder"
            onClicked: page.panel.toggle("tools", true)
        }
        SummaryCard {
            Layout.fillWidth: true
            title: Language.text("Yapılacaklar")
            detail: page.tasks[0]?.title || Language.text("Görev ekle")
            symbol: "check"
            onClicked: { page.panel.toggle("calendar", true); page.panel.openTasksRequested() }
        }
        SummaryCard {
            Layout.fillWidth: true
            title: Language.text("AI sohbeti")
            detail: Language.text("Ada içinde mesaj yaz")
            symbol: "spark"
            onClicked: page.panel.toggle("chat", true)
        }
        SummaryCard {
            Layout.fillWidth: true
            Layout.columnSpan: 2
            visible: !page.panel.nativeShell
            title: Language.text("Stüdyo ve telefon")
            detail: Language.text("Ses, kamera, OBS ve cihazlar")
            symbol: "microphone"
            onClicked: page.panel.openStudio(0)
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: !page.panel.nativeShell
        PanelTextField {
            id: citySearch
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            enabled: !!page.panel.overview
            placeholderText: Language.text("Hava durumu için şehir ara")
            Accessible.name: placeholderText
            placeholderTextColor: page.panel.muted
            color: page.panel.ink
            padding: 7
            background: Rectangle {
                radius: Look.smallRadius
                color: "#22ffffff"
                border.color: citySearch.activeFocus ? page.panel.accent : "#29ffffff"
            }
            onAccepted: page.panel.overview?.searchCity(text)
        }
        PanelButton {
            text: Language.text("Şehir ara")
            symbol: "search"
            iconOnly: true
            enabled: citySearch.enabled && citySearch.text.trim().length > 1
            Layout.preferredWidth: 31
            Layout.preferredHeight: 31
            onClicked: page.panel.overview.searchCity(citySearch.text)
        }
    }

    Text {
        Layout.fillWidth: true
        text: page.panel.overview?.weatherStatus ?? ""
        visible: text !== ""
        color: page.panel.muted
        font { family: page.panel.typeface; pixelSize: Look.captionSize }
        wrapMode: Text.WordWrap
    }

    ListView {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(120, count * 31)
        model: page.cities
        clip: true
        spacing: 3
        delegate: ItemDelegate {
            required property int index
            required property var modelData
            width: ListView.view.width
            height: 28
            text: modelData.label
            onClicked: page.panel.overview.selectCity(index)
            contentItem: Text { text: modelData.label; color: page.panel.ink; font.pixelSize: Look.captionSize }
            background: Rectangle { radius: Look.corner(7); color: parent.hovered ? "#30ffffff" : "#16ffffff" }
        }
    }

        }
    }
    component DashboardAction: PanelButton {
        id: action
        Keys.onReturnPressed: action.click()
        Keys.onEnterPressed: action.click()
        onActiveFocusChanged: if (activeFocus) page.revealItem(action)
    }

    component SummaryCard: Button {
        id: tile
        required property string title
        required property string detail
        required property string symbol
        property string brand: ""
        property string app: ""
        implicitHeight: 56
        padding: 7
        hoverEnabled: true
        Accessible.name: title + ", " + detail
        Keys.onReturnPressed: tile.click()
        Keys.onEnterPressed: tile.click()
        onActiveFocusChanged: if (activeFocus) page.revealItem(tile)
        background: PanelCard { hovered: tile.hovered; pressed: tile.down; focused: tile.activeFocus }
        contentItem: RowLayout {
            spacing: 9
            Item {
                implicitWidth: 28
                implicitHeight: 28
                AppBadge { id: tileApp; anchors.centerIn: parent; width: 26; height: 26; brand: tile.brand; app: tile.app }
                IconBadge { anchors.fill: parent; visible: !tileApp.known; symbol: tile.symbol }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text: tile.title
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: page.panel.ink
                    font { family: page.panel.typeface; pixelSize: Look.type(13); weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    text: tile.detail
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: page.panel.muted
                    font { family: page.panel.typeface; pixelSize: Look.type(10) }
                }
            }
        }
    }
}
