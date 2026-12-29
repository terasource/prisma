pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "Tones.js" as Tones
import "NotificationFilters.js" as NotificationFilters
import "AgentObservation.js" as AgentObservation
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

ColumnLayout {
    id: pane
    objectName: "sessionsPane"
    required property var panel
    readonly property var notifications: panel.promptNotifications
    readonly property var history: panel.presentationMode ? [] : [...(notifications?.history ?? []), ...(panel.visibleDesktopNotices ?? [])]
        .filter(row => row.at > panel.clearedHistoryAt)
        .sort((a, b) => b.at - a.at)
    // Notices of one program share a row; the newest speaks for them until the group is opened.
    property string openedGroup: ""
    readonly property bool drilling: showingHistory && openedGroup !== ""
    property string category: "all"
    readonly property var snoozes: panel.activeHistorySnoozes ?? []
    readonly property int snoozedCount: snoozes.length
    readonly property var unreadReplies: panel.unreadHistoryReplies ?? []
    readonly property var filteredHistory: NotificationFilters.matching(NotificationFilters.historySlice(history, snoozes, category === "snoozed"),
        search.text, category, unreadReplies, seenBefore)
    readonly property var matchingUnread: filteredHistory.filter(row => unreadReplies.some(entry => NotificationFilters.sameNotice(row, entry)))
    readonly property bool filtering: category !== "all" || search.text.trim() !== ""
    function resetFilter() { search.clear(); category = "all"; openedGroup = "" }
    Connections {
        target: pane.panel
        function onPresentationModeChanged() { if (pane.panel.presentationMode) pane.resetFilter() }
        function onMailPrivacyBlockedChanged() { if (pane.panel.mailPrivacyBlocked) pane.resetFilter() }
        function onSnoozeBlockedChanged() { if (pane.panel.snoozeBlocked && ["snoozed","unread"].includes(pane.category)) pane.resetFilter() }
    }
    property double seenBefore: -1
    function groupKey(row) {
        return row.desktop ? "d:" + row.source : category === "unread" ? "a:" + row.source : ""
    }
    // A detail view contains only the already-filtered records of the source.
    // Never infer a new action/receipt from a display label or group count.
    readonly property var drillRows: drilling ? filteredHistory.filter(row => groupKey(row) === openedGroup) : []
    onDrillRowsChanged: if (drilling && drillRows.length === 0) closeGroup()
    function openGroup(key) {
        if (!showingHistory || panel.presentationMode || !key
                || filteredHistory.filter(row => groupKey(row) === key).length < 2) return
        openedGroup = key
        rows.positionViewAtBeginning()
        groupBack.forceActiveFocus()
    }
    function closeGroup() {
        openedGroup = ""
        rows.positionViewAtBeginning()
    }
    Keys.onEscapePressed: event => {
        if (drilling) { closeGroup(); event.accepted = true }
        else event.accepted = false
    }
    readonly property var grouped: {
        if (drilling) return drillRows.map(row => Object.assign({}, row, {expandedGroup: true}))
        const rows = [], groups = new Map()
        for (const row of filteredHistory) {
            const key = groupKey(row)
            if (!key) { rows.push(row); continue }
            if (groups.has(key)) { groups.get(key).more++; continue }
            const entry = Object.assign({}, row, {group: key, more: 0})
            groups.set(key, entry)
            rows.push(entry)
        }
        return rows
    }
    Component.onCompleted: { seenBefore = panel.noticesSeenAt; if (showingHistory) panel.noticesSeenAt = Date.now() }
    onShowingHistoryChanged: {
        if (showingHistory && seenBefore >= 0) panel.noticesSeenAt = Date.now()
        if (!showingHistory) resetFilter()
    }
    readonly property var allSessions: panel.previewPrompt ? [panel.previewPrompt] : panel.promptActivities
    readonly property bool agentPrivate: panel.presentationMode || panel.tools?.clipboardPrivate === true
    readonly property var scopedSessions: agentPrivate ? allSessions.filter(row => !row.agentFeed) : allSessions
    readonly property bool hasAgentRows: scopedSessions.some(row => row.agentFeed)
    readonly property bool hasProviderObservation: scopedSessions.some(row => row.agentFeed && !!row.agentProvider)
    readonly property bool hasWorkspaceObservation: scopedSessions.some(row => row.agentFeed && !!row.agentWorkspaceKey)
    property string sessionState: "all"
    property string sessionProvider: "all"
    property string sessionWorkspace: "all"
    readonly property var providerChoices: AgentObservation.providerChoices(scopedSessions, Language.text("Tüm sağlayıcılar"), Language.text("Belirtilmemiş sağlayıcı"), Language.text("Diğer"))
    readonly property var workspaceChoices: AgentObservation.workspaceChoices(scopedSessions, Language.text("Tüm çalışma alanları"), Language.text("Belirtilmemiş alan"))
    readonly property var sessions: scopedSessions.filter(row => AgentObservation.matches(row, sessionState, sessionProvider, sessionWorkspace))
    function resetAgentFilters() { sessionState = "all"; sessionProvider = "all"; sessionWorkspace = "all" }
    onAgentPrivateChanged: if (agentPrivate) resetAgentFilters()
    onProviderChoicesChanged: if (!providerChoices.some(item => item.key === sessionProvider)) sessionProvider = "all"
    onWorkspaceChoicesChanged: if (!workspaceChoices.some(item => item.key === sessionWorkspace)) sessionWorkspace = "all"
    onHasAgentRowsChanged: if (!hasAgentRows) resetAgentFilters()
    readonly property bool showingHistory: panel.sessionHistory
    readonly property bool cloneHistory: panel.cloneReferenceDensity === true && showingHistory
    readonly property bool showHistoryFilters: !cloneHistory || panel.cloneHistoryFiltersShown
    property string routeError: ""
    spacing: cloneHistory ? 5 : Look.gap

    readonly property bool agentChooserAllowed: visible && !agentPrivate && !panel.safeMode
        && panel.mode === "sessions" && !showingHistory && notifications?.agentFeedSupported === true
    property var activeAgentChooser: null
    function closeAgentChooser() {
        const dialog = activeAgentChooser
        activeAgentChooser = null
        if (dialog) { dialog.close(); dialog.destroy() }
    }
    onAgentChooserAllowedChanged: if (!agentChooserAllowed) closeAgentChooser()
    onNotificationsChanged: closeAgentChooser()
    function openAgentChooser() {
        if (!agentChooserAllowed || activeAgentChooser) return
        const dialog = agentChooserComponent.createObject(pane, {targetNotifications: notifications})
        if (!dialog) return
        activeAgentChooser = dialog
        dialog.open()
    }
    function acceptAgentChooser(dialog, url) {
        if (!dialog || dialog !== activeAgentChooser || !agentChooserAllowed || dialog.targetNotifications !== notifications) return
        const target = dialog.targetNotifications
        closeAgentChooser()
        if (!target.chooseAgentFeed(url)) routeError = Language.text("Ajan dosyası okunamıyor")
    }
    Component {
        id: agentChooserComponent
        FileDialog {
            id: dialog
            objectName: "agentStatusFilePicker"
            title: Language.text("Yerel ajan durum dosyası seç")
            fileMode: FileDialog.OpenFile
            nameFilters: ["JSON (*.json)"]
            required property var targetNotifications
            onAccepted: pane.acceptAgentChooser(dialog, selectedFile)
            onRejected: if (pane.activeAgentChooser === dialog) pane.closeAgentChooser()
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: pane.agentChooserAllowed
        PanelButton {
            objectName: "agentFeedChoose"
            enabled: !pane.activeAgentChooser
            symbol: "folder"
            iconOnly: true
            text: Language.text("Yerel ajan durum dosyası seç")
            Layout.preferredWidth: 30
            Layout.preferredHeight: 28
            onClicked: pane.openAgentChooser()
        }
        Text {
            objectName: "agentFeedStatus"
            Layout.fillWidth: true
            color: pane.panel.muted
            font.pixelSize: Look.captionSize
            elide: Text.ElideRight
            text: ({ ready: Language.text("Ajan durumları güncel"), stale: Language.text("Ajan durumları eskimiş"),
                invalid: Language.text("Ajan dosyası geçersiz"), unavailable: Language.text("Ajan dosyası okunamıyor") })[pane.notifications?.agentFeedStatus]
                ?? Language.text("Yerel ajan durum kaynağı kapalı")
        }
        PanelButton {
            objectName: "agentFeedRemove"
            visible: pane.notifications?.agentFeedEnabled === true
            symbol: "close"
            iconOnly: true
            text: Language.text("Ajan kaynağını kaldır")
            Layout.preferredWidth: 30
            Layout.preferredHeight: 28
            onClicked: pane.notifications.removeAgentFeed()
        }
    }

    function selectHistory(show) {
        panel.sessionHistory = show
        routeError = ""
        rows.positionViewAtBeginning()
    }

    function openRow(row) {
        if (row.agentFeed) return
        const opened = row.desktop ? panel.openDesktopNotice(row) : notifications && (showingHistory
            ? notifications.openHistory(row.id)
            : notifications.openSession(row.source, row.session ?? "", row.cwd ?? ""))
        if (opened)
            panel.mode = ""
        else
            routeError = row.desktop ? Language.text("Bildirim açılamadı.") : Language.text("Oturum açılamadı.")
    }

    RowLayout {
        id: sessionToolbar
        visible: !pane.drilling && !pane.cloneHistory
        Layout.fillWidth: true
        spacing: 5

        PanelButton {
            objectName: "sessionsTab"
            parent: pane.cloneHistory ? historyFooter : sessionToolbar
            iconOnly: pane.cloneHistory
            text: Language.text("Oturumlar")
            symbol: "terminal"
            accent: pane.panel.accent
            selected: !pane.showingHistory
            Layout.fillWidth: !pane.cloneHistory
            Layout.preferredWidth: pane.cloneHistory ? 25 : implicitWidth
            Layout.preferredHeight: pane.cloneHistory ? 24 : 30
            onClicked: pane.selectHistory(false)
        }
        PanelButton {
            objectName: "notificationHistoryTab"
            text: Language.text("Bildirim geçmişi")
            symbol: "history"
            accent: pane.panel.accent
            selected: pane.showingHistory
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            onClicked: pane.selectHistory(true)
        }
        PanelButton {
            objectName: "sessionsUsageButton"
            parent: pane.cloneHistory ? historyFooter : sessionToolbar
            text: Language.text("Model kullanımı")
            symbol: "tokens"
            iconOnly: true
            accent: pane.panel.accent
            Layout.preferredWidth: pane.cloneHistory ? 25 : 30
            Layout.preferredHeight: pane.cloneHistory ? 24 : 30
            onClicked: pane.panel.toggle("tokens", true)
        }
    }

    RowLayout {
        objectName: "noticeGroupHeader"
        visible: pane.drilling
        Layout.fillWidth: true
        spacing: Look.gap
        PanelButton {
            id: groupBack
            objectName: "noticeGroupBack"
            text: Language.text("Geri")
            Accessible.name: Language.text("Bildirim geçmişine dön")
            symbol: "back"
            Layout.preferredWidth: implicitWidth
            Layout.preferredHeight: 32
            onClicked: pane.closeGroup()
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                objectName: "noticeGroupTitle"
                Layout.fillWidth: true
                text: pane.drillRows[0]?.source ?? ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: pane.panel.ink
                font { family: pane.panel.typeface; pixelSize: Look.type(14); weight: Font.DemiBold }
                Accessible.name: text
            }
            Text {
                objectName: "noticeGroupCount"
                Layout.fillWidth: true
                text: pane.drillRows.length + Language.text(" bildirim")
                color: Look.quiet
                font { family: pane.panel.typeface; pixelSize: Look.captionSize }
            }
        }
    }

    SegmentRow {
        objectName: "agentSessionStateFilter"
        visible: !pane.showingHistory && !pane.agentPrivate && pane.hasAgentRows
        Layout.fillWidth: true
        Layout.preferredHeight: Look.controlHeight
        options: [{value:"all",name:"agentState-all",label:Language.text("Tümü")},
            {value:"active",name:"agentState-active",label:Language.text("Aktif")},
            {value:"attention",name:"agentState-attention",label:Language.text("Dikkat")},
            {value:"finished",name:"agentState-finished",label:Language.text("Biten") }]
        chosen: pane.sessionState
        onPicked: value => { pane.sessionState = value; rows.positionViewAtBeginning() }
    }
    RowLayout {
        visible: !pane.showingHistory && !pane.agentPrivate && pane.hasAgentRows && (pane.hasProviderObservation || pane.hasWorkspaceObservation)
        Layout.fillWidth: true
        PanelComboBox {
            objectName: "agentProviderFilter"
            visible: pane.hasProviderObservation
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            model: pane.providerChoices.map(item => item.label)
            currentIndex: Math.max(0, pane.providerChoices.findIndex(item => item.key === pane.sessionProvider))
            Accessible.name: Language.text("Ajan sağlayıcısı")
            onActivated: index => { pane.sessionProvider = pane.providerChoices[index].key; rows.positionViewAtBeginning() }
        }
        PanelComboBox {
            objectName: "agentWorkspaceFilter"
            visible: pane.hasWorkspaceObservation
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            model: pane.workspaceChoices.map(item => item.label)
            currentIndex: Math.max(0, pane.workspaceChoices.findIndex(item => item.key === pane.sessionWorkspace))
            Accessible.name: Language.text("Ajan çalışma alanı")
            onActivated: index => { pane.sessionWorkspace = pane.workspaceChoices[index].key; rows.positionViewAtBeginning() }
        }
    }

    RowLayout {
        visible: pane.showingHistory && !pane.drilling && !pane.panel.presentationMode && pane.showHistoryFilters
        Layout.fillWidth: true
        spacing: Look.gap
        PanelTextField {
            id: search
            objectName: "notificationSearch"
            Layout.fillWidth: true
            Layout.preferredHeight: Look.controlHeight
            maximumLength: 96
            placeholderText: Language.text("Bildirimlerde ara")
            Accessible.name: placeholderText
            onTextChanged: { pane.openedGroup = ""; rows.positionViewAtBeginning() }
            Keys.onEscapePressed: event => { if (text !== "") { clear(); event.accepted = true } else event.accepted = false }
        }
        PanelButton {
            visible: pane.filtering
            Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
            text: Language.text("Filtreyi temizle"); iconOnly: true; symbol: "close"
            onClicked: { pane.resetFilter(); search.forceActiveFocus() }
        }
    }
    SegmentRow {
        visible: pane.showingHistory && !pane.drilling && !pane.panel.presentationMode && pane.showHistoryFilters
        Layout.fillWidth: true
        Layout.preferredHeight: Look.controlHeight
        options: [{value:"all",name:"noticeFilter-all",label:Language.text("Tümü")},
            {value:"desktop",name:"noticeFilter-desktop",label:Language.text("Uygulamalar")},
            {value:"ai",name:"noticeFilter-ai",label:"AI"},
            {value:"approval",name:"noticeFilter-approval",label:Language.text("Onay")},
            {value:"recent",name:"noticeFilter-recent",label:Language.text("Yeni")}]
            .concat(pane.panel.snoozeBlocked === false ? [{value:"unread",name:"noticeFilter-unread",label:Language.text("Okunmadı") + (pane.unreadReplies.length ? " " + pane.unreadReplies.length : "")}] : [])
        chosen: pane.category
        onPicked: value => { pane.category = value; pane.openedGroup = ""; rows.positionViewAtBeginning() }
    }

    RowLayout {
        visible: pane.showingHistory && !pane.drilling && pane.panel.snoozeBlocked === false && pane.category === "unread" && pane.showHistoryFilters
        Layout.fillWidth: true
        spacing: Look.gap
        Text {
            Layout.fillWidth: true
            text: Language.text("Yerel AI okunmadı · oturumluk")
            color: Look.quiet
            elide: Text.ElideRight
            font { family: pane.panel.typeface; pixelSize: Look.captionSize }
        }
        PanelButton {
            objectName: "noticeMarkMatchingRead"
            text: Language.text("%1 yanıtı okundu işaretle").arg(pane.matchingUnread.length)
            tipText: Language.text("Aramayla eşleşen tüm açık AI yanıtları; kapalı gruplar dahil.")
            enabled: pane.matchingUnread.length > 0
            Layout.preferredHeight: 26
            fontSize: 11
            symbol: "check"
            onClicked: pane.panel.markHistoryRead(pane.matchingUnread)
        }
    }

    PanelButton {
        objectName: "windowsNotices"
        Layout.fillWidth: true
        Layout.preferredHeight: 28
        visible: pane.showingHistory && !pane.drilling && pane.panel.nativeHub?.canListen === true && pane.showHistoryFilters
        enabled: !pane.panel.nativeHub?.requesting
        selected: pane.panel.nativeHub?.listening === true
        text: selected ? Language.text("Windows bildirimlerini kapat") : Language.text("Windows bildirimlerini göster")
        symbol: "bell"
        onClicked: pane.panel.nativeHub.toggleListening()
    }
    Text {
        Layout.fillWidth: true
        visible: pane.panel.nativeShell && text !== ""
        text: pane.panel.statusText ?? ""
        color: pane.panel.muted
        wrapMode: Text.WordWrap
        font.pixelSize: Look.bodySize
    }
    Text {
        objectName: "cloneNoticeLocalOnly"
        Layout.fillWidth: true
        visible: pane.cloneHistory && pane.panel.localOnlyHistory
        text: Language.text("Yalnızca Prisma bildirimleri · Sistem bildirimleri desteklenmiyor")
        color: Look.quiet
        font.pixelSize: Look.captionSize
        wrapMode: Text.WordWrap
    }
    ListView {
        id: rows
        objectName: pane.showingHistory ? "notificationHistoryList" : "promptSessionsList"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 5
        model: pane.showingHistory ? pane.grouped : pane.sessions
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        delegate: Button {
            id: row
            required property var modelData
            readonly property bool desktop: modelData.desktop === true
            readonly property bool actionable: !modelData.agentFeed && (!desktop || modelData.actionable === true)
            readonly property var brand: { const found = desktop ? { icon: "bell", color: Look.quiet } : pane.panel.providerBrand(modelData.source)
                return { icon: found.icon, color: Qt.color(found.color) } }
            readonly property string project: modelData.project || modelData.model || Language.text("Oturum")
            readonly property string providerLabel: modelData.agentProvider === "other" ? Language.text("Diğer") : AgentObservation.providerName(modelData.agentProvider)
            readonly property string observation: modelData.agentFeed ? [modelData.agentTask, providerLabel, modelData.agentWorkspaceLabel].filter(Boolean).join(" · ") : ""
            readonly property string observedElapsed: modelData.agentFeed ? AgentObservation.elapsed(modelData) : ""
            readonly property string identity: modelData.agentFeed ? "" : (modelData.session ?? "").slice(-8)
            readonly property bool approval: pane.showingHistory ? modelData.approval === true : ["approval", "question"].includes(modelData.phase)
            readonly property string status: desktop ? (modelData.body || "") : pane.showingHistory
                ? (approval ? Language.text("Onay istendi") : Language.text("Yanıt tamamlandı"))
                : pane.panel.promptStatus(modelData)
            readonly property var deferred: pane.showingHistory ? NotificationFilters.snoozedEntry(modelData, pane.snoozes) : null
            readonly property string deferredLabel: deferred ? Language.text("%1 dk sonra görünür").arg(Math.max(1,
                Math.ceil((deferred.expiresAt - pane.panel.clock.getTime()) / 60000))) : ""
            readonly property bool unread: pane.showingHistory && pane.unreadReplies.some(entry => NotificationFilters.sameNotice(modelData,entry))
            readonly property bool completion: pane.showingHistory && pane.panel.snoozeBlocked === false && NotificationFilters.completionEligible(modelData)
            readonly property string progress: !pane.showingHistory && modelData.planTotal > 0
                ? modelData.planDone + "/" + modelData.planTotal + Language.text(" plan adımı") : ""
            readonly property date eventTime: new Date(modelData.at ?? 0)
            objectName: pane.showingHistory ? "notificationHistoryRow" : "promptSessionRow"
            width: Math.max(0, ListView.view.width - 7)
            height: observation ? 77 : modelData.expandedGroup ? 76 : pane.cloneHistory ? 46 : 58
            padding: pane.cloneHistory ? 6 : 10
            hoverEnabled: true
            focusPolicy: actionable ? Qt.StrongFocus : Qt.NoFocus
            Accessible.name: [modelData.source, desktop ? modelData.summary : project, status, identity, observation, observedElapsed ? Language.text("Son ölçülen süre") + " " + observedElapsed : ""].filter(Boolean).join(" · ")
            onClicked: if (actionable) pane.openRow(modelData)
            HoverHandler { cursorShape: row.actionable ? Qt.PointingHandCursor : Qt.ArrowCursor }
            ToolTip {
                id: detailsTip
                visible: row.hovered && !groupButton.hovered && text.length > 0
                delay: 550
                text: row.desktop ? [row.modelData.summary, row.status].filter(Boolean).join("\n") : row.modelData.agentFeed ? row.observation : (row.modelData.cwd ?? "")
                contentItem: Text { text: detailsTip.text; textFormat: Text.PlainText; color: pane.panel.ink; wrapMode: Text.Wrap }
                background: Rectangle { color: Look.ground; radius: Look.corner(7); border.color: Look.quiet }
                width: Math.min(implicitWidth, 320)
            }

            background: PanelCard {
                radius: Look.corner(pane.cloneHistory ? 13 : 17)
                accent: row.desktop ? pane.panel.glowTone : row.brand.color
                lit: row.approval
                hovered: row.actionable && row.hovered
                pressed: row.actionable && row.down
                focused: row.activeFocus
            }
            contentItem: RowLayout {
                spacing: Look.gap
                Rectangle {
                    Layout.preferredWidth: pane.cloneHistory ? 28 : 38
                    Layout.preferredHeight: Layout.preferredWidth
                    radius: Look.controlRadius
                    readonly property color hue: row.desktop ? Tones.media("", "", row.modelData.source) : row.brand.color
                    color: appIcon.status === Image.Ready ? Look.raised : Qt.rgba(hue.r * 0.3 + 0.05, hue.g * 0.3 + 0.05, hue.b * 0.3 + 0.05, 1)
                    SymbolIcon {
                        anchors.centerIn: parent
                        width: 19
                        height: 19
                        visible: appIcon.status !== Image.Ready
                        name: row.brand.icon
                        ink: Qt.lighter(parent.hue, 1.25)
                    }
                    Image {
                        id: appIcon
                        anchors.centerIn: parent; width: pane.cloneHistory ? 22 : 26; height: width; sourceSize: Qt.size(78, 78)
                        readonly property string found: row.desktop ? desktop.appIcon?.(row.modelData.source) || row.modelData.icon || "" : ""
                        source: found ? "image://desktop-icons/app/" + found : ""
                    }
                    Rectangle {
                        objectName: "noticeUnread"
                        visible: row.unread || row.desktop && pane.seenBefore >= 0 && (row.modelData.at ?? 0) > pane.seenBefore
                        Accessible.name: Language.text(row.unread ? "Yerel okunmamış AI yanıtı" : "Son ziyaretten sonra yeni")
                        anchors { right: parent.right; top: parent.top; margins: -3 }
                        width: 10; height: 10; radius: 5
                        color: "#ffffff"
                        border { width: 2; color: Look.card }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: pane.cloneHistory ? 1 : 3
                    Text {
                        Layout.fillWidth: true
                        text: [row.desktop && appIcon.status === Image.Ready ? "" : row.modelData.source, row.desktop ? row.modelData.summary : row.project].filter(Boolean).join(" · ")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: pane.panel.ink
                        font { family: pane.panel.typeface; pixelSize: Look.type(pane.cloneHistory ? 12 : 13); weight: Font.DemiBold }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: [row.status, row.deferredLabel || row.progress, row.identity, row.modelData.agentFeed ? Language.text("Yalnızca durum") : ""].filter(Boolean).join(" · ")
                        wrapMode: row.modelData.expandedGroup ? Text.Wrap : Text.NoWrap
                        maximumLineCount: row.modelData.expandedGroup ? 2 : 1
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: row.approval ? "#f2c583" : pane.panel.muted
                        font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                    }
                    Text {
                        objectName: "agentObservationDetail"
                        Layout.fillWidth: true
                        visible: row.observation !== ""
                        text: row.observation
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: pane.panel.muted
                        font { family: pane.panel.typeface; pixelSize: Look.captionSize }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: false
                    spacing: 3
                    Text {
                        objectName: row.modelData.agentFeed ? "agentObservedElapsed" : ""
                        Layout.alignment: Qt.AlignRight
                        text: pane.showingHistory ? pane.panel.agoText(row.modelData.at ?? 0)
                            : pane.panel.promptElapsed(row.modelData)
                        color: pane.panel.muted
                        font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                    }
                    Text {
                        objectName: "agentObservedFreshness"
                        Layout.alignment: Qt.AlignRight
                        visible: row.modelData.agentFeed === true && (row.modelData.updated ?? 0) > 0
                        text: visible ? Language.text("Sinyal: %1").arg(pane.panel.agoText(row.modelData.updated)) : ""
                        textFormat: Text.PlainText
                        color: pane.panel.muted
                        font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                    }
                    RowLayout {
                        Layout.alignment: Qt.AlignRight
                        visible: row.completion || row.unread || (row.modelData.more ?? 0) > 0
                        spacing: 2
                        PanelButton {
                            objectName: row.unread ? "noticeMarkRead" : ""
                            visible: row.unread
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: pane.cloneHistory ? 18 : 23
                            iconOnly: true
                            symbol: "check"
                            text: Language.text("Okundu işaretle")
                            Accessible.name: text
                            tipText: Language.text("Yalnızca Prisma'da bu AI yanıtını okundu işaretle.")
                            onClicked: pane.panel.markHistoryRead([row.modelData])
                        }
                        PanelButton {
                            objectName: row.completion ? "noticeSnooze" : ""
                            visible: row.completion
                            enabled: !!row.deferred || pane.snoozedCount < NotificationFilters.maxSnoozes
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: pane.cloneHistory ? 18 : 23
                            iconOnly: true
                            symbol: row.deferred ? "back" : "timer"
                            text: Language.text(row.deferred ? "Şimdi göster" : "10 dk ertele")
                            Accessible.name: text
                            tipText: Language.text(row.deferred ? "Şimdi göster" : "Yalnız Prisma geçmişinden 10 dk ertele")
                            onClicked: pane.panel.changeHistorySnooze(row.modelData, !!row.deferred)
                        }
                        PanelButton {
                            id: groupButton
                            objectName: "noticeGroup"
                            visible: (row.modelData.more ?? 0) > 0
                            Layout.preferredWidth: Math.max(28, implicitWidth - 10)
                            Layout.preferredHeight: pane.cloneHistory ? 18 : 23
                            ground: Look.chip
                            fontSize: 11
                            text: "+" + (row.modelData.more ?? 0)
                            tipEnabled: false
                            Accessible.name: Language.text("Grubu aç") + " · " + row.modelData.source + " · " + (row.modelData.more ?? 0)
                            onClicked: pane.openGroup(row.modelData.group)
                        }
                    }
                }
            }
        }

        EmptyState {
            objectName: pane.showingHistory ? "notificationHistoryEmpty" : ""
            anchors.centerIn: parent
            visible: rows.count === 0
            symbol: pane.showingHistory ? "history" : "terminal"
            readonly property bool deferredOnly: pane.showingHistory && !pane.filtering && pane.snoozedCount > 0
            title: pane.showingHistory ? pane.category === "snoozed" && !pane.snoozedCount ? Language.text("Ertelenen yanıt yok.")
                : pane.filtering ? Language.text("Eşleşen bildirim yok.") : deferredOnly ? Language.text("Şimdilik görünür bildirim yok.")
                : Language.text("Henüz bildirim yok.") : pane.sessionState !== "all" || pane.sessionProvider !== "all" || pane.sessionWorkspace !== "all" ? Language.text("Eşleşen oturum yok.") : Language.text("Etkin veya yeni biten oturum yok.")
            hint: deferredOnly ? Language.text("Ertelenen yanıtları aşağıdan açabilirsin.")
                : pane.showingHistory ? "" : Language.text("Claude, Codex veya Gemini çalışmaya başlayınca burada görünür.")
        }
    }

    RowLayout {
        id: historyFooter
        visible: pane.showingHistory && !pane.drilling && (pane.cloneHistory || pane.history.length > 0 || pane.category === "snoozed")
        Layout.alignment: Qt.AlignHCenter
        Layout.fillWidth: pane.cloneHistory
        spacing: pane.cloneHistory ? 4 : Look.inset
        Text { Layout.fillWidth: pane.cloneHistory; Layout.minimumWidth: 0; elide: Text.ElideRight; text: (pane.filtering || pane.snoozedCount ? pane.filteredHistory.length + "/" : "") + pane.history.length + Language.text(" bildirim"); color: Look.quiet; font { family: pane.panel.typeface; pixelSize: Look.captionSize; weight: Font.Medium } }
        PanelButton {
            objectName: "cloneNoticeFilters"
            visible: pane.cloneHistory
            Layout.preferredWidth: 25; Layout.preferredHeight: 24
            iconOnly: true; symbol: "search"; text: Language.text("Bildirimlerde ara")
            selected: pane.panel.cloneHistoryFiltersShown || pane.filtering
            onClicked: {
                pane.panel.cloneHistoryFiltersShown = !pane.panel.cloneHistoryFiltersShown
                if (pane.panel.cloneHistoryFiltersShown) search.forceActiveFocus()
            }
        }
        PanelButton {
            objectName: "notificationSnoozedTab"
            visible: pane.panel.snoozeBlocked === false && (pane.snoozedCount > 0 || pane.category === "snoozed")
            Layout.preferredHeight: pane.cloneHistory ? 24 : 26; selected: pane.category === "snoozed"; fontSize: 11
            iconOnly: pane.cloneHistory; symbol: pane.cloneHistory ? "timer" : ""
            text: Language.text("Ertelenen %1").arg(pane.snoozedCount)
            onClicked: { pane.category = pane.category === "snoozed" ? "all" : "snoozed"; pane.openedGroup = ""; rows.positionViewAtBeginning() }
        }
        PanelButton { visible: !pane.cloneHistory || pane.history.length > 0; Layout.preferredHeight: pane.cloneHistory ? 24 : 26; quiet: true; fontSize: 11; text: Language.text("Tüm geçmişi temizle"); onClicked: { pane.panel.clearedHistoryAt = Date.now(); pane.panel.nativeHub?.clear() } }
    }
    Text {
        visible: text !== ""
        Layout.fillWidth: true
        text: pane.routeError
        textFormat: Text.PlainText
        color: "#f4beb0"
        font { family: pane.panel.typeface; pixelSize: Look.captionSize }
    }
}
