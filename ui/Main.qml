import QtQuick
import "."
import "Language.js" as Language
import "IslandAttention.js" as IslandAttention
import "ProfilePalette.js" as ProfilePalette
import "AgentObservation.js" as AgentObservation
import "NoticePrivacy.js" as NoticePrivacy
import "NotificationFilters.js" as NotificationFilters
import "EmojiFavorites.js" as EmojiFavorites
import "PerformancePolicy.js" as PerformancePolicy
import "PreferenceData.js" as PreferenceData
import "WorkspaceRules.js" as WorkspaceRules
import "Tones.js" as Tones
import "Themes.js" as Themes
import "LayoutProfiles.js" as Layouts
import "AppearanceIntent.js" as AppearanceIntent
import "DockOutputProfiles.js" as DockOutputProfiles
import "DesktopOrganizer.js" as Organizer
import "ThemePacks.js" as ThemePacks
import "WidgetPacks.js" as WidgetPacks
import "OverviewCards.js" as OverviewCards
import QtCore
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

Window {
    id: shell
    visible: false
    title: "Prisma"
    readonly property var nativeHub: typeof prizmaNative === "undefined" ? null : prizmaNative
    readonly property bool nativeShell: desktop.nativeShell === true
    readonly property bool islandOnly: desktop.islandOnly === true
    width: Screen.width
    height: Math.min(700, Screen.height - 25)
    color: "transparent"
    flags: Qt.Tool | Qt.FramelessWindowHint

    // Set on the rails of other displays: the first rail, which owns the timer and one-off decisions.
    property var primary: null
    readonly property bool mirror: primary !== null
    readonly property var sharedKeys: ["language", "supportReminders", "autoCool", "reducedMotion", "lowEffects", "gameLightEffects", "dockOnAllOutputs", "slimWhenMaximized",
        "softwareRendering", "rememberTab", "clearedHistoryAt", "notchMode", "notchOnAllOutputs", "coverGlow", "dockGrouping", "dockMagnify", "dockStatus", "dockSize", "dockOutputProfileStore", "dockHiddenParts", "dockAddedParts", "lyricsShown", "lyricsInIsland", "dockLimitSource", "dockBadges", "systemWarnings", "dockAutoHide", "dockAlwaysHide", "dockMinimize", "recordSound", "recordMicrophone", "recordOutput", "momentMode", "momentSeconds", "dockFolders", "custom", "layoutProfile",
        "reserveTop", "focusQuietEnabled", "completionPopups", "completionQuietHours", "focusApprovals", "focusCompletions", "focusBuildFailures",
        "focusObsStatus", "favoriteEmojiStore", "suggestOnSecondMonitor", "monitorSuggestionProfile", "adaptOnDisconnect", "dockProjectPins",
        "suggestContextBattery", "suggestContextFocus", "suggestContextGame", "suggestContextLate",
        "activeProfile", "glassPreferences", "widgetRevision", "organizerStore", "organizerLayout", "organizerTodaySide", "organizerTodayCards", "organizerTodayOrder", "organizerTodayDensity", "savedThemes", "themePackStore", "widgetPackStore", "overviewHiddenCardStore", "lookBefore", "chosenProject", "tourSeen", "dockIconStyle", "tabIconStyle", "iconChoices", "appIconPack", "openMusic", "coverBackdrop", "quickHidden", "quickHiddenPrograms"]
    readonly property var followedKeys: ["watchStarted", "watchElapsed", "timerMinutes", "pausedSeconds", "timerDeadline", "timerFinishedUntil",
        "focusProjectName", "focusSessionStarted"]
    property var links: []
    function follow(source, target, key) {
        const copy = () => { if (target[key] !== source[key]) target[key] = source[key] }
        const signal = source[key + "Changed"]
        copy()
        signal.connect(copy)
        links.push(() => signal.disconnect(copy))
    }
    function joinPrimary() {
        for (const key of sharedKeys) {
            follow(primary, shell, key)
            follow(shell, primary, key)
        }
        for (const key of followedKeys)
            follow(primary, shell, key)
    }
    Component.onDestruction: links.forEach(unlink => { try { unlink() } catch (gone) {} })

    Settings {
        id: preferences
        category: "notch"
        property bool reducedMotion: false
        property bool slimWhenMaximized: false
        property bool reserveTop: false
        property bool notchMode: true
        property bool notchOnAllOutputs: true
        property bool coverGlow: true
        property bool dockGrouping: true
        property bool dockMagnify: true
        property bool dockStatus: true
        property int dockSize: 80
        property string dockHiddenParts: ""
        property string dockAddedParts: ""
        property bool lyricsShown: true
        property bool lyricsInIsland: false
        property var recentEmoji: []
        property string favoriteEmojiStore: "[]"
        property string dockLimitSource: ""
        property bool dockBadges: true
        property bool systemWarnings: true
        property bool autoCool: false
        property string coolFrom: ""
        property bool dockAutoHide: false
        property bool dockAlwaysHide: false
        property bool recordSound: true
        property bool recordMicrophone: false
        property string recordOutput: ""
        property string momentMode: PerformancePolicy.defaultReplayMode()
        property int momentSeconds: 30
        property var dockFolders: []
        property string custom: "{}"
        property string layoutProfile: Layouts.fallback
        property bool dockMinimize: true
        property bool softwareRendering: false
        property bool lowEffects: false
        property bool gameLightEffects: true
        property bool dockOnAllOutputs: false
        property bool rememberTab: false
        property var presentationWidgets: ["battery"]
        property bool suggestOnSecondMonitor: false
        property string monitorSuggestionProfile: ""
        property bool adaptOnDisconnect: false
        property bool suggestContextBattery: false
        property bool suggestContextFocus: false
        property bool suggestContextGame: false
        property bool suggestContextLate: false
        property bool focusQuietEnabled: false
        property bool completionPopups: false
        property string completionQuietHours: ""
        property bool focusApprovals: true
        property bool focusCompletions: false
        property bool focusBuildFailures: false
        property bool focusObsStatus: false
        property string language: "tr"
        property string lastTab: "activity"
        property string savedThemes: "[]"
        property string themePackStore: "[]"
        property string widgetPackStore: "[]"
        property string overviewHiddenCardStore: "[]"
        property double clearedHistoryAt: 0
        property string chosenProject: ""
        property bool tourSeen: false
        property bool supportReminders: true
        property bool themesSettled: false
        property double supportShownAt: 0
        property string dockIconStyle: "tile"
        property string tabIconStyle: "line"
        property var iconChoices: ({})
        property string appIconPack: ""
        property bool openMusic: false
        property bool coverBackdrop: true
        property string quickHidden: ""
        property var quickHiddenPrograms: []
        property double noticesSeenAt: 0
    }
    Settings {
        id: dockPreferences
        category: "dock"
        property var projectPins: ({})
    }
    // Machine-local references: Backup::travels intentionally excludes runtime/.
    Settings {
        id: organizerPreferences
        category: "runtime/organizer"
        property string groups: ""
        property string boardLayout: ""
        property string todaySide: "off"
        property string todayCards: ""
        property string todayOrder: ""
        property string todayDensity: ""
    }
    property alias organizerStore: organizerPreferences.groups
    property alias organizerLayout: organizerPreferences.boardLayout
    property alias organizerTodaySide: organizerPreferences.todaySide
    property alias organizerTodayCards: organizerPreferences.todayCards
    property alias organizerTodayOrder: organizerPreferences.todayOrder
    property alias organizerTodayDensity: organizerPreferences.todayDensity
    readonly property bool organizerAvailable: !!tools && !safeMode && !presentationMode
        && tools.clipboardPrivate === false && tools.presentationMode === false
    readonly property bool organizerPreviewOnly: false
    readonly property bool todayPlacementAvailable: organizerAvailable && !organizerPreviewOnly && !mirror
        && AppearanceIntent.validTodaySide(organizerTodaySide)
    onTodayPlacementAvailableChanged: if (!todayPlacementAvailable && appearanceIntentPlan?.kind === "today") {
        appearanceIntentPlan = null
        if (mode === "appearanceIntent") mode = ""
    }
    readonly property var organizerFolderListing: !mirror && typeof prizmaOrganizerFolderListing !== "undefined"
        ? prizmaOrganizerFolderListing : null
    Binding {
        target: shell.organizerFolderListing
        property: "blocked"
        when: !!shell.organizerFolderListing && !shell.mirror
        value: !shell.organizerAvailable
        restoreMode: Binding.RestoreNone
    }
    readonly property bool miniExplorerAvailable: organizerAvailable && !!organizerFolderListing && !organizerPreviewOnly
    onMiniExplorerAvailableChanged: if (!miniExplorerAvailable && mode === "miniExplorer") mode = ""
    function organizerCatalog() {
        if (!organizerAvailable) return []
        return Array.from(desktop.favorites?.() ?? []).concat(typeof desktop.allApps === "function" ? Array.from(desktop.allApps()) : [])
    }
    function openOrganizerReference(groupId, kind, ref) {
        if (!organizerAvailable) return false
        // Resolve against the current local store, not a potentially stale UI delegate.
        const group = Organizer.parse(organizerStore)?.groups.find(row => row.id === groupId)
        const item = group?.items.find(row => row.kind === kind && row.ref === ref)
        if (!item) return false
        if (item.kind === "app") {
            const app = Organizer.resolveApp(item, organizerCatalog())
            if (!app || !desktop.launch(app.id)) return false
            if (mode === "organizer") mode = ""
            statusText = ""
            return true
        }
        return !!tools.openLocalFile(item.ref)
    }
    Component { id: organizerBoardComponent; DesktopOrganizerBoard { panel: shell } }
    property var organizerBoard: null
    function openOrganizerBoard() {
        if (!organizerAvailable) return false
        if (mirror) {
            const shown = primary.openOrganizerBoard()
            if (shown && mode === "organizer") mode = ""
            return shown
        }
        if (!organizerBoard) organizerBoard = organizerBoardComponent.createObject(shell)
        if (!organizerBoard) return false
        organizerBoard.show()
        organizerBoard.raise()
        organizerBoard.requestActivate()
        if (mode === "organizer") mode = ""
        return true
    }
    // One session-only watcher, owned by the primary rail. Its folder is held
    // in the backend, never stored in settings or copied to mirrored rails.
    readonly property var fileSuggestions: !mirror && typeof prizmaFileSuggestions !== "undefined" ? prizmaFileSuggestions : null
    readonly property bool fileSuggestionsBlocked: !fileSuggestions || safeMode || presentationMode
        || tools?.clipboardPrivate !== false || tools?.presentationMode !== false
    property string fileSuggestionGroupId: ""
    property bool fileAutoMode: false
    property var fileAutoReview: null
    property bool fileAutoApplying: false
    property string fileAutoStatus: ""
    readonly property var fileAutoItems: !fileSuggestionsBlocked ? fileAutoReview?.added ?? [] : []
    onOrganizerStoreChanged: {
        // A user edit may have added/removed/re-created an identical reference.
        // Exact-store undo is no longer safe; stop rather than overwrite it.
        if (fileAutoReview && !fileAutoApplying && organizerStore !== fileAutoReview.expected) {
            stopFileSuggestions()
            fileAutoReview = null
            fileAutoStatus = "changed"
        }
    }
    Timer {
        id: automaticFileBatch
        interval: 0
        repeat: false
        onTriggered: shell.applyAutomaticFileBatch()
    }
    property string externalFileRuleSuffix: ""
    readonly property bool fileRuleReviewAllowed: externalReviewContextAllowed && !fileSuggestionsBlocked && fileSuggestionGroups.length > 0
    onFileRuleReviewAllowedChanged: if (!fileRuleReviewAllowed) cancelExternalFileRuleReview()
    function cancelExternalFileRuleReview() {
        if (!externalFileRuleSuffix) return
        externalFileRuleSuffix = ""
        if (mode === "fileSuggestions") mode = ""
    }
    function beginExternalFileRuleReview(extension) {
        if (!fileRuleReviewAllowed || mode !== "" || externalFileRuleSuffix || fileAutoReview || fileSuggestions.active === true
            || typeof extension !== "string" || !/^[a-z0-9]{1,12}$/.test(extension)
            || fileSuggestionExtensions(extension).length !== 1) return false
        externalFileRuleSuffix = extension
        mode = "fileSuggestions"
        if (!fileRuleReviewAllowed || popover.displayMode !== "fileSuggestions") {
            cancelExternalFileRuleReview()
            return false
        }
        return true
    }
    Timer {
        interval: 60000
        running: shell.externalFileRuleSuffix !== ""
        onTriggered: shell.cancelExternalFileRuleReview()
    }
    readonly property var fileSuggestionGroups: fileSuggestionsBlocked ? []
        : (Organizer.parse(organizerStore)?.groups ?? []).map(group => ({id: group.id, name: group.name}))
    readonly property var fileSuggestionGroup: fileSuggestionGroups.find(group => group.id === fileSuggestionGroupId) ?? null
    readonly property var fileSuggestionRows: !fileSuggestionsBlocked && fileSuggestions?.active === true && fileSuggestionGroup
        ? Array.from(fileSuggestions.suggestions ?? []).filter(row => row.ruleId === fileSuggestionGroupId) : []
    // Native C++ also subscribes to privacy changes so the watcher is stopped
    // even when no pane is loaded. The binding covers QML/test boundary guards.
    Binding {
        target: shell.fileSuggestions
        property: "presentationMode"
        when: !!shell.fileSuggestions && !shell.mirror
        value: shell.fileSuggestionsBlocked
        restoreMode: Binding.RestoreNone
    }
    onFileSuggestionsBlockedChanged: if (fileSuggestionsBlocked) {
        automaticFileBatch.stop()
        fileAutoMode = false
        fileAutoReview = null
        fileAutoStatus = ""
        fileSuggestionGroupId = ""
        if (mode === "fileSuggestions") mode = ""
    }
    onFileSuggestionGroupsChanged: {
        if (fileSuggestionGroupId && !fileSuggestionGroups.some(group => group.id === fileSuggestionGroupId))
            stopFileSuggestions()
    }
    Connections {
        target: shell.fileSuggestions
        ignoreUnknownSignals: true
        function onChanged() {
            if (shell.fileSuggestions?.active !== true) {
                shell.fileSuggestionGroupId = ""
                shell.fileAutoMode = false
                automaticFileBatch.stop()
                if (shell.fileAutoReview && !shell.fileAutoReview.added.length) shell.fileAutoReview = null
            } else if (shell.fileAutoMode && !shell.fileAutoApplying && !shell.fileSuggestionsBlocked)
                automaticFileBatch.restart()
        }
    }
    function fileSuggestionExtensions(text) {
        const parts = String(text ?? "").trim().split(/[\s,]+/).filter(Boolean).map(value => value.replace(/^\./, "").toLowerCase())
        if (!parts.length || parts.length > 16 || parts.some(value => !/^[a-z0-9]{1,12}$/.test(value)
            || !Organizer.localReference("file", "file:///fixture/item." + value))) return []
        return Array.from(new Set(parts))
    }
    function startFileSuggestions(folder, id, extensions, automatic = false, confirmed = false) {
        if (fileSuggestionsBlocked || mode !== "fileSuggestions" || fileSuggestions.active === true || fileAutoReview
            || !Organizer.localReference("folder", String(folder))
            || automatic && (confirmed !== true || externalFileRuleSuffix)) return false
        const group = fileSuggestionGroups.find(entry => entry.id === id)
        const valid = fileSuggestionExtensions(extensions)
        if (!group || !valid.length || externalFileRuleSuffix && (!fileRuleReviewAllowed || valid.length !== 1 || valid[0] !== externalFileRuleSuffix)) return false
        if (!fileSuggestions.start(folder, [{id, label: group.name, extensions: valid}])) return false
        fileSuggestionGroupId = id
        fileAutoStatus = ""
        fileAutoMode = automatic === true
        if (fileAutoMode) {
            fileAutoReview = {folder: Organizer.localReference("folder", String(folder)).ref,
                groupId: id, extensions: valid, before: organizerStore, expected: organizerStore, added: []}
            automaticFileBatch.restart()
        }
        externalFileRuleSuffix = ""
        return true
    }
    function stopFileSuggestions() {
        automaticFileBatch.stop()
        fileAutoMode = false
        fileSuggestionGroupId = ""
        fileSuggestions?.stop()
        if (fileAutoReview && !fileAutoReview.added.length) fileAutoReview = null
    }
    function applyAutomaticFileBatch() {
        if (fileAutoApplying || fileSuggestionsBlocked || !fileAutoMode || !fileAutoReview
            || fileSuggestions?.active !== true || fileSuggestionGroupId !== fileAutoReview.groupId
            || organizerStore !== fileAutoReview.expected) return false
        fileAutoApplying = true
        const review = fileAutoReview
        const rows = fileSuggestionRows.slice(0, 32).map(row => ({id: row.id, ref: String(fileSuggestions.reference(row.id))}))
        // reference() can invalidate a stale candidate and emit changed;
        // never commit if a reentrant update revoked the mode.
        if (fileSuggestionsBlocked || !fileAutoMode || fileAutoReview !== review || organizerStore !== review.expected) {
            fileAutoApplying = false
            return false
        }
        const plan = Organizer.autoFileBatch(Organizer.parse(organizerStore), review.groupId, review.folder, review.extensions, rows)
        const encoded = plan && Organizer.encode(plan.state)
        if (!plan || encoded === null) {
            fileAutoApplying = false
            stopFileSuggestions()
            fileAutoStatus = "changed"
            return false
        }
        if (plan.added.length) {
            fileAutoReview = Object.assign({}, review, {expected: encoded, added: review.added.concat(plan.added)})
            organizerStore = encoded
        }
        for (const id of plan.accepted) if (!fileSuggestionsBlocked && fileAutoMode) fileSuggestions.dismiss(id)
        fileAutoApplying = false
        if (fileAutoReview && organizerStore !== fileAutoReview.expected) {
            stopFileSuggestions()
            fileAutoReview = null
            fileAutoStatus = "changed"
            return false
        }
        if (plan.capacity) {
            stopFileSuggestions()
            fileAutoStatus = "capacity"
        }
        return true
    }
    function finishAutomaticFileReview(undo) {
        if (fileSuggestionsBlocked || mode !== "fileSuggestions" || !fileAutoReview?.added.length
            || organizerStore !== fileAutoReview.expected) return false
        const review = fileAutoReview
        stopFileSuggestions()
        if (fileSuggestionsBlocked || organizerStore !== review.expected) return false
        fileAutoApplying = true
        if (undo === true) organizerStore = review.before
        fileAutoReview = null
        fileAutoApplying = false
        fileAutoStatus = undo === true ? "undone" : "kept"
        return true
    }
    function addFileSuggestion(id) {
        if (fileSuggestionsBlocked || fileAutoMode || mode !== "fileSuggestions" || fileSuggestions.active !== true
            || !fileSuggestionRows.some(row => row.id === id)) return false
        const target = fileSuggestionGroupId
        const ref = String(fileSuggestions.reference(id))
        // Re-read the current organizer state after validation. Never resolve
        // an old destination by label or create a group by implication.
        const state = Organizer.parse(organizerStore)
        if (fileSuggestionsBlocked || !fileSuggestions.active || target !== fileSuggestionGroupId
            || !state?.groups.some(group => group.id === target)) return false
        const encoded = Organizer.encode(Organizer.addLocal(state, target, "file", ref))
        if (encoded === null) return false
        organizerStore = encoded
        fileSuggestions.dismiss(id)
        return true
    }
    function dismissFileSuggestion(id) {
        if (!fileSuggestionsBlocked && mode === "fileSuggestions" && fileSuggestionRows.some(row => row.id === id))
            fileSuggestions.dismiss(id)
    }
    // Machine-local visual connector slots. No serial numbers or geometry
    // are stored; Backup::travels excludes the runtime/ category.
    Settings {
        id: dockOutputPreferences
        category: "runtime/dockAppearance"
        property string profiles: ""
    }
    property alias dockOutputProfileStore: dockOutputPreferences.profiles
    readonly property var dockOutputProfileState: DockOutputProfiles.parse(dockOutputProfileStore)
    readonly property var dockOutputTargets: DockOutputProfiles.targets(
        Array.from(Qt.application.screens ?? []).map(screen => ({
            name: screen.name, manufacturer: screen.manufacturer ?? "", model: screen.model ?? "" })),
        Array.from(desktop.panelOutputs ?? []))
    function dockVisualForOutput(output) {
        const target = safeMode ? null : dockOutputTargets.find(row => row.name === output) ?? null
        // Safe recovery must not reuse a global size that may itself be the
        // failing customization. The saved value and connector store stay intact.
        const visual = DockOutputProfiles.effective(dockOutputProfileState, target,
            { size: safeMode ? 80 : dockSize, gap: Look.get("dockGap"), groupOrder: Look.get("dockGroupOrder"), alignment: Look.get("dockPlace"), edge: Look.get("dockTop") ? "top" : "bottom" })
        const canHide = DockOutputProfiles.canHide(dockOutputProfileState, target, dockOutputTargets, dockOnAllOutputs)
        return Object.assign({ target, canHide, outputHidden: canHide && visual.localVisibility }, visual)
    }
    function setDockOutputPreference(target, field, value) {
        const placement = field === "alignment" || field === "edge" || field === "visibility"
        if (safeMode || (field === "groupOrder" || placement) && presentationMode
            || placement && tools?.clipboardPrivate === true || !dockOutputTargets.some(row => DockOutputProfiles.sameTarget(row, target))) return false
        if (field === "visibility" && value !== null
            && !DockOutputProfiles.canHide(dockOutputProfileState, target, dockOutputTargets, dockOnAllOutputs)) return false
        const changed = DockOutputProfiles.setPreference(dockOutputProfileState, target, field, value)
        const encoded = DockOutputProfiles.encode(changed)
        if (encoded === null) return false
        dockOutputProfileStore = encoded
        return true
    }
    function resetDockOutputProfiles() {
        if (safeMode || presentationMode || tools?.clipboardPrivate === true) return false
        dockOutputProfileStore = DockOutputProfiles.encode(DockOutputProfiles.empty())
        return true
    }
    property alias dockProjectPins: dockPreferences.projectPins
    property alias language: preferences.language
    property alias chosenProject: preferences.chosenProject
    property alias tourSeen: preferences.tourSeen
    readonly property string projectUrl: "https://github.com/terasource/prisma"
    // Where money can be given. Nothing in the panel speaks of donating until there is such a place.
    property string donateUrl: ""
    property alias supportReminders: preferences.supportReminders
    property alias themesSettled: preferences.themesSettled
    property alias supportShownAt: preferences.supportShownAt
    // At most once a day, never on the first one, and only while the island has nothing else to say.
    function remindSupport(now) {
        if (mirror || !supportReminders || presentationMode || gameMode || focusQuiet) return false
        if (!supportShownAt || supportShownAt > now) { supportShownAt = now; return false }
        if (now - supportShownAt < 24 * 3600000 || mode !== "" || flashed || hasActivePrompt || inCall || recording) return false
        supportShownAt = now
        flash("heart", Language.text("Prisma işine yarıyorsa bize destek ol!"), -1, "#ff9db5", 8000, { target: "support" })
        return true
    }
    Timer { interval: 600000; repeat: true; running: !shell.mirror && shell.supportReminders; onTriggered: shell.remindSupport(Date.now()) }
    property alias dockIconStyle: preferences.dockIconStyle
    property alias tabIconStyle: preferences.tabIconStyle
    // What the user changed about single icons: { place: { style, tone, symbol, picture } }.
    property alias iconChoices: preferences.iconChoices
    property alias appIconPack: preferences.appIconPack
    property alias openMusic: preferences.openMusic
    property alias coverBackdrop: preferences.coverBackdrop
    property alias quickHidden: preferences.quickHidden
    property alias quickHiddenPrograms: preferences.quickHiddenPrograms
    property int settingsSection: 0
    // Which part the system page opens with; nothing means the usual.
    property string systemPart: ""
    function openSettings(section) { settingsSection = section; mode = "appearance" }
    // Sound and battery once went together.
    // Readings of the bar that are there only once they were asked for.
    readonly property var dockExtras: ["event", "network", "heat", "load", "desktop", "tray", "screenTime", "diskSpace"]
    readonly property var dockCatalog: [["clock", Language.text("Saat"), "timer"], ["moment", Language.text("Son an göstergesi"), "history"], ["music", Language.text("Müzik"), "music"], ["sound", Language.text("Ses"), "volume"],
        ["battery", Language.text("Pil"), "battery"], ["downloads", Language.text("İndirilenler"), "download"], ["notes", Language.text("Notlar"), "note"],
        ["memory", Language.text("Bellek"), "memory"], ["limits", Language.text("AI limitleri"), "tokens"], ["weather", Language.text("Hava durumu"), "weather"],
        ["event", Language.text("Sıradaki etkinlik"), "calendar"], ["network", Language.text("İnternet hızı"), "wifi"], ["heat", Language.text("Sıcaklık"), "sun"],
        ["load", Language.text("İşlemci"), "cpu"], ["updates", Language.text("Güncellemeler"), "refresh"]].concat(prizmaLayouts.showDesktopSupported === true
            ? [["desktop", Language.text("Masaüstünü göster"), "windows"]] : []).concat(
            typeof prizmaTray !== "undefined" && prizmaTray.dockSupported === true
                ? [["tray", Language.text("Bildirim alanı"), "apps"]] : []).concat(
                dayLog?.available === true && !nativeShell ? [["screenTime", Language.text("Ekran süresi"), "timer"]] : []).concat(
                homeVolume ? [["diskSpace", Language.text("Disk alanı"), "folder"]] : []).concat(
                typeof prizmaKeyboard !== "undefined" && prizmaKeyboard.state?.available === true
                    ? [["keyboard", Qt.uiLanguage === "en" ? "Keyboard layout" : "Klavye düzeni", "gear"]] : [])
    readonly property var dockHidden: {
        const added = dockAddedParts.split(",")
        const parts = dockHiddenParts.split(",").concat(dockExtras.filter(part => !added.includes(part))).filter(Boolean)
        return parts.includes("system") ? parts.filter(part => part !== "system").concat(["sound", "battery"]) : parts
    }
    function setDockPart(part, shown) {
        if (dockExtras.includes(part)) {
            const others = dockAddedParts.split(",").filter(entry => entry && entry !== part)
            dockAddedParts = (shown ? others.concat([part]) : others).join(",")
            return
        }
        const rest = dockHidden.filter(entry => entry !== part && !dockExtras.includes(entry))
        dockHiddenParts = (shown ? rest : rest.concat([part])).join(",")
    }
    property alias noticesSeenAt: preferences.noticesSeenAt
    readonly property var iconPacks: typeof prizmaIconPacks === "undefined" ? null : prizmaIconPacks
    property bool iconSingle: false
    property int packRevision: 0
    function packIcon(pack, names) { return packRevision >= 0 && pack && iconPacks ? iconPacks.path(pack, Array.from(names).filter(Boolean).map(String)) : "" }
    function wearIcons(target, pack) {
        if (target === "app") appIconPack = pack
        else if (target === "tab") tabIconStyle = pack
        else dockIconStyle = pack
    }
    function dropPack(pack) {
        if (!iconPacks.remove(pack)) return
        if (appIconPack === pack) appIconPack = ""
        if (dockIconStyle === pack) dockIconStyle = "tile"
        if (tabIconStyle === pack) tabIconStyle = "line"
    }
    property string packTarget: "dock"
    function bringPack(folder, target) { packTarget = target; if (folder) packFolder.open(); else packArchive.open() }
    FileDialog {
        id: packArchive
        title: Language.text("İkon paketi seç")
        nameFilters: [Language.text("Arşivler") + " (*.zip *.7z *.tar *.tar.gz *.tgz *.tar.xz *.txz *.tar.bz2 *.tar.zst)"]
        onAccepted: { shell.iconPacks.bring(selectedFile); shell.mode = "icons" }
    }
    FolderDialog {
        id: packFolder
        title: Language.text("İkon klasörü seç")
        onAccepted: { shell.iconPacks.bring(selectedFolder); shell.mode = "icons" }
    }
    Connections {
        target: shell.iconPacks
        ignoreUnknownSignals: true
        function onChanged() { shell.packRevision++ }
        function onBrought(names) {
            if (names.length) shell.wearIcons(shell.packTarget, "own:" + names[0])
            shell.flash(names.length ? "check" : "close", names.length ? Language.text("İkon paketi eklendi") + " · " + names.join(", ")
                : Language.text("Pakette kullanılabilir ikon bulunamadı"), -1, names.length ? "#a5edc5" : "#ffad9d", 5000)
        }
    }
    readonly property var dockIcons: [
        { spot: "downloads", name: Language.text("İndirilenler"), symbol: "download" }, { spot: "notes", name: Language.text("Notlar"), symbol: "note" },
        { spot: "sound", name: Language.text("Ses"), symbol: "volume" }, { spot: "battery", name: Language.text("Pil"), symbol: "battery" },
        { spot: "weather", name: Language.text("Hava durumu"), symbol: "weather" }, { spot: "search", name: Language.text("Başlat"), symbol: "search" },
        { spot: "projects", name: Language.text("Projeler"), symbol: "layouts" },
        { spot: "memory", name: Language.text("Bellek"), symbol: "memory" }, { spot: "apps", name: Language.text("Uygulamalar"), symbol: "apps" }]
    readonly property var allTabs: [
                // Daily actions first; specialized tools follow. User order still wins.
                {mode: "overview", name: Language.text("Bugün"), brief: Language.text("Bugün"), glyph: "grid"},
                {mode: "activity", name: Language.text("Müzik"), brief: Language.text("Müzik"), glyph: "music"},
                {mode: "sessions", name: Language.text("Oturumlar ve bildirimler"), brief: Language.text("Oturumlar"), glyph: "bell"},
                {mode: "controls", name: Language.text("Hızlı ayarlar"), brief: Language.text("Hızlı"), glyph: "sliders"},
                {mode: "tools", name: Language.text("Dosya rafı"), brief: Language.text("Raf"), glyph: "folder"},
                {mode: "clipboard", name: Language.text("Pano geçmişi"), brief: Language.text("Pano"), glyph: "clipboard"},
                {mode: "notes", name: Language.text("Notlar"), brief: Language.text("Notlar"), glyph: "note"},
                {mode: "sites", name: Language.text("Siteler"), brief: Language.text("Siteler"), glyph: "globe"},
                {mode: "system", name: Language.text("Sistem"), brief: Language.text("Sistem"), glyph: "heat"},
                {mode: "record", name: Language.text("Yakalama ve kısayollar"), brief: Language.text("Yakala"), glyph: "dots"},
                {mode: "phone", name: Language.text("Telefon"), brief: Language.text("Telefon"), glyph: "phone"},
                {mode: "call", name: Language.text("Görüşme"), brief: Language.text("Görüşme"), glyph: "headphones"}
    ]
    .filter(tab => !shell.nativeShell || ["activity", "sessions", "tools", "clipboard", "overview", "notes", "controls"].includes(tab.mode))
    .concat([
        {mode: "dashboard", name: Language.text("Ana sayfa"), glyph: "layouts"},
        {mode: "calendar", name: Language.text("Takvim"), glyph: "calendar"}
    ])
    .concat(shell.nativeShell ? [
        {mode: "focus", name: Language.text("Odak"), glyph: "timer"},
        {mode: "downloads", name: Language.text("İndirilenler"), glyph: "download"}
    ] : [])
    readonly property var orderedTabs: {
        const order = Look.list("tabOrder")
        const place = tab => { const at = order.indexOf(tab.mode); return at < 0 ? 100 + allTabs.indexOf(tab) : at }
        return allTabs.slice().sort((a, b) => place(a) - place(b))
    }
    // The settings always stay within reach.
    readonly property var shownTabs: orderedTabs.filter(tab => !Look.list("tabsHidden").includes(tab.mode))
        .concat([{ mode: "", name: "", glyph: "" }, { mode: "appearance", name: Language.text("Ayarlar"), glyph: "gear" }])
    function moveTab(mode, step) {
        const order = orderedTabs.map(tab => tab.mode)
        const from = order.indexOf(mode), to = from + step
        if (from < 0 || to < 0 || to >= order.length) return
        order.splice(to, 0, order.splice(from, 1)[0])
        customize("tabOrder", order.join(","))
    }
    readonly property var tabIcons: [
        { spot: "tab-activity", name: Language.text("Müzik"), symbol: "music" }, { spot: "tab-sites", name: Language.text("Siteler"), symbol: "globe" },
        { spot: "tab-sessions", name: Language.text("Oturumlar ve bildirimler"), symbol: "bell" }, { spot: "tab-tools", name: Language.text("Dosya rafı"), symbol: "folder" },
        { spot: "tab-clipboard", name: Language.text("Pano geçmişi"), symbol: "clipboard" }, { spot: "tab-overview", name: Language.text("Bugün"), symbol: "grid" },
        { spot: "tab-controls", name: Language.text("Hızlı ayarlar"), symbol: "sliders" }, { spot: "tab-record", name: Language.text("Yakalama ve kısayollar"), symbol: "dots" },
        { spot: "tab-phone", name: Language.text("Telefon"), symbol: "phone" }, { spot: "tab-call", name: Language.text("Görüşme"), symbol: "headphones" },
        { spot: "tab-appearance", name: Language.text("Ayarlar"), symbol: "gear" }]
    property string iconSpot: "downloads"
    property string iconSpotName: ""
    property string iconSpotIcon: ""
    function plainAppId(id) { return String(id ?? "").toLowerCase().replace(/\.desktop$/, "") }
    function setIcon(spot, choice) {
        const changed = Object.assign({}, iconChoices)
        const kept = {}
        for (const key in choice ?? {}) if (choice[key] !== undefined) kept[key] = choice[key]
        if (Object.keys(kept).length) changed[spot] = kept
        else delete changed[spot]
        iconChoices = changed
    }
    function openIcons(spot, name, icon) {
        if (presentationMode) return
        iconSpot = spot
        iconSpotName = name ?? ""
        iconSpotIcon = icon ?? ""
        iconSingle = !!spot
        if (!spot) iconSpot = "downloads"
        mode = "icons"
    }
    // The dialog outlives the page, which folds away when the pointer goes elsewhere.
    function pickIcon(spot) { iconDialog.spot = spot; iconDialog.open() }
    FileDialog {
        id: iconDialog
        property string spot: ""
        title: Language.text("İkon için resim seç")
        nameFilters: [Language.text("Görseller") + " (*.png *.svg *.jpg *.jpeg *.webp *.ico)"]
        onAccepted: {
            const kept = desktop.keepIcon(selectedFile)
            if (kept) shell.setIcon(spot, { picture: kept })
            else shell.flash("close", Language.text("Bu resim okunamadı"), -1, "#ffad9d", 4000)
            shell.mode = "icons"
        }
    }
    Binding { target: Qt; property: "uiLanguage"; value: shell.language }
    property alias reducedMotion: preferences.reducedMotion
    readonly property bool safeMode: typeof prizmaSafeMode !== "undefined" && prizmaSafeMode
    property alias lowEffects: preferences.lowEffects
    property alias gameLightEffects: preferences.gameLightEffects
    property alias dockOnAllOutputs: preferences.dockOnAllOutputs
    readonly property bool lightAppearance: PerformancePolicy.lightEffects(safeMode, lowEffects, gameMode, gameLightEffects)
    readonly property var game: typeof prizmaGame === "undefined" ? null : prizmaGame
    readonly property bool gameMode: game?.active ?? false
    readonly property bool motionDisabled: lightAppearance || reducedMotion || gameMode || Look.systemReducedMotion
    readonly property var clips: typeof prizmaClips === "undefined" ? null : prizmaClips
    readonly property var agentControl: typeof prizmaAgentControl === "undefined" ? null : prizmaAgentControl
    // Black panes are opaque until the glass is made clearly transparent; blurring behind them would only cost power.
    readonly property bool blurEnabled: !nativeShell && !lightAppearance && (glassPreferences.blurBehind ?? 1) > 0 && (glassPreferences.glassTransparency ?? 7) >= 15
        && (!Look.liquidGlass || desktop.blurAvailable?.() === true)
    onBlurEnabledChanged: Qt.callLater(refreshRegions)
    readonly property bool presentationMode: tools?.presentationMode ?? false
    readonly property var presentationWidgets: preferences.presentationWidgets
    function setPresentationWidget(key, enabled) {
        if (!(key in widgetCatalog)) return
        const current = preferences.presentationWidgets.filter(value => value !== key)
        preferences.presentationWidgets = enabled ? current.concat([key]) : current
    }
    function allowedInPresentation(page) {
        return ["", "controls", "mixer", "battery", "record", "tools", "appearance", "widgets"].includes(page)
    }
    onPresentationModeChanged: {
        if (presentationMode && !allowedInPresentation(mode))
            mode = ""
        if (presentationMode) {
            if (["alert", "event", "reminder"].includes(flashed?.target) || flashed?.symbol === "tokens") flashed = null
            popover.displayMode = allowedInPresentation(mode) ? mode : ""
            captureUntil = 0
            monitorSuggestedProfileId = ""
        }
    }
    property alias slimWhenMaximized: preferences.slimWhenMaximized
    property alias softwareRendering: preferences.softwareRendering
    property alias rememberTab: preferences.rememberTab
    property alias clearedHistoryAt: preferences.clearedHistoryAt
    function openIdleIsland() {
        if (mode) { mode = ""; return }
        toggle(presentationMode ? "tools" : Look.get("homeDashboard") ? "dashboard" : (rememberTab && paneSizes[preferences.lastTab] ? preferences.lastTab : openMusic && session.media?.available ? "activity" : "overview"), true)
    }
    // Passive expansion is navigation only. In particular, the compact
    // header's click handler can copy an error/code, open a capture or
    // invoke external actions; a dwell must never dispatch those actions.
    function openActivityHover() {
        if (mode !== "") return
        pushArmed = false
        openedByPush = true
        peeking = true
        if (activityGlass.showsTrackCard) flashed = null
        if (activityGlass.timerAttention || !activityGlass.showsPrompt
                && (timerRunning || timerFinished || watchStarted > 0 && !activityGlass.showsMusic)) {
            // Show the timer without consuming its finished-review state.
            showStopwatch = !timerRunning && !focusSessionStarted && !timerFinished
            toggle("focus", true)
        } else if (activityGlass.showsPrompt) {
            sessionHistory = false
            toggle("sessions")
        } else {
            openIdleIsland()
        }
        openedByPush = mode !== ""
    }
    signal openTasksRequested()
    property int studioTab: 0
    function openStudio(tab) { studioTab = tab; notchTabSelected = true; mode = "studio" }
    property var transientWindowGroup: []
    property string mode: ""
    property var pendingAppearanceTrial: null
    function openAppearanceTrial(values) {
        if (safeMode || presentationMode || !values) return
        pendingAppearanceTrial = values
        mode = "appearance"
    }
    property var previewPrompt: null
    property var previewActivities: null
    property bool centerTokenPane: false
    property bool notchTabSelected: false
    property bool sessionHistory: nativeShell
    property bool cloneHistoryFiltersShown: false
    onSessionHistoryChanged: cloneHistoryFiltersShown = false
    // KDE has a full-width transparent rail surface with a tracked input
    // mask. Keep history in a distinct edge card, not in the island.
    // Native Linux's hub stores Prisma's own local events, but does not
    // promise a compositor-wide notification provider.
    readonly property bool localOnlyHistory: nativeShell && Qt.platform.os === "linux"
        && !!nativeHub && alertFeed === nativeHub && nativeHub.canListen !== true
    readonly property bool rightHistoryAvailable: !islandOnly && (!nativeShell || localOnlyHistory)
    readonly property bool rightHistoryOpened: rightHistoryAvailable && !Look.cloneLayout && mode === "sessions" && sessionHistory
    function toggleNotificationCenter() {
        if (presentationMode) return
        if (mode === "sessions" && sessionHistory) { mode = ""; return }
        sessionHistory = true
        openedByPush = false
        mode = "sessions"
    }
    property string metricsSource: ""
    property string tokenScope: ""
    property string statusText: ""
    property int activeProfile: safeMode ? 0 : desktop.appearance()
    property var glassPreferences: safeMode ? ({
        cornerRoundness: 10, glassTransparency: 0, shadowStrength: 0,
        rimThickness: 0, rimTransparency: 100, rimColor: 0
    }) : desktop.glassPreferences()
    property int widgetRevision: 0
    readonly property var widgetCatalog: ({
        resources: { name: Language.text("Sistem kaynakları"), icon: "cpu" },
        tokens: { name: Language.text("Model kullanımı"), icon: "tokens" },
        battery: { name: Language.text("Pil"), icon: "battery" },
        calendar: { name: Language.text("Takvim"), icon: "calendar" }
    })
    readonly property var defaultWidgetLayout: ({left: ["resources"], right: ["battery", "tokens", "calendar"]})
    readonly property var widgetLayout: widgetLayoutFor(outputName, widgetRevision)
    readonly property int cornerRoundness: glassPreferences.cornerRoundness
    readonly property var rimColors: [
        {name: Language.text("Nötr"), tone: "#d6d7dc"}, {name: Language.text("Grafit"), tone: "#929497"},
        {name: Language.text("Mavi"), tone: "#b5d6ff"}, {name: Language.text("Lavanta"), tone: "#c9b6ff"},
        {name: Language.text("Kehribar"), tone: "#ffc899"}, {name: Language.text("Camgöbeği"), tone: "#a8ebd1"}
    ]
    readonly property var glassMaterial: ({
        simple: lightAppearance,
        transparency: glassPreferences.glassTransparency / 100,
        shadow: lightAppearance ? 0 : glassPreferences.shadowStrength / 65,
        glow: shell.glow,
        glowTone: shell.glowTone,
        rimWidth: (glassPreferences.rimThickness ?? 36) * 0.018,
        rimOpacity: 1 - (glassPreferences.rimTransparency ?? 68) / 100,
        rimColor: rimColors[glassPreferences.rimColor ?? 0].tone
    })
    property date clock: new Date()
    property bool showPanelTabs: false
    property int dashboardDay: 0
    property int calendarMonth: clock.getMonth()
    property int calendarYear: clock.getFullYear()
    property double watchStarted: 0
    property double watchElapsed: 0
    property bool showStopwatch: false
    readonly property int watchSeconds: Math.floor((watchElapsed + (watchStarted ? Math.max(0, clock.getTime() - watchStarted) : 0)) / 1000)
    readonly property string watchText: (watchSeconds >= 3600 ? Math.floor(watchSeconds / 3600) + ":" : "")
        + String(Math.floor(watchSeconds / 60) % 60).padStart(2, "0") + ":" + String(watchSeconds % 60).padStart(2, "0")
    function acknowledgeTimerReview() {
        if (mirror) { primary.acknowledgeTimerReview(); return }
        if (timerFinished && timerReviewDeadline > 0) {
            timerReviewDeadline = 0
            timerFinishedUntil = Date.now() + IslandAttention.visibleMs
        }
    }
    function openStopwatch() {
        if (timerFinished) acknowledgeTimerReview()
        showStopwatch = !timerRunning && !focusSessionStarted && !timerFinished
        toggle("focus", true)
    }
    function toggleStopwatch(reset) {
        if (mirror) { primary.toggleStopwatch(reset); return }
        clock = new Date()
        if (reset) { watchStarted = 0; watchElapsed = 0 }
        else if (watchStarted) { watchElapsed += Math.max(0, clock.getTime() - watchStarted); watchStarted = 0 }
        else watchStarted = clock.getTime()
    }
    property int timerMinutes: 25
    property int pausedSeconds: 1500
    property double timerDeadline: 0
    property string focusProjectName: ""
    property bool focusSessionStarted: false
    property alias focusQuietEnabled: preferences.focusQuietEnabled
    property alias completionPopups: preferences.completionPopups
    property alias completionQuietHours: preferences.completionQuietHours
    readonly property bool completionQuietNow: !safeMode && NotificationFilters.completionQuietActive(completionQuietHours, clock)
    property alias focusApprovals: preferences.focusApprovals
    property alias focusCompletions: preferences.focusCompletions
    property alias focusBuildFailures: preferences.focusBuildFailures
    property alias focusObsStatus: preferences.focusObsStatus
    property alias suggestOnSecondMonitor: preferences.suggestOnSecondMonitor
    property alias monitorSuggestionProfile: preferences.monitorSuggestionProfile
    property string monitorSuggestedProfileId: ""
    property alias adaptOnDisconnect: preferences.adaptOnDisconnect
    property alias suggestContextBattery: preferences.suggestContextBattery
    property alias suggestContextFocus: preferences.suggestContextFocus
    property alias suggestContextGame: preferences.suggestContextGame
    property alias suggestContextLate: preferences.suggestContextLate
    readonly property var contextProposal: contextSuggestions.proposal
    function reviewContextSuggestion(rule) {
        if (rule !== "late-light" && rule !== "known-game" && rule !== "focus-quiet") return contextSuggestions.consume(rule, true)
        // Consuming a suggestion is not applying it. Freeze the exact target
        // and current state in the shared explicitly confirmed comparison.
        if (mode !== "rules") return false
        if (rule === "known-game" || rule === "focus-quiet") {
            const plan = rule === "known-game"
                ? WorkspaceRules.contextGameAppearanceIntent(rule, contextSuggestions.observations,
                    contextSuggestions.blocked, gameLightReviewState())
                : WorkspaceRules.contextFocusQuietIntent(rule, contextSuggestions.observations,
                    contextSuggestions.blocked, focusQuietReviewState(Date.now()))
            // An unavailable or ambiguous session identity remains advice-only.
            if (!plan) return contextSuggestions.consume(rule, true)
            if (!contextSuggestions.consume(rule, false)) return false
            appearanceIntentPlan = plan
            mode = "appearanceIntent"
            return true
        }
        const target = WorkspaceRules.contextAppearanceIntent(rule, contextSuggestions.observations, contextSuggestions.blocked)
        const candidate = target && Themes.list.find(theme => theme.id === target.id)
        if (!candidate || !contextSuggestions.consume(rule, false)) return false
        return prepareAppearanceReview(candidate, target.intent, false, rule)
    }
    function dismissContextSuggestion(rule) { return contextSuggestions.consume(rule, false) }
    ContextSuggestions {
        id: contextSuggestions
        panel: shell
        onReviewRequested: mode => {
            // The remaining contextual rules open advice pages only.
            if (blocked) return
            if (mode === "appearance") shell.openSettings(0)
            else if (mode === "battery" || mode === "focus") shell.toggle(mode, true)
        }
    }

    readonly property bool focusQuiet: (timerRunning || watchStarted > 0) && focusQuietEnabled
    property int knownMonitorCount: 0
    onSuggestOnSecondMonitorChanged: if (!suggestOnSecondMonitor) monitorSuggestedProfileId = ""
    onMonitorSuggestionProfileChanged: monitorSuggestedProfileId = ""
    readonly property string monitorRuleHint: {
        if (presentationMode || !suggestOnSecondMonitor || !monitorSuggestedProfileId) return ""
        const found = (layouts?.profiles ?? []).find(entry => entry.id === monitorSuggestedProfileId)
        return found ? Language.text("Yeni ekran · Önerilen düzen: %1").arg(found.name) : ""
    }
    Timer {
        id: monitorAdapt
        property string profileId: ""
        interval: 900
        onTriggered: {
            if (!shell.presentationMode && shell.adaptOnDisconnect && shell.knownMonitorCount === 1
                    && desktop.panelOutputs?.length === 1 && shell.layouts?.activeProfileId === profileId && !shell.layouts?.busy)
                shell.layouts.applyAdaptedGeometry?.(profileId)
        }
    }


    Binding {
        target: shell.promptNotifications
        property: "focusQuiet"
        value: shell.focusQuiet || shell.presentationMode
        when: !shell.mirror && !!shell.promptNotifications && shell.promptNotifications.focusQuiet !== undefined
    }
    Binding {
        target: shell.promptNotifications
        property: "completionPopups"
        value: shell.completionPopups && !shell.completionQuietNow
        when: !shell.mirror && !!shell.promptNotifications && shell.promptNotifications.completionPopups !== undefined
    }
    Binding {
        target: shell.promptNotifications
        property: "focusAllowApprovals"
        value: !shell.presentationMode && shell.focusApprovals
        when: !shell.mirror && !!shell.promptNotifications && shell.promptNotifications.focusAllowApprovals !== undefined
    }
    Binding {
        target: shell.promptNotifications
        property: "focusAllowCompletions"
        value: !shell.presentationMode && shell.focusCompletions && !shell.completionQuietNow
        when: !shell.mirror && !!shell.promptNotifications && shell.promptNotifications.focusAllowCompletions !== undefined
    }
    Component.onCompleted: {
        settleTheme()
        knownMonitorCount = desktop.panelOutputs?.length ?? 0
        if (mirror)
            joinPrimary()
    }
    property double timerFinishedUntil: 0
    // Session-only deadline; never stored or used to replay a notification.
    property double timerReviewDeadline: 0
    readonly property bool timerFinished: timerFinishedUntil > 0
    property url recentCapture: ""
    property double captureUntil: 0
    readonly property var tools: typeof notchTools === "undefined" ? null : notchTools
    readonly property var overview: typeof prizmaOverview === "undefined" ? null : prizmaOverview
    readonly property bool timerRunning: timerDeadline > 0
    readonly property int remainingSeconds: timerRunning
        ? Math.max(0, Math.ceil((timerDeadline - clock.getTime()) / 1000)) : pausedSeconds
    readonly property string timerText: String(Math.floor(remainingSeconds / 60)).padStart(2, "0")
        + ":" + String(remainingSeconds % 60).padStart(2, "0")
    readonly property var favorites: desktop.favorites()
    readonly property var session: typeof prizmaSession === "undefined"
        ? ({audioReady: false, media: {}}) : prizmaSession
    readonly property var tokens: typeof prizmaTokens === "undefined" ? null : prizmaTokens
    readonly property var promptNotifications: typeof prizmaPromptNotifications === "undefined"
        ? null : prizmaPromptNotifications
    readonly property bool apiTokens: tokenScope === "api" || (!tokenScope && tokens
        && tokens.local.length === 0 && tokens.accounts.length > 0)
    readonly property var tokenRows: !tokens ? [] : apiTokens ? tokens.accounts : tokens.local
    readonly property var measuredTokens: tokenRows.filter(row => !apiTokens || row.ready)
    readonly property real tokenCount: measuredTokens.reduce((sum, row) => sum + row.input + row.output, 0)
    readonly property var allPromptActivities: previewActivities ?? (promptNotifications
        ? promptNotifications.activities : tokens ? tokens.activities : [])
    readonly property var privacyPromptActivities: tools?.clipboardPrivate === true ? allPromptActivities.filter(item => !item.agentFeed) : allPromptActivities
    readonly property var promptActivities: presentationMode ? [] : !focusQuiet ? privacyPromptActivities
        : privacyPromptActivities.filter(item => (focusApprovals && ["approval", "question"].includes(item.phase))
            || (focusCompletions && item.phase === "finished"))
    readonly property var promptActivity: presentationMode ? null : ((tools?.clipboardPrivate === true && previewPrompt?.agentFeed ? null : previewPrompt) ?? (promptActivities.length ? promptActivities[0] : null))
    readonly property bool hasActivePrompt: !!promptActivity?.active
    readonly property bool awaitingPromptEvent: hasActivePrompt && clock.getTime() - promptActivity.updated > 90000
    readonly property var usageBrand: measuredTokens.length === 1
        ? providerBrand(measuredTokens[0].source, measuredTokens[0].name)
        : measuredTokens.length ? providerBrand() : providerBrand(promptActivity?.source)
    readonly property var metrics: session.metrics ?? ({})
    // This is the volume containing the user's home, not a sum of every drive.
    // Existing system metrics provide aggregate bytes; no file/folder scan.
    readonly property var homeVolume: Number.isFinite(metrics.diskTotal) && metrics.diskTotal > 0
        && Number.isFinite(metrics.diskFree) && metrics.diskFree >= 0 && metrics.diskFree <= metrics.diskTotal
        ? ({total: metrics.diskTotal, free: metrics.diskFree}) : null
    readonly property int cpuPercent: metrics.cpu ?? -1
    readonly property int memoryPercent: metrics.memory ?? -1
    readonly property int batteryPercent: metrics.battery ?? -1
    readonly property bool hasMetrics: cpuPercent >= 0 || memoryPercent >= 0 || batteryPercent >= 0
    readonly property var appIcons: ({
        "firefox.desktop": ["globe", "#ffc29e"],
        "org.kde.dolphin.desktop": ["folder", "#b9ddff"],
        "org.kde.konsole.desktop": ["terminal", "#bdeaca"],
        "org.kde.kate.desktop": ["editor", "#dec9ff"]
    })
    readonly property var layouts: prizmaLayouts
    readonly property string outputName: Screen.name
    property alias notchMode: preferences.notchMode
    property alias notchOnAllOutputs: preferences.notchOnAllOutputs
    property alias coverGlow: preferences.coverGlow
    property alias savedThemes: preferences.savedThemes
    property alias themePackStore: preferences.themePackStore
    property alias widgetPackStore: preferences.widgetPackStore
    property alias overviewHiddenCardStore: preferences.overviewHiddenCardStore
    readonly property var overviewHiddenCards: OverviewCards.parse(overviewHiddenCardStore)
    readonly property var overviewShownCards: OverviewCards.shown(safeMode ? null : overviewHiddenCards)
    readonly property bool overviewCardsEditable: !safeMode && !presentationMode
        && tools?.clipboardPrivate !== true && tools?.presentationMode !== true
    function setOverviewCardShown(id, visible) {
        if (mode !== "appearance" || !overviewCardsEditable) return false
        const changed = OverviewCards.setShown(overviewHiddenCardStore, id, visible)
        if (changed === null) return false
        if (changed !== overviewHiddenCardStore) overviewHiddenCardStore = changed
        return true
    }
    function resetOverviewCards() {
        if (mode !== "appearance" || !overviewCardsEditable) return false
        overviewHiddenCardStore = "[]"
        return true
    }
    property alias dockGrouping: preferences.dockGrouping
    property alias dockMagnify: preferences.dockMagnify
    property alias dockStatus: preferences.dockStatus
    property alias dockSize: preferences.dockSize
    property alias dockHiddenParts: preferences.dockHiddenParts
    property alias dockAddedParts: preferences.dockAddedParts
    property alias lyricsShown: preferences.lyricsShown
    property alias lyricsInIsland: preferences.lyricsInIsland
    property alias recentEmoji: preferences.recentEmoji
    property alias favoriteEmojiStore: preferences.favoriteEmojiStore
    readonly property bool emojiHistoryAllowed: !safeMode && !presentationMode
        && tools?.clipboardPrivate === false && tools?.presentationMode === false
    readonly property bool emojiFavoritesAllowed: emojiHistoryAllowed && typeof emoji?.exact === "function"
    property alias dockLimitSource: preferences.dockLimitSource
    property alias dockBadges: preferences.dockBadges
    property alias systemWarnings: preferences.systemWarnings
    property alias autoCool: preferences.autoCool
    property alias coolFrom: preferences.coolFrom
    property alias dockAutoHide: preferences.dockAutoHide
    property alias dockAlwaysHide: preferences.dockAlwaysHide
    readonly property var downloads: typeof prizmaDownloads === "undefined" ? null : prizmaDownloads
    readonly property var videoDownload: typeof prizmaVideoDownload === "undefined" ? null : prizmaVideoDownload
    property alias recordSound: preferences.recordSound
    property alias recordMicrophone: preferences.recordMicrophone
    property alias recordOutput: preferences.recordOutput
    property alias momentMode: preferences.momentMode
    property alias momentSeconds: preferences.momentSeconds
    // Pinned programs that share one place: [{ id, name, apps }].
    property alias dockFolders: preferences.dockFolders
    // What was changed of the values in Look.qml, as JSON; all else keeps its usual value.
    property alias custom: preferences.custom
    property alias layoutProfile: preferences.layoutProfile
    readonly property string effectiveLayoutProfile: safeMode ? Layouts.fallback : Layouts.normalized(layoutProfile)
    readonly property bool layoutSelectionAllowed: !safeMode && !presentationMode && tools?.clipboardPrivate !== true
    readonly property bool layoutOverridesPresent: Object.keys(customized).some(key => Layouts.controls(key))
    function selectLayout(id) {
        if (!layoutSelectionAllowed || !Layouts.valid(id)) return false
        // The primary rail owns the shared layout; choosing it on another
        // display must update that owner before the mirror receives the value.
        if (mirror) return primary.selectLayout(id)
        layoutProfile = id
        return true
    }
    // A separate explicit action, never performed by selecting a preset.
    function resetLayoutOverrides() {
        if (!layoutSelectionAllowed || !layoutOverridesPresent) return false
        const next = Object.assign({}, customized)
        for (const key of Object.keys(next)) if (Layouts.controls(key)) delete next[key]
        custom = JSON.stringify(next)
        return true
    }
    readonly property var customized: PreferenceData.readOverrides(custom, Look.usual, Look.bounds)
    Binding { target: Look; property: "motionOff"; value: shell.motionDisabled; when: !shell.mirror }
    Binding { target: Look; property: "extensions"; value: shell.safeMode ? [] : shell.communityThemes; when: !shell.mirror }
    Binding { target: Look; property: "layoutProfile"; value: shell.effectiveLayoutProfile; when: !shell.mirror }
    Binding { target: Look; property: "values"; value: shell.safeMode ? ({}) : shell.customized; when: !shell.mirror }
    Binding { target: Look; property: "wallpaperTone"; value: shell.safeMode ? "" : String(shell.wallpaper.themeAccent ?? ""); when: !shell.mirror }
    Binding { target: Look; property: "roundness"; value: shell.cornerRoundness; when: !shell.mirror }
    Binding { target: Look; property: "clearness"; value: shell.glassPreferences.glassTransparency / 100; when: !shell.mirror }
    Binding { target: Look; property: "blurred"; value: shell.blurEnabled; when: !shell.mirror }
    function customize(key, value) {
        if (safeMode || !PreferenceData.hasOwn(Look.usual, key)) return
        const changed = Object.assign({}, customized)
        // Choosing the old whole-side control explicitly restores the legacy arrangement.
        if (key === "dockReadingSide") delete changed.dockGroupOrder
        const keepExplicit = Layouts.controls(key)
        const normalized = value === undefined ? undefined : PreferenceData.normalizedValue(key, Look.sound(key, value), Look.usual, Look.bounds)
        if (normalized === undefined || (!keepExplicit && normalized === Look.standard(key))) delete changed[key]
        else changed[key] = normalized
        custom = JSON.stringify(changed)
    }
    function resetNavigationOrder() {
        if (safeMode || presentationMode || mirror) return
        const changed = Object.assign({}, customized)
        delete changed.tabOrder
        delete changed.tabsHidden
        custom = JSON.stringify(changed)
    }
    function customizeEntry(key, entry, listed) {
        const others = Look.list(key).filter(other => other !== String(entry))
        customize(key, (listed ? others.concat([String(entry)]) : others).join(","))
    }
    readonly property string timeFormat: (Look.get("clock12") ? "h:mm" : "HH:mm") + (Look.get("clockSeconds") ? ":ss" : "") + (Look.get("clock12") ? " AP" : "")
    function timeText(at) { return Qt.formatTime(at ?? clock, timeFormat) }
    // Only the hidden reveal pill has a fixed clock/date pair; preserve the
    // normal island's own clock, date, weather and temperature preference.
    readonly property string shortDateText: Language.locale().toString(clock, "ddd d MMM")
    readonly property string quietText: {
        const extra = Look.get("idle") === "date" ? Language.locale().toString(clock, "d MMM ddd")
            : Look.get("idle") === "weather" && Number.isFinite(overview?.weather?.temperature) ? Math.round(overview.weather.temperature) + "°"
            : Look.get("idle") === "heat" && Number.isFinite(metrics.cpuTemp) && metrics.cpuTemp >= 0 ? Math.round(metrics.cpuTemp) + "°" : ""
        return timeText() + (extra ? " · " + extra : "")
    }
    readonly property string recordSetup: [Look.get("recordFps"), Look.get("recordQuality"), Look.get("recordFolder")].join("|")
    onRecordSetupChanged: tuneTools()
    readonly property string gifSetup: [Look.get("gifSeconds"), Look.get("gifFps"), Look.get("gifWidth"), !!gif].join("|")
    onGifSetupChanged: tuneTools()
    readonly property string snapSetup: [Look.get("snapGap"), Look.get("snapHidden"), !!snap].join("|")
    onSnapSetupChanged: tuneTools()
    function tuneTools() {
        if (mirror) return
        recorder?.tune?.(Look.get("recordFps"), Look.get("recordQuality"), Look.get("recordFolder"))
        gif?.tune?.(Look.get("gifSeconds"), Look.get("gifFps"), Look.get("gifWidth"))
        snap?.tune?.(Look.get("snapGap"), Look.list("snapHidden").map(Number))
        momentSettle.restart()
    }
    function pickRecordFolder() { recordFolders.open() }
    FolderDialog {
        id: recordFolders
        title: Language.text("Kayıt klasörü")
        onAccepted: { shell.customize("recordFolder", decodeURIComponent(String(selectedFolder).replace(/^file:\/\//, ""))); shell.openSettings(5) }
    }
    property alias dockMinimize: preferences.dockMinimize
    property alias reserveTop: preferences.reserveTop

    // Over the desktop the whole rail is visible. Once a window reaches the top edge it retreats,
    // and only the island comes back, as a notch, when the pointer touches the middle of that edge.
    readonly property bool covered: islandOnly || overlaid || notchMode && Array.from(layouts?.coveredOutputs ?? []).includes(outputName)
    readonly property bool wingsShown: !covered
    property real wings: wingsShown ? 1 : 0
    Behavior on wings { NumberAnimation { duration: shell.motionDisabled ? 0 : Look.time(190); easing.type: Easing.OutCubic } }
    onWingsShownChanged: Qt.callLater(refreshRegions)
    property bool peeking: false
    property bool openedByPush: false
    property bool pushArmed: true
    property double noticeUntil: 0
    readonly property bool notched: covered && !wingsShown
    readonly property bool islandShown: islandOnly || !notched || peeking || noticeUntil > 0 || !!flashed || approvalId !== "" || popover.opened && !popover.sideHistory
    onCoveredChanged: if (!covered) { if (openedByPush) mode = ""; peeking = false; openedByPush = false; noticeUntil = 0 }

    HoverHandler { id: tracker }
    readonly property bool atEdge: tracker.hovered && tracker.point.position.y < 2
        && Math.abs(tracker.point.position.x - width / 2) <= (lip.wanted ? lip.width / 2 : Math.max(120, activityGlass.width / 2))
    // KWin's own view of the pointer. A moving input mask can lose the Qt
    // enter event when the pointer arrives before the expanding pane.
    readonly property string pointerZone: layouts?.pointerZone ?? ""
    readonly property bool pointerGone: pointerZone !== "" && pointerZone !== "notch:" + outputName
        && (pointerZone !== "page:" + outputName || !popover.opened && !activityGlass.showsTrackCard)
    readonly property var compositorPointer: layouts?.pointerSnapshot ?? ({})
    readonly property bool compositorCursorKnown: typeof compositorPointer.output === "string"
        && Number.isFinite(compositorPointer.x) && Number.isFinite(compositorPointer.y)
    readonly property bool compositorOnOutput: compositorCursorKnown && compositorPointer.output === outputName
    readonly property real compositorX: compositorOnOutput ? compositorPointer.x * shell.width : -1
    readonly property real compositorY: compositorOnOutput ? compositorPointer.y * Screen.height : -1
    readonly property int cursorTolerance: 12
    function insideSurface(px, py, left, top, w, h, tolerance) {
        return h > 0 && w > 0 && px >= left - tolerance && px <= left + w + tolerance
            && py >= Math.max(0, top - tolerance) && py <= top + h + tolerance
    }
    readonly property bool nearNotificationCenter: rightHistoryOpened && tracker.hovered
        && tracker.point.position.x >= notificationCenter.x && tracker.point.position.x <= notificationCenter.x + notificationCenter.width
        && tracker.point.position.y >= notificationCenter.y && tracker.point.position.y <= notificationCenter.y + notificationCenter.height
    readonly property bool localInsideIsland: tracker.hovered && islandShown
        && insideSurface(tracker.point.position.x, tracker.point.position.y, activityGlass.x,
                         rail.y + activityGlass.y, activityGlass.width, activityGlass.height, 6)
    function compositorAtIsland(tolerance) {
        return compositorOnOutput && (
            islandShown && insideSurface(compositorX, compositorY, activityGlass.x,
                                        rail.y + activityGlass.y, activityGlass.width, activityGlass.height, tolerance)
            || lip.visible && insideSurface(compositorX, compositorY, lip.x, Math.max(0, lip.y),
                                            lip.width, lip.shownBottom - Math.max(0, lip.y), tolerance))
    }
    readonly property bool compositorInsideIsland: compositorAtIsland(cursorTolerance)
    // Compositor coordinates are authoritative when available; old/native
    // hosts without them retain the local hover and coarse-zone fallback.
    readonly property bool nearIsland: nearNotificationCenter
        || (compositorCursorKnown ? compositorInsideIsland : !pointerGone && (atEdge || onLip || localInsideIsland))
    // The generous hover edge only bridges the unfolding input mask. Once
    // a deliberate click has taken focus, a focus loss just outside the
    // actual panel must not be mistaken for an internal dialog.
    readonly property bool nearIslandForFocus: hadFocus && !openedByPush && compositorCursorKnown
        ? nearNotificationCenter || compositorAtIsland(0) : nearIsland
    onAtEdgeChanged: if (!atEdge) pushArmed = true
    onNearIslandChanged: if (nearIsland) leaveTimer.stop(); else { pushArmed = true; leaveTimer.restart() }
    // Focus lost with the pointer elsewhere means the user clicked something else. While the pointer
    // is still here, it was the panel itself that opened a window, such as a file dialog.
    readonly property bool keyboardWanted: mode !== "" && !openedByPush && !searchHandoffPending
    onKeyboardWantedChanged: {
        desktop.setKeyboardWanted?.(keyboardWanted)
        if (!keyboardWanted && active) focusReturn.restart()
    }
    Timer {
        id: focusReturn
        interval: 110
        // By now a window opened from the page has taken the focus itself.
        onTriggered: if (!shell.keyboardWanted && !shell.searchHandoffPending && shell.active) shell.layouts.returnFocus?.()
    }
    onActiveChanged: {
        if (active) {
            hadFocus = true
            desktop.shareKeyboard?.()
        }
        else if (mode !== "" && !searchHandoffPending && !nearIslandForFocus)
            mode = ""
    }
    // A page can be open while another program has the keyboard: opened by leaning on the edge, or because that
    // program took the focus while the pointer was here. Escape must still close the page instead of reaching the
    // program, and the page may not stay behind once the pointer has left.
    readonly property bool strayed: !gameMode && mode !== "" && !searchHandoffPending && !active && Qt.application.state !== Qt.ApplicationActive
    property bool hadFocus: false
    onStrayedChanged: if (strayed) guardTimer.restart(); else { guardTimer.stop(); desktop.guardEscape?.(false) }
    Timer { id: guardTimer; interval: 180; onTriggered: if (shell.strayed) desktop.guardEscape?.(true) }
    function escapePressed() {
        if (mode === "appearance" && pane.item?.clearSearch?.()) return
        mode = ""; peeking = false; openedByPush = false
    }
    Timer {
        // A page that waits for its first focus gets longer; a busy KWin hands it over late.
        interval: shell.keyboardWanted && !shell.hadFocus ? 1600 : Math.max(300, Look.get("leaveDelay"))
        running: shell.strayed && !shell.nearIslandForFocus
        onTriggered: if (!shell.nearIslandForFocus) shell.mode = ""
    }
    Timer {
        // Still without focus: asked for once more. With it already: the exclusive hold is given up, or no click
        // elsewhere could end it.
        interval: 400
        running: shell.keyboardWanted
        onTriggered: {
            if (shell.active) desktop.shareKeyboard?.()
            else if (Qt.application.state !== Qt.ApplicationActive) { desktop.setKeyboardWanted?.(false); askAgain.restart() }
        }
    }
    Timer { id: askAgain; interval: 70; onTriggered: if (shell.keyboardWanted && !shell.active) desktop.setKeyboardWanted?.(true) }
    // A deliberate click keeps the page open until focus leaves. The native
    // window also calls this on an actual in-mask button press, so a child
    // MouseArea consuming a click cannot leave a page in hover-only mode.
    function pinHoverPage() {
        pushArmed = false
        if (openedByPush && mode !== "") openedByPush = false
    }
    PointHandler {
        acceptedButtons: Qt.AllButtons
        onActiveChanged: if (active) shell.pinHoverPage()
    }
    // Replace the hidden reveal lip (not the regular island) with a compact
    // time/date capsule. Its measured geometry also defines its input region.
    Rectangle {
        id: lip
        objectName: "notchLip"
        readonly property bool shown: shell.notched && !shell.islandShown
        readonly property bool wanted: shown && Look.get("lip") && !shell.overlaid
        // A genuine fullscreen output retains its old unobtrusive sliver;
        // a normal maximized desktop gets the clock/date capsule.
        readonly property bool clockMode: !shell.fullscreenHere
        readonly property int padding: 10
        readonly property int gap: 8
        readonly property real shownWidth: Math.ceil(lipTimeWidth.advanceWidth) + gap + Math.ceil(lipDateWidth.advanceWidth) + 2 * padding
        readonly property real shownBottom: Math.max(0, Math.min(shell.height, y + height))
        x: Math.round((shell.width - width) / 2)
        y: wanted ? -1 : -height - 2
        width: Math.min(shell.width, clockMode ? Math.max(Look.get("lipWidth"), shownWidth) : Look.get("lipWidth"))
        height: clockMode ? Math.max(23, Math.ceil(Math.max(lipTimeFont.height, lipDateFont.height) + 7)) : 7
        radius: clockMode ? Look.corner(10) : 5
        topLeftRadius: 0
        topRightRadius: 0
        color: Look.ground
        border.color: Qt.tint("#5cffffff", Qt.alpha(tone, 0.55 * Math.min(1, shell.glow)))
        readonly property color tone: activityGlass.glowColor
        // Font and intrinsic widths are independent from the rendered text,
        // so the date fallback cannot feed implicit Text geometry into itself.
        FontMetrics {
            id: lipTimeFont
            font { family: shell.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold; features: ({ "tnum": 1 }) }
        }
        FontMetrics {
            id: lipDateFont
            font { family: shell.typeface; pixelSize: Look.type(11); weight: Font.Normal }
        }
        TextMetrics { id: lipTimeWidth; text: shell.timeText(); font: lipTimeFont.font }
        TextMetrics { id: lipDateWidth; text: shell.shortDateText; font: lipDateFont.font }
        readonly property real dateRoom: Math.max(0, width - 2 * padding - gap - Math.ceil(lipTimeWidth.advanceWidth))
        Row {
            anchors.centerIn: parent
            spacing: lip.gap
            // The reveal target carries no clock text into the moving island.
            // Keep only the existing background/edge animation and hitbox.
            visible: lip.clockMode && lip.wanted
            // Hide immediately on reveal; fade back in as the closed capsule returns.
            opacity: lip.wanted ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: shell.motionDisabled ? 0 : Look.time(220); easing.type: Easing.OutCubic }
            }
            Text {
                id: lipTime
                objectName: "notchLipTime"
                text: shell.timeText()
                color: shell.ink
                width: Math.min(Math.ceil(lipTimeWidth.advanceWidth), Math.max(0, lip.width - 2 * lip.padding))
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
                font: lipTimeFont.font
            }
            Text {
                id: lipDate
                objectName: "notchLipDate"
                text: shell.shortDateText
                color: shell.muted
                width: Math.min(Math.ceil(lipDateWidth.advanceWidth), lip.dateRoom)
                visible: width > 0
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
                font: lipDateFont.font
            }
        }
        Halo {
            tone: lip.tone
            cornerRadius: lip.radius
            attached: true
            strength: shell.glow * ((lip.clockMode ? 0.35 : 0.9) + activityGlass.glowBoost * 0.6)
            spread: 9
        }
        visible: Look.get("lip") && !shell.overlaid && y > -height - 1
        Behavior on y { NumberAnimation { duration: shell.motionDisabled ? 0 : Look.time(210); easing.type: Easing.OutCubic } }
        onYChanged: Qt.callLater(shell.refreshRegions)
        onWidthChanged: Qt.callLater(shell.refreshRegions)
        onHeightChanged: Qt.callLater(shell.refreshRegions)
        onVisibleChanged: Qt.callLater(shell.refreshRegions)
    }
    readonly property bool onLip: tracker.hovered && lip.wanted && lip.visible
        && tracker.point.position.y >= Math.max(0, lip.y) && tracker.point.position.y < lip.shownBottom
        && tracker.point.position.x >= lip.x && tracker.point.position.x < lip.x + lip.width
    // Keep the original edge click destination until the unfolding header
    // takes over. A hover may begin the animation before a click is delivered.
    MouseArea {
        readonly property bool capsule: lip.visible && lip.shownBottom > Math.max(0, lip.y)
        x: capsule ? lip.x : shell.width / 2 - 120
        y: capsule ? Math.max(0, lip.y) : 0
        width: capsule ? lip.width : 240
        height: capsule ? Math.max(0, lip.shownBottom - y) : 2
        z: -1
        enabled: shell.notched && shell.mode === "" && !shell.overlaid
        onClicked: {
            shell.peeking = true
            activityGlass.activate()
        }
    }
    Timer {
        interval: Look.get("peekDelay")
        running: shell.notched && (shell.atEdge || shell.onLip) && !shell.peeking
        onTriggered: {
            const direct = lip.wanted && lip.clockMode && shell.pushArmed && shell.mode === ""
                && activityGlass.idleForHover
            if (direct) {
                // An idle clock goes straight to the selected landing page. Do
                // not activate a captured file, alert action or another service.
                shell.pushArmed = false
                shell.openedByPush = true
                shell.openIdleIsland()
                shell.openedByPush = shell.mode !== ""
            }
            shell.peeking = true
        }
    }
    Timer {
        // Retain the shorter idle reveal on the old two-pixel edge. A real
        // activity is offered a compact preview first, even on this edge.
        interval: 520
        running: shell.notched && shell.peeking && shell.atEdge && shell.pushArmed && shell.mode === ""
            && (!lip.clockMode || !Look.get("lip")) && activityGlass.idleForHover
        onTriggered: shell.openActivityHover()
    }
    // Any real activity gets the same deliberate dwell on a visible rail
    // or on a notch preview. On the ordinary idle rail a shorter delay is
    // enough; transient pointer crossings still do not open a page. The
    // covered idle clock/sliver retains its direct reveal above.
    // Hover never dispatches click actions or seizes the keyboard.
    Timer {
        id: activityHoverDwell
        interval: activityGlass.idleForHover ? Math.max(220, Look.get("peekDelay")) : 1500
        readonly property bool allowed: shell.islandShown && shell.nearIsland && shell.pushArmed
            && shell.mode === "" && !shell.gameMode && !shell.approvalId && !shell.rightHistoryOpened
            && !shell.presentationMode && !shell.overlaid && (!activityGlass.idleForHover || !shell.notched)
        running: allowed
        onTriggered: if (allowed) shell.openActivityHover()
    }
    Timer {
        id: leaveTimer
        interval: Look.get("leaveDelay")
        onTriggered: {
            // Mask/geometry updates can arrive in the same event-loop turn.
            if (shell.nearIsland) return
            shell.peeking = false
            if (shell.openedByPush) shell.mode = ""
        }
    }
    // Brief messages take over the island's header: volume, brightness, devices and finished work.
    property var flashed: null
    readonly property var alertFeed: typeof prizmaDesktopFeed === "undefined" ? null : prizmaDesktopFeed
    readonly property alias mailActivity: mailActivityModel
    property int mailViewGeneration: 0
    readonly property bool mailPrivacyBlocked: mailActivityModel.blocked
    readonly property var visibleDesktopNotices: NoticePrivacy.visibleRows(alertFeed?.history, clearedHistoryAt, mailPrivacyBlocked, presentationMode)
        .map(row => NoticePrivacy.sourceGroup(row.source) ? Object.assign({}, row, {mailGeneration: mailViewGeneration}) : row)
    // Prizma history only, not OS notifications or live prompt activity. The
    // primary rail owns an in-memory set of exact completion IDs + expiry times.
    property var historySnoozes: []
    readonly property bool snoozeBlocked: safeMode || presentationMode || tools?.clipboardPrivate !== false || tools?.presentationMode !== false
    readonly property var snoozableHistory: snoozeBlocked ? [] : Array.from(promptNotifications?.history ?? [])
        .filter(row => row.at > clearedHistoryAt && NotificationFilters.completionEligible(row))
    readonly property var activeHistorySnoozes: snoozeBlocked ? [] : mirror ? primary.activeHistorySnoozes : historySnoozes
    onSnoozableHistoryChanged: pruneHistorySnoozes(Date.now())
    onSnoozeBlockedChanged: if (snoozeBlocked && !mirror) { historySnoozes = []; historyReadEntries = [] }
    onClearedHistoryAtChanged: if (!mirror) { historySnoozes = []; historyReadEntries = [] }
    function changeHistorySnooze(row, restore) {
        if (snoozeBlocked) return false
        if (mirror) return primary.changeHistorySnooze(row, restore)
        const now = Date.now()
        clock = new Date(now)
        const result = restore ? NotificationFilters.restoreCompletion(historySnoozes, snoozableHistory, row, now)
            : NotificationFilters.snoozeCompletion(historySnoozes, snoozableHistory, row, now)
        if (!result) return false
        historySnoozes = result
        return true
    }
    function pruneHistorySnoozes(now) {
        if (mirror || !historySnoozes?.length) return
        const next = snoozeBlocked ? [] : NotificationFilters.activeSnoozes(historySnoozes, snoozableHistory, now)
        if (next.length !== historySnoozes.length) historySnoozes = next
    }

    // A read marker is local to this Prizma session. Only exact, currently
    // observed completed prompt events participate; desktop/approval status
    // and provider/OS read state are not inferred or modified.
    property var historyReadEntries: []
    readonly property var readableHistory: snoozeBlocked ? [] : Array.from(promptNotifications?.history ?? [])
        .filter(row => row.at > clearedHistoryAt)
    readonly property var activeHistoryReads: snoozeBlocked ? [] : mirror ? primary.activeHistoryReads : historyReadEntries
    readonly property var unreadHistoryReplies: snoozeBlocked ? [] : NotificationFilters.unreadReplies(readableHistory,
        activeHistoryReads, activeHistorySnoozes)
    onReadableHistoryChanged: if (!mirror && historyReadEntries?.length) {
        const next = NotificationFilters.pruneRead(historyReadEntries, readableHistory)
        if (next.length !== historyReadEntries.length) historyReadEntries = next
    }
    function markHistoryRead(rows) {
        if (snoozeBlocked || !sessionHistory || mode !== "sessions") return false
        if (mirror) return primary.commitHistoryRead(rows)
        return commitHistoryRead(rows)
    }
    function commitHistoryRead(rows) {
        if (snoozeBlocked || mirror) return false
        const next = NotificationFilters.markRead(historyReadEntries, readableHistory, rows, activeHistorySnoozes)
        if (!next) return false
        historyReadEntries = next
        return true
    }

    function allowDesktopNotice(notice) { return NoticePrivacy.allowed(notice, mailPrivacyBlocked, presentationMode) }
    function currentDesktopNotice(notice) {
        if (NoticePrivacy.sourceGroup(notice?.source) && notice?.mailGeneration !== mailViewGeneration) return null
        return allowDesktopNotice(notice) ? NoticePrivacy.currentReceipt(visibleDesktopNotices, notice) : null
    }
    function openDesktopNotice(notice) {
        return NoticePrivacy.openReceipt(alertFeed, currentDesktopNotice(notice))
    }
    function copyDesktopNoticeCode(notice) {
        const current = currentDesktopNotice(notice)
        if (!current || !notice.code || NoticePrivacy.codeFor(current) !== notice.code || typeof clips?.copy !== "function") return false
        clips.copy(notice.code)
        return true
    }
    onVisibleDesktopNoticesChanged: {
        if (flashed?.target === "alert" && !currentDesktopNotice(flashed)) {
            flashed = null
            flashTimer.stop()
        }
    }
    onMailPrivacyBlockedChanged: {
        ++mailViewGeneration
        if (mailPrivacyBlocked && flashed?.target === "alert" && NoticePrivacy.sourceGroup(flashed.source)) {
            flashed = null
            flashTimer.stop()
        }
    }
    MailActivityState {
        id: mailActivityModel
        feed: shell.alertFeed
        blocked: shell.presentationMode || shell.safeMode || shell.tools?.clipboardPrivate === true
        clearedAt: shell.clearedHistoryAt
    }
    Connections {
        target: shell.alertFeed
        ignoreUnknownSignals: true
        property string lastReceipt: ""
        function onHistoryChanged() {
            const n = shell.alertFeed?.history?.[0]
            const receipt = NoticePrivacy.receiptKey(n)
            if (!receipt || receipt === lastReceipt) return
            lastReceipt = receipt
            if (n.current === false || !Look.get("islandAlerts") || !shell.allowDesktopNotice(n) || shell.focusQuiet || shell.gameMode
                || shell.mode || shell.flashed?.urgent || Math.abs(Date.now() - Number(n.at || 0)) > 8000) return
            const code = NoticePrivacy.codeFor(n)
            // Keep codes out of the visible title and never touch the clipboard without a click.
            shell.flash(code ? "clipboard" : "bell", code ? Language.text("Giriş kodu") :
                [n.source, n.summary].filter(Boolean).join(" · ").slice(0, 100), -1, "#b6b1ff", 4200,
                {target: "alert", id: n.id, receipt: n.receipt ?? "", source: n.source, at: n.at,
                    mailGeneration: shell.mailViewGeneration, code: code || "", action: code ? Language.text("Kopyala") : ""})
        }
    }
    function flash(symbol, text, value, tone, duration, extra) {
        // In a game only what the player just did, such as turning the volume, is worth the space.
        if (!(value >= 0) && (presentationMode || gameMode && !extra?.urgent)) return
        // Nothing covers the sign that the microphone is on.
        if (dictation?.stage === "listening" && extra?.target !== "dictation") return
        flashed = Object.assign({ symbol, text: String(text ?? "").replace(/\s+/g, " ").trim(), value: value ?? -1, tone: tone ?? "" }, extra ?? {})
        flashTimer.interval = extra?.target === "dictation" ? duration : Math.round((duration ?? 2600) * Look.get("messages") / 100)
        flashTimer.restart()
    }
    Timer {
        id: flashTimer
        // The track card has buttons, so it waits for the pointer to leave.
        onTriggered: {
            if (activityGlass.showsTrackCard && shell.nearIsland) { interval = 1200; restart() }
            else shell.flashed = null
        }
    }
    readonly property var osd: typeof prizmaOsd === "undefined" ? null : prizmaOsd
    readonly property var jobSource: typeof prizmaJobs === "undefined" ? null : prizmaJobs
    readonly property var jobs: presentationMode ? [] : jobSource?.jobs ?? []
    readonly property var limitSource: typeof prizmaLimits === "undefined" ? null : prizmaLimits
    readonly property var limits: limitSource?.limits ?? []
    readonly property var studio: typeof prizmaDeviceStudio === "undefined" ? null : prizmaDeviceStudio

    function showVolume(level, silent) {
        flash(silent || level === 0 ? "muted" : "volume", silent ? Language.text("Ses kapalı") : "",
            silent ? 0 : level, silent ? "#ffad9d" : "", 1050, { volumeLevel: true })
    }
    function osdSymbol(icon) {
        if (/mic/.test(icon)) return /mute/.test(icon) ? "mic-muted" : "microphone"
        if (/mute/.test(icon)) return "muted"
        for (const [pattern, symbol] of [[/audio|volume/, "volume"], [/bright|redshift/, "sun"], [/bluetooth/, "bluetooth"],
                [/wireless|wifi|wwan/, "wifi"], [/battery|power|speedometer/, "battery"], [/keyboard/, "editor"],
                [/desktop|activit/, "layouts"], [/touchpad|input/, "windows"]]) {
            if (pattern.test(icon)) return symbol
        }
        return "spark"
    }
    Connections {
        target: shell.osd
        ignoreUnknownSignals: true
        function onProgress(icon, value, maximum, text) {
            if (!shell.osd.replacesDesktop) return
            const symbol = shell.osdSymbol(icon)
            if (symbol === "volume" || symbol === "muted") {
                shell.showVolume(value, symbol === "muted")
                return
            }
            shell.flash(symbol, text, maximum > 0 ? 100 * value / maximum : 0, "", 1500)
        }
        function onMessage(icon, text) {
            if (shell.osd.replacesDesktop)
                shell.flash(shell.osdSymbol(icon), text)
        }
    }
    Connections {
        target: shell.jobSource
        ignoreUnknownSignals: true
        function onFinished(job) {
            shell.flash(job.success ? "check" : "close", job.title + " · "
                + (job.success ? Language.text("bitti") : job.error || Language.text("tamamlanamadı")), -1,
                job.success ? "#a5edc5" : "#ffad9d", job.error ? 12000 : 5000, { app: shell.jobApp(job), target: job.error ? "error" : "", error: job.error ?? "" })
        }
    }
    function jobApp(job) {
        return /^Blender/.test(job?.title ?? "") ? "blender" : /^Godot/.test(job?.title ?? "") ? "godot"
            : (job?.id ?? "").startsWith("launcher:") ? job.id.split("/").pop().replace(/\.desktop$/, "")
            : (job?.id ?? "").startsWith("job:") ? "org.kde.dolphin" : ""
    }
    readonly property string outputDevice: {
        const audio = studio?.audio ?? {}
        return (audio.outputs ?? []).find(device => device.name === audio.output)?.label ?? ""
    }
    property string lastOutputDevice: ""
    onOutputDeviceChanged: {
        if (outputDevice && lastOutputDevice && outputDevice !== lastOutputDevice)
            flash(/head|kulak|buds|airpod/i.test(outputDevice) ? "headphones" : "volume", outputDevice, -1, "", 3200)
        if (outputDevice) lastOutputDevice = outputDevice
    }
    property int batteryWarned: 101
    readonly property bool charging: metrics.charging === true
    onChargingChanged: if (charging) batteryWarned = 101
    onBatteryPercentChanged: {
        const level = batteryPercent <= 5 ? 5 : batteryPercent <= 10 ? 10 : batteryPercent <= 20 ? 20 : 101
        if (batteryPercent >= 0 && !charging && level < batteryWarned && (!nativeShell || metrics.batteryState === "discharging")) {
            flash("battery", Language.text("Pil azaldı"), batteryPercent, "#ffad9d", 5000)
            if (!mirror && !presentationMode) nativeHub?.post(Language.text("Pil azaldı"), batteryPercent + "%", "battery")
        }
        batteryWarned = charging ? 101 : level
    }
    // Warn once at 80 and once at 95 percent of each limit window.
    property var limitWarnings: ({})
    onLimitsChanged: {
        const warned = ({})
        for (const row of limits) {
            for (const window of row.windows) {
                const key = JSON.stringify([row.source, window.label, window.minutes, window.resetsAt])
                const level = window.used >= 95 ? 2 : window.used >= 80 ? 1 : 0
                if (!presentationMode && level > (limitWarnings[key] ?? 0))
                    flash("tokens", row.source + " · " + limitName(window), window.used, level > 1 ? "#ffad9d" : "#f2c583", 6000)
                warned[key] = Math.max(level, limitWarnings[key] ?? 0)
            }
        }
        limitWarnings = warned
    }
    function limitName(window) {
        if (window.custom && window.label) return window.label
        return window.minutes >= 1440 ? Language.text("haftalık") : window.minutes > 0
            ? Language.text("%1 saatlik").arg(Math.round(window.minutes / 60)) : window.label
    }
    function limitFor(source) {
        const windows = limits.find(row => row.source === source)?.windows ?? []
        return windows.reduce((highest, window) => Math.max(highest, window.used), -1)
    }
    function resetText(at) {
        if (!(at > 0)) return Language.text("Reset zamanı bilinmiyor")
        if (at <= clock.getTime()) return Language.text("Reset bekleniyor")
        const minutes = Math.max(0, Math.round((at - clock.getTime()) / 60000))
        return minutes < 60 ? Language.text("%1 dk sonra").arg(minutes)
            : minutes < 1440 ? Language.text("%1 sa %2 dk sonra").arg(Math.floor(minutes / 60)).arg(minutes % 60)
            : Language.locale().toString(new Date(at), "ddd d MMM HH:mm")
    }

    readonly property var approvalSource: typeof prizmaApprovals === "undefined" ? null : prizmaApprovals
    readonly property var approvals: presentationMode || (focusQuiet && !focusApprovals) ? [] : approvalSource?.pending ?? []
    readonly property string approvalId: approvals[0]?.id ?? ""
    onApprovalIdChanged: {
        if (!approvalId) {
            if (mode === "approval") mode = ""
        } else if (mode === "" && !gameMode) {
            showApproval()
        }
    }

    readonly property var sensors: typeof prizmaSensors === "undefined" ? null : prizmaSensors
    readonly property var processMonitor: typeof prizmaProcesses === "undefined" ? null : prizmaProcesses
    readonly property var notes: typeof prizmaNotes === "undefined" ? null : prizmaNotes
    readonly property var screenTools: typeof prizmaScreenTools === "undefined" ? null : prizmaScreenTools
    readonly property bool screenToolsAllowed: !!screenTools && !safeMode && !presentationMode
        && tools?.clipboardPrivate === false && tools?.presentationMode === false
    onScreenToolsAllowedChanged: if (!screenToolsAllowed) {
        screenAction.stop()
        cancelCodeRead()
        codeText = ""
        if (flashed?.target === "screen-result") flashed = null
        if (mode === "code") mode = ""
    }
    readonly property var updates: typeof prizmaUpdates === "undefined" ? null : prizmaUpdates
    readonly property var emoji: typeof prizmaEmoji === "undefined" ? null : prizmaEmoji
    readonly property var live: typeof prizmaLive === "undefined" ? null : prizmaLive
    readonly property var shots: typeof prizmaShots === "undefined" ? null : prizmaShots
    Connections {
        target: shell.shots
        function onCaptureFailed(reason) {
            const messages = {
                permission: Language.text("Sistem Ayarları > Gizlilik ve Güvenlik > Ekran Kaydı iznini kontrol et."),
                unavailable: Language.text("Ekran görüntüsü alınamadı."),
                storage: Language.text("Geçici görüntü kaydedilemedi."),
                limit: Language.text("20 geçici görüntü sınırı doldu. Görüntüleri temizle."),
                unsupported: Language.text("Sistem ekran görüntüsü aracını kullan")
            }
            shell.flash("camera", messages[reason] ?? Language.text("Ekran görüntüsü alınamadı."), -1, "#ffad9d", 6000)
        }
    }
    readonly property var lyrics: typeof prizmaLyrics === "undefined" ? null : prizmaLyrics
    readonly property bool song: session.media?.available === true && isMusic(session.media)
    // The words are fetched only while there is a place that shows them.
    readonly property bool lyricsWanted: !!lyrics && song && !presentationMode && (lyricsInIsland || lyricsShown && mode === "activity")
    readonly property string lyricsFor: lyricsWanted ? [session.media.title ?? "", session.media.artist ?? "", Math.round((session.media.duration ?? 0) / 1000)].join("\n") : ""
    onLyricsForChanged: {
        if (!lyricsFor) return
        const [title, artist, seconds] = lyricsFor.split("\n")
        lyrics.want(title, artist, seconds * 1000)
    }
    readonly property var lyricLines: lyricsWanted ? Array.from(lyrics.lines) : []
    readonly property bool lyricsTimed: lyricsWanted && lyrics.state === "ready"
    property int lyricIndex: -1
    readonly property string lyricLine: lyricsTimed ? lyricLines[lyricIndex]?.text ?? "" : ""
    onLyricLinesChanged: followLyrics()
    onLyricsTimedChanged: followLyrics()
    function mediaNow() {
        const media = session.media ?? {}
        if (!(media.position >= 0)) return -1
        return media.position + (media.playing && media.sampledAt ? Math.max(0, Date.now() - media.sampledAt) * (media.rate ?? 1) : 0)
    }
    // Wakes when the next line begins rather than looking all the time.
    function followLyrics() {
        lyricTimer.stop()
        const now = mediaNow()
        if (!lyricsTimed || now < 0) { lyricIndex = -1; return }
        let index = -1
        while (index + 1 < lyricLines.length && lyricLines[index + 1].at <= now + 60) index++
        lyricIndex = index
        const next = lyricLines[index + 1]
        if (!next || !session.media.playing) return
        lyricTimer.interval = Math.max(30, Math.min(5000, (next.at - now) / (session.media.rate || 1)))
        lyricTimer.start()
    }
    Timer { id: lyricTimer; onTriggered: shell.followLyrics() }
    Connections { target: shell.lyricsTimed ? shell.session : null; function onMediaChanged() { shell.followLyrics() } ignoreUnknownSignals: true }
    function openEmoji() { if (!presentationMode && emoji) toggle("emoji", true) }
    function openGame() { toggle("game", true) }
    function snip() { if (!presentationMode && tools?.captureAvailable && !tools.captureBusy) { mode = ""; tools.captureScreenshot(true) } }
    function toggleFavoriteEmoji(text) {
        if (!emojiFavoritesAllowed || mode !== "emoji") return false
        const next = EmojiFavorites.toggle(favoriteEmojiStore, text, value => emoji.exact(value))
        if (next === null || next === favoriteEmojiStore) return false
        favoriteEmojiStore = next
        return true
    }
    function resetFavoriteEmoji() {
        if (!emojiFavoritesAllowed || mode !== "emoji" || EmojiFavorites.decode(favoriteEmojiStore) !== null) return false
        favoriteEmojiStore = "[]"
        return true
    }
    function useEmoji(text) {
        if (presentationMode || mode !== "emoji") return
        const lookup = typeof emoji?.exact === "function" ? value => emoji.exact(value) : null
        if (!EmojiFavorites.eligibleText(text) || (lookup && !EmojiFavorites.catalogEntry(text,lookup))) return
        if (emojiHistoryAllowed)
            recentEmoji = [text].concat(EmojiFavorites.recentEntries(recentEmoji,lookup)
                .map(row => row.text).filter(entry => entry !== text)).slice(0,27)
        mode = ""
        clips?.insert(text)
    }
    readonly property string lockWeather: overview?.weather?.temperature === undefined ? "" : Math.round(overview.weather.temperature) + "° " + (overview.weather.city ?? "")
    onLockWeatherChanged: sendLockWeather()
    function sendLockWeather() { if (!mirror) live?.setWeather(lockWeather, language === "en") }
    Connections {
        target: shell.mirror ? null : shell.live
        function onFailed() { shell.flash("picture", Language.text("Plasma duvar kâğıdını değiştiremedi."), -1, "#ffad9d", 5000) }
    }
    readonly property var translator: typeof prizmaTranslator === "undefined" ? null : prizmaTranslator
    function openTranslate() {
        if (presentationMode || !translator) return
        translator.translateSelection()
        // Opened anew, so a second press shows the text marked now.
        mode = ""
        mode = "translate"
    }
    function offerTour() {
        // A first-run offer is optional. Never grab focus over any
        // fullscreen window (including unknown games on another output).
        if (tourSeen || mode !== "" || presentationMode || gameMode || safeMode
                || Array.from(layouts?.fullscreenOutputs ?? []).length > 0) return
        tourSeen = true
        mode = "tour"
    }
    function openNotes() { if (!presentationMode && notes) toggle("notes", true) }
    // The page folds away first; it must not be in the picture or under the pointer.
    function pickColor() {
        if (!screenToolsAllowed) return
        mode = ""; cancelCodeRead(); screenAction.what = "color"; screenAction.restart()
    }
    function copyScreenText() {
        if (!screenToolsAllowed) return
        mode = ""; cancelCodeRead(); screenAction.what = "text"; screenAction.restart()
    }
    Timer {
        id: screenAction
        property string what: ""
        interval: 380
        onTriggered: {
            if (!shell.screenToolsAllowed || shell.mode !== "") return
            if (what === "color") shell.screenTools.pickColor()
            else if (what === "code" && shell.codeReadRequest) shell.screenTools.readCode(shell.codeReadRequest)
            else if (what === "text") shell.screenTools.copyText()
        }
    }
    Connections {
        target: shell.screenTools
        ignoreUnknownSignals: true
        function onColorCopied(color) {
            if (shell.screenToolsAllowed) shell.flash("dropper", Language.text("%1 kopyalandı").arg(color), -1, color, 4000, { urgent: true, target: "screen-result" })
        }
        function onCodeRead(request, text) {
            if (shell.mirror || !shell.screenToolsAllowed || shell.mode !== "" || !shell.codeReadRequest || request !== shell.codeReadRequest) return
            shell.codeReadRequest = ""
            shell.flash("scan", Language.text("Karekod okundu"), -1, "#a5edc5", 4000, { urgent: true, target: "screen-result" })
            shell.openCode(text)
        }
        function onTextCopied(text) {
            if (shell.screenToolsAllowed) shell.flash("scan", Language.text("Yazı kopyalandı") + " · " + text, -1, "#a5edc5", 4000, { urgent: true, target: "screen-result" })
        }
        function onFailed(reason) {
            if (!shell.screenToolsAllowed) return
            shell.flash("scan", reason === "code" ? Language.text("Orada karekod bulunamadı") : reason === "empty" ? Language.text("Orada yazı bulunamadı") : reason === "language"
                ? Language.text("Yazı tanıma dil dosyaları eksik") : Language.text("Yazı okunamadı"), -1, "#ffad9d", 4000, { urgent: true })
        }
    }
    readonly property var planner: typeof prizmaPlanner === "undefined" ? null : prizmaPlanner
    readonly property var plannerEvents: Array.from(planner?.events ?? [])
    readonly property double minute: Math.floor(clock.getTime() / 60000) * 60000
    // The meeting of the moment stays listed for ten minutes after it began.
    readonly property var nextEvent: plannerEvents.find(event => eventStart(event) >= minute - 600000
        && event.date <= Qt.formatDate(new Date(minute), "yyyy-MM-dd")) ?? null
    property var reminded: ({})
    onMinuteChanged: remindEvents()
    onPlannerEventsChanged: {
        // A reviewed manual event may be rescheduled, renamed, removed or
        // have its link changed. Never keep an outdated actionable flash.
        if (flashed?.target === "event" && !plannerEvents.some(event => eventNoticeStamp(event) === flashed.eventStamp))
            flashed = null
        remindEvents()
    }
    function eventStart(event) {
        // All-day entries live in the day view, not the timed meeting countdown.
        if (event.allDay) return NaN
        return event.at || new Date(event.date + "T" + event.time + ":00").getTime()
    }
    function eventNoticeStamp(event) {
        return JSON.stringify([event.id,eventStart(event),event.title,event.link ?? "",event.kind ?? "",!!event.allDay])
    }
    function remindEvents() {
        // Held back, not lost: the next minute tries again.
        if (presentationMode || flashed?.target === "event") return
        for (const event of plannerEvents) {
            if (event.kind === "reminder" || event.allDay) continue
            const start = eventStart(event)
            if (!Number.isFinite(start)) continue
            const left = Math.round((start - minute) / 60000)
            if (left > 5 || left < -1) continue
            const key = event.id + ":" + start + (left > 0 ? ":soon" : ":now")
            if (reminded[key]) continue
            reminded[key] = true
            flash("calendar", (left > 0 ? Language.text("%1 dk sonra").arg(left) : Language.text("Şimdi")) + " · " + event.title,
                -1, "#ffd39a", 15000, { target: "event", event: event.id, eventStamp: eventNoticeStamp(event), urgent: true, action: event.link ? Language.text("Katıl") : "" })
            if (!mirror) nativeHub?.post(left > 0 ? Language.text("%1 dk sonra").arg(left) : Language.text("Şimdi"), event.title, "calendar")
            return
        }
    }
    readonly property var reminders: plannerEvents.filter(event => event.kind === "reminder")
    // Reminders missed while the computer was off are shown as soon as it is back.
    function checkReminders(now) {
        if (presentationMode || flashed?.target === "reminder") return
        const due = reminders.find(event => event.at <= now && !reminded[event.id])
        if (!due) return
        reminded[due.id] = true
        flash("timer", (now - due.at > 120000 ? due.time + " · " : "") + due.title, -1, "#ffd39a", 45000,
            { target: "reminder", urgent: true, action: Language.text("Tamam") })
        if (mirror) return
        session.notifyReminder?.(due.title)
        nativeHub?.post(Language.text("Hatırlatma"), due.title, "calendar")
        remindersDone.ids.push(due.id)
        remindersDone.restart()
    }
    // Removed a little later, so that the rails of the other displays have shown it too.
    Timer {
        id: remindersDone
        property var ids: []
        interval: 4000
        onTriggered: { for (const id of ids.splice(0)) shell.planner?.removeEvent(id) }
    }
    function addReminder(at, text) {
        if (!planner?.addReminder(at, text)) { report(Language.text("Hatırlatma eklenemedi.")); return }
        mode = ""
        flash("timer", momentText(at) + " · " + text, -1, "#a5edc5", 3000)
    }
    function momentText(at) {
        const days = Math.round((new Date(at).setHours(0, 0, 0, 0) - new Date(clock).setHours(0, 0, 0, 0)) / 86400000)
        const time = timeText(new Date(at))
        return days === 0 ? time : days === 1 ? Language.text("Yarın %1").arg(time) : Language.locale().toString(new Date(at), "d MMM ddd ") + time
    }

    // Per-process names are optional details, unlike aggregate system readings.
    readonly property bool memoryDetailsAllowed: !safeMode && !presentationMode && tools?.clipboardPrivate !== true
    property double memoryReadAskedAt: -1
    onMemoryDetailsAllowedChanged: if (!memoryDetailsAllowed) {
        memoryReadAskedAt = -1
        if (flashed?.memoryAppDetail) flashed = null
    }
    // Each trouble is announced once and again only after it has clearly passed.
    property var troubles: ({})
    onMetricsChanged: {
        metricsPast = metricsPast.slice(-23).concat([{ cpu: metrics.cpu ?? 0, gpu: Math.max(0, metrics.gpu ?? 0), memory: metrics.memory ?? 0 }])
        if (systemWarnings) checkSystem(metrics, Date.now())
        coolDown(metrics, Date.now())
    }
    // Too hot for half a minute: the saving profile until it has been cool for two, then the one from before. Kept in
    // the settings, so that a restart in between does not forget it. Whoever picks another profile meanwhile is right.
    property double hotSince: 0
    property double coolSince: 0
    property double coolAt: 0
    property bool coolRefused: false
    property double profileAskedAt: 0
    function coolDown(m, now) {
        // Without a reading nothing is known, least of all that it has cooled.
        if (mirror || !(m.cpuTemp >= 0 || m.ramTemp >= 0)) return
        const profile = session.devices?.powerProfile ?? ""
        const back = message => {
            session.setPowerProfile(coolFrom)
            coolFrom = ""
            hotSince = 0
            if (message) flash("check", message, -1, "#a5edc5", 5000, { target: "system", part: "ram" })
        }
        const hot = m.ramLimit > 0 && m.ramTemp >= m.ramLimit || m.cpuTemp >= 96
        // The profile is read only on demand, and it may have been changed elsewhere.
        if ((autoCool && hot || coolFrom !== "") && Math.abs(now - profileAskedAt) >= 12000) {
            profileAskedAt = now
            session.refreshDevices?.()
        }
        const cool = !(m.ramLimit > 0 && m.ramTemp > m.ramLimit - 4) && !(m.cpuTemp >= 80)
        if (coolFrom === "") {
            if (cool) coolRefused = false
            hotSince = hot ? hotSince || now : 0
            // A game is not slowed down behind the player's back; there the warning has to do.
            if (!autoCool || !hot || now - hotSince < 30000 || gameMode || coolRefused || !["balanced", "performance"].includes(profile)
                || !Array.from(session.devices?.powerProfiles ?? []).includes("power-saver")) return
            coolFrom = profile
            coolAt = now
            coolSince = 0
            session.setPowerProfile("power-saver")
            flash("heat", Language.text("Isındı, Tasarruf'a geçildi"), -1, "#f2c583", 6000, { target: "system", part: m.cpuTemp >= 96 ? "cpu" : "ram" })
            return
        }
        if (profile && profile !== "power-saver" && now - coolAt > 15000) {
            coolFrom = ""
            coolRefused = true
            return
        }
        if (!autoCool || gameMode) return back("")
        coolSince = cool ? coolSince || now : 0
        if (coolSince && now - coolSince >= 120000)
            back(coolFrom === "performance" ? Language.text("Soğudu, Performans'a dönüldü") : Language.text("Soğudu, Dengeli'ye dönüldü"))
    }
    function trouble(name, bad, good, patience, now, announce) {
        const known = troubles[name] ?? { since: 0, told: false }
        if (good) troubles[name] = { since: 0, told: false }
        else if (!bad) troubles[name] = { since: 0, told: known.told }
        else {
            const since = known.since || now
            const tell = !known.told && now - since >= patience && !presentationMode && !flashed
            troubles[name] = { since, told: known.told || tell }
            if (tell) announce()
        }
    }
    function checkSystem(m, now) {
        const gib = 1024 * 1024 * 1024
        if (m.diskTotal > 0) {
            const share = m.diskFree / m.diskTotal
            trouble("disk", share < 0.05 && m.diskFree < 25 * gib || m.diskFree < 2 * gib, share > 0.07 || m.diskFree > 30 * gib, 0, now, () =>
                flash("folder", Language.text("Disk doluyor · %1 kaldı").arg(Language.locale().formattedDataSize(m.diskFree, 1)), -1, "#ffad9d", 9000, { target: "metrics" }))
        }
        if (m.totalKiB > 0 && m.availableKiB >= 0) {
            const free = m.availableKiB / m.totalKiB
            if (free > 0.15) memoryReadAskedAt = -1
            // Only the primary requests optional app names for an unannounced
            // critical pressure episode. Explicit metrics pages own their
            // separate visible lifecycle. Aggregate warnings never need names.
            if (!mirror && !gameMode && memoryDetailsAllowed && free >= 0 && free < 0.07 && !troubles.memory?.told
                    && (memoryReadAskedAt < 0 || now - memoryReadAskedAt >= 5000)) {
                memoryReadAskedAt = now
                session.refreshMemoryApps?.()
            }
            trouble("memory", free < 0.07, free > 0.15, 6000, now, () => {
                const most = memoryDetailsAllowed ? session.memoryApps?.[0] : null
                flash("memory", Language.text("Bellek dolmak üzere") + (most ? " · " + most.name + " " + Language.locale().formattedDataSize(most.kib * 1024, 1) : ""),
                    -1, "#ffad9d", 9000, { target: "metrics", memoryAppDetail: !!most })
            })
        }
        trouble("ram", m.ramLimit > 0 && m.ramTemp >= m.ramLimit, !(m.ramTemp >= m.ramLimit - 5), 30000, now, () =>
            flash("heat", Language.text("RAM çok sıcak · %1° (sınır %2°)").arg(m.ramTemp).arg(m.ramLimit), -1, "#ffad9d", 9000, { target: "system", part: "ram" }))
        trouble("heat", m.cpuTemp >= 96, m.cpuTemp < 86, 30000, now, () =>
            flash("cpu", Language.text("İşlemci çok sıcak · %1°").arg(Math.round(m.cpuTemp)), -1, "#ffad9d", 9000, { target: "system" }))
    }

    readonly property var backup: typeof prizmaBackup === "undefined" ? null : prizmaBackup
    readonly property var recorder: typeof prizmaRecorder === "undefined" ? null : prizmaRecorder
    readonly property var gif: typeof prizmaGif === "undefined" ? null : prizmaGif
    readonly property var snap: typeof prizmaSnap === "undefined" ? null : prizmaSnap
    readonly property bool gifRecording: gif?.recording ?? false
    readonly property bool recording: gifRecording || (recorder?.recording ?? false)
    readonly property string recordTarget: Array.from(desktop.panelOutputs ?? []).includes(recordOutput) ? recordOutput : outputName
    readonly property string recordTime: {
        if (!recording) return ""
        const seconds = Math.max(0, Math.floor((clock.getTime() - (gifRecording ? gif : recorder).startedAt) / 1000))
        const pad = value => String(value).padStart(2, "0")
        return (seconds >= 3600 ? Math.floor(seconds / 3600) + ":" + pad(Math.floor(seconds / 60) % 60) : Math.floor(seconds / 60)) + ":" + pad(seconds % 60)
    }
    function toggleRecording() {
        if (gifRecording) { gif.stop(); return }
        if (recording) { recorder.stop(); return }
        if (!recorder?.available) { mode = "record"; return }
        mode = ""
        recordStart.restart()
    }
    readonly property var deckCatalog: [["shot", Language.text("Görüntü al"), "camera"], ["snip", Language.text("Alan seç"), "scissors"], ["record", Language.text("Kaydet"), "dot"],
        ["color", Language.text("Renk seç"), "dropper"], ["text", Language.text("Yazı kopyala"), "scan"], ["note", Language.text("Not al"), "note"],
        ["emoji", Language.text("Emoji"), "smile"], ["game", Language.text("Oyun paneli"), "gamepad"], ["updates", Language.text("Güncellemeler"), "refresh"],
        ["gif", "GIF", "picture"], ["code", Language.text("Karekod oku"), "scan"], ["makecode", Language.text("Karekod yap"), "grid"],
        ["disk", Language.text("Disk temizliği"), "trash"], ["limits", Language.text("Süre sınırları"), "timer"], ["dictate", Language.text("Konuş, yaz"), "microphone"]]
    readonly property var deckShown: deckCatalog.map(entry => entry[0]).filter(key => !Look.list("deckHidden").includes(key) && (key !== "dictate" || dictation?.ready === true))
    function toggleGif() {
        if (gifRecording) { gif.stop(); return }
        if (presentationMode || !gif?.available || gif.making) return
        mode = ""
        gifStart.restart()
    }
    Timer { id: gifStart; interval: 380; onTriggered: shell.gif?.pick() }
    Connections {
        target: shell.gif
        ignoreUnknownSignals: true
        function onChanged() { if (shell.gif.making) shell.flash("picture", Language.text("GIF hazırlanıyor…"), -1, "", 20000, { urgent: true }) }
        function onSaved(file) {
            shell.flash("picture", Language.text("GIF kopyalandı, yapıştırabilirsin"), -1, "#a5edc5", 9000, { target: "file", file: String(file), urgent: true, action: Language.text("Aç") })
        }
        function onFailed() { shell.flash("picture", Language.text("GIF yapılamadı"), -1, "#ffad9d", 5000, { urgent: true }) }
    }
    readonly property var dictation: typeof prizmaDictation === "undefined" ? null : prizmaDictation
    readonly property var disk: typeof prizmaDisk === "undefined" ? null : prizmaDisk
    readonly property var removal: typeof prizmaRemoval === "undefined" ? null : prizmaRemoval
    // The name of the program being taken off the computer.
    property string removing: ""
    Connections {
        target: shell.removal
        ignoreUnknownSignals: true
        function onRemoved() {
            if (!shell.removing) return
            shell.flash("check", Language.text("%1 kaldırıldı").arg(shell.removing), -1, "#a5edc5", 4000, { urgent: true })
            shell.removing = ""
        }
        function onFailed(id, why) {
            if (!shell.removing) return
            const words = why === "cancelled" ? "" : why === "busy" ? Language.text("Başka bir paket işlemi sürüyor. Bitince yeniden dene.")
                : why === "refused" ? Language.text("İzin verilmedi, hiçbir şey kaldırılmadı.") : Language.text("%1 kaldırılamadı.").arg(shell.removing)
            if (words && shell.mode === "search") shell.report(words)
            else if (words) shell.flash("close", words, -1, "#ffad9d", 5000, { urgent: true })
            shell.removing = ""
        }
    }
    readonly property var dayLog: typeof prizmaDay === "undefined" ? null : prizmaDay
    // Reuse the existing explicit dock screen-time reading opt-in. Merely
    // opening Today never enables local logging or changes the dock preference.
    readonly property bool todayScreenTimeOptIn: !nativeShell && !mirror && !safeMode && !presentationMode
        && tools?.clipboardPrivate === false && tools?.presentationMode === false
        && layouts?.available === true && !dockHidden.includes("screenTime")
        && dayLog?.available === true && dayLog?.enabled === true
    readonly property bool todayNetworkOptIn: !nativeShell && !mirror && !safeMode && !presentationMode
        && tools?.clipboardPrivate === false && tools?.presentationMode === false
        && layouts?.available === true && !dockHidden.includes("network")
    // Reevaluate using the existing clock signal, but compare at evaluation
    // time: a metrics update can arrive between two one-second clock ticks.
    function todayNetworkNow() { const tick = clock; return new Date() }
    readonly property var timeLimits: typeof prizmaTimeLimits === "undefined" ? null : prizmaTimeLimits
    function dictate() {
        if (!dictation || presentationMode) return
        if (!dictation.ready) { openSettings(6); return }
        if (dictation.stage === "") mode = ""
        dictation.toggle(language)
    }
    readonly property string dictationStage: dictation?.stage ?? ""
    onDictationStageChanged: {
        if (dictationStage === "listening")
            flash("microphone", Language.text("Dinliyorum…"), -1, "#ff9f0a", 125000, { target: "dictation", urgent: true, action: Language.text("Bitir") })
        else if (dictationStage === "writing") flash("text", Language.text("Yazıya çevriliyor…"), -1, "", 95000, { target: "dictation", urgent: true })
        else if (flashed?.target === "dictation") flashed = null
    }
    Connections {
        target: shell.dictation
        ignoreUnknownSignals: true
        function onHeard(text) {
            shell.flash("check", text, -1, "#a5edc5", 3500, { urgent: true })
            if (!shell.mirror) shell.clips?.insert(text)
        }
        function onSilent() { shell.flash("mic-muted", Language.text("Konuşma duyulmadı"), -1, "#ffad9d", 4000, { urgent: true }) }
        function onFailed(reason) {
            shell.flash("microphone", reason === "fetch" ? Language.text("Dil modeli indirilemedi") : reason === "record" ? Language.text("Mikrofon açılamadı")
                : Language.text("Yazıya çevrilemedi"), -1, "#ffad9d", 5000, { urgent: true })
        }
    }
    Connections {
        target: shell.disk
        ignoreUnknownSignals: true
        function onFailed() { shell.report(Language.text("Çöp boşaltılamadı.")) }
    }
    Connections {
        target: shell.timeLimits
        ignoreUnknownSignals: true
        function onReached(name, minutes, left) {
            shell.flash("timer", left > 0 ? Language.text("%1 için %2 dk kaldı").arg(name).arg(left) : left === 0 ? Language.text("%1 süresi doldu · %2").arg(name).arg(shell.durationText(minutes * 60))
                : Language.text("%1 süresi %2 dk aşıldı").arg(name).arg(-left), -1, left > 0 ? "#ffd39a" : "#ffad9d", left > 0 ? 7000 : 12000, { target: "limits", urgent: true })
        }
    }
    property string codeText: ""
    property string codeReadRequest: ""
    property double codeRequestSerial: 0
    function newCodeRequest() {
        if (mirror) return primary.newCodeRequest()
        return String(++codeRequestSerial)
    }
    function cancelCodeRead() {
        if (!codeReadRequest) return
        const cancelled = codeReadRequest
        codeReadRequest = ""
        screenTools?.cancelCodeRead?.(cancelled)
    }
    function openCode(text) {
        if (!screenToolsAllowed) return
        mode = ""
        cancelCodeRead()
        codeText = text ?? ""
        mode = "code"
    }
    function readCode() {
        if (!screenToolsAllowed) return
        mode = ""
        if (mirror) { primary.readCode(); return }
        cancelCodeRead()
        codeReadRequest = newCodeRequest()
        screenAction.what = "code"
        screenAction.restart()
    }

    // The last moments, kept in memory: during games, always or not at all.
    readonly property bool momentBlocked: safeMode || presentationMode || tools?.clipboardPrivate === true
    readonly property bool momentWanted: !momentBlocked && PerformancePolicy.replayWanted(momentMode, gameMode, recorder?.available ?? false, presentationMode, mirror)
    readonly property string momentTarget: {
        const full = Array.from(layouts?.fullscreenOutputs ?? [])
        return gameMode && full.length && !full.includes(recordTarget) ? full[0] : recordTarget
    }
    readonly property bool remembering: recorder?.remembering ?? false
    readonly property string momentSetup: momentWanted ? [momentTarget, recordSound, recordMicrophone, momentSeconds].join("|") : ""
    property string momentAppliedSetup: ""
    property string momentLastResult: ""
    readonly property bool momentReady: momentWanted && momentAppliedSetup === momentSetup && (recorder?.momentReady ?? remembering)
    readonly property bool momentSaving: recorder?.momentSaving === true
    readonly property bool canSaveMoment: momentReady && !momentSaving
    readonly property string momentStatus: momentBlocked ? Language.text("Özel veya güvenli modda kapalı")
        : !recorder?.available ? Language.text("Kayıt aracı kullanılamıyor")
        : momentMode === "off" ? Language.text("Son anı saklama kapalı")
        : !momentWanted ? Language.text("Son an yalnız oyundayken saklanıyor")
        : momentSaving ? Language.text("Son an kaydediliyor…")
        : momentReady ? Language.text("Tampon bellekte kayıt yapıyor")
        : momentLastResult || Language.text("Tampon hazır değil")
    onMomentSetupChanged: {
        momentLastResult = ""
        if (!momentWanted && !mirror) {
            momentSettle.stop()
            recorder?.remember?.("", recordSound, recordMicrophone, momentSeconds)
            momentAppliedSetup = ""
        } else momentSettle.restart()
    }
    // Displays and focus flicker for a moment while a game takes the screen.
    Timer {
        id: momentSettle
        running: true
        interval: 1500
        onTriggered: if (!shell.mirror) { shell.recorder?.remember?.(shell.momentWanted ? shell.momentTarget : "", shell.recordSound, shell.recordMicrophone, shell.momentSeconds); shell.momentAppliedSetup = shell.momentSetup }
    }
    function saveMoment() {
        if (canSaveMoment) { momentLastResult = ""; recorder.saveMoment(); return }
        if (momentBlocked || momentSaving) return
        flash("history", momentMode === "off" ? Language.text("Son anı saklama kapalı") : momentMode === "games"
            ? Language.text("Son an yalnız oyundayken saklanıyor") : Language.text("Kayıt yapılamadı"), -1, "#ffad9d", 4000, { urgent: true })
    }
    // The page folds away before the first frame.
    Timer { id: recordStart; interval: 420; onTriggered: if (!shell.recording) shell.recorder.start(shell.recordTarget, shell.recordSound, shell.recordMicrophone) }
    Connections {
        target: shell.recorder
        ignoreUnknownSignals: true
        function onSaved(file) {
            shell.flash("record", Language.text("Kayıt hazır"), -1, "#a5edc5", 9000, { target: "file", file: String(file), urgent: true, action: Language.text("Aç") })
        }
        function onMomentSaved(file) {
            if (shell.momentBlocked || !shell.momentReady) return
            shell.momentLastResult = Language.text("Son an kaydedildi")
            shell.flash("history", Language.text("Son %1 saniye kaydedildi").arg(shell.momentSeconds), -1, "#a5edc5", 7000, { target: "file", file: String(file), urgent: true, action: Language.text("Aç") })
        }
        function onMomentFailed() { if (shell.momentBlocked || !shell.momentWanted) return; shell.momentLastResult = Language.text("Son an kaydedilemedi"); shell.flash("history", Language.text("Son an kaydedilemedi"), -1, "#ffad9d", 5000, { urgent: true }) }
        function onFailed() { shell.flash("record", Language.text("Kayıt yapılamadı"), -1, "#ffad9d", 5000, { urgent: true }) }
    }

    function joinEvent(id) {
        if (!planner?.joinEvent(id)) report(Language.text("Bağlantı açılamadı."))
        else mode = ""
    }

    readonly property real mediaProgress: {
        const media = session.media ?? {}
        if (!(media.duration > 0) || !(media.position >= 0)) return -1
        const since = media.playing && media.sampledAt ? Math.max(0, clock.getTime() - media.sampledAt) * (media.rate ?? 1) : 0
        return Math.min(1, (media.position + since) / media.duration)
    }
    // What the island speaks of: songs only. A film or a clip has the music page and the bar, never the island.
    readonly property bool songPlaying: mediaPlaying && isMusic(session.media ?? {})
    readonly property bool clipPlaying: mediaPlaying && !songPlaying
    // The card of a song shows what plays now; a clip that starts meanwhile must not slip into it.
    onClipPlayingChanged: if (clipPlaying && flashed?.target === "music") flashed = null
    readonly property string track: songPlaying && session.media.title
        ? [session.media.title, session.media.artist].filter(Boolean).join(" · ") : ""
    readonly property string mediaSource: ({ youtube: "YouTube", youtubemusic: "YouTube Music", twitch: "Twitch", soundcloud: "SoundCloud",
        netflix: "Netflix" })[session.media?.brand] ?? desktop.windowApp?.("", session.media?.app ?? "")?.name ?? session.media?.player ?? ""
    // The card is for songs. Clips on X, films and the like play without it.
    function isMusic(media) {
        // Short clips scroll by one after the other, whatever they call themselves.
        if (/\/shorts\/|\/reels?\/|instagram\.com|tiktok\.com|facebook\.com|\/\/(?:www\.)?(?:x|twitter)\.com/i.test(media.address ?? "")) return false
        const app = ((media.app ?? "") + " " + (media.player ?? "")).toLowerCase()
        if (["youtubemusic", "soundcloud"].includes(media.brand)) return true
        if (/mpv|vlc|haruna|dragon|smplayer|celluloid|totem|kodi|stremio|jellyfin|plex/.test(app)) return false
        if (!/chrom|firefox|librewolf|brave|vivaldi|opera|edge|zen|browser/.test(app) && !media.brand) return true
        if (/open\.spotify|deezer|tidal|music\.apple/.test(media.address ?? "")) return true
        // On YouTube only what calls itself a song.
        return media.brand === "youtube" && media.duration >= 60000
            && (/ - Topic$|VEVO$/i.test(media.artist ?? "")
                || /\b(?:official (?:music |lyric )?video|official audio|lyrics?|music video|klip|müzik video|şarkı sözleri)\b/i.test(media.title ?? ""))
    }
    property string lastTrack: ""
    property double lastCardAt: 0
    readonly property double startedAt: Date.now()
    onTrackChanged: {
        if (!track) return
        // What was already playing when the panel started is no news, nor is a track resumed after a pause.
        // Asked here, not through a binding: that one may still describe the previous track. A clip in between
        // is not remembered either, so the song that goes on after it is no news.
        if (!isMusic(session.media ?? {})) return
        // After one card there is a rest: skipping through songs or a feed is not worth a card each time.
        const rested = Math.abs(Date.now() - lastCardAt) >= Look.get("trackRest") * 1000
        // Keep the current page's navigation stable; new-song cards belong only
        // to the compact island, not to a page the user is already using.
        if (track !== lastTrack && rested && (lastTrack || Date.now() - startedAt > 8000) && mode === "") {
            lastCardAt = Date.now()
            flash("disc", track, -1, "", 6000, { target: "music", brand: session.media.brand ?? "", app: session.media.app ?? "" })
        }
        lastTrack = track
    }

    readonly property bool fullscreenHere: Array.from(layouts?.fullscreenOutputs ?? []).includes(outputName)
    readonly property bool overlaid: fullscreenHere && !!flashed && (flashed.value >= 0 || flashed.urgent === true)
    onOverlaidChanged: { desktop.riseAboveFullscreen?.(overlaid); Qt.callLater(refreshRegions) }
    Connections {
        target: shell.game
        ignoreUnknownSignals: true
        function onEnded(since) {
            const notices = shell.visibleDesktopNotices.filter(row => row.at >= since).length
            const finished = Array.from(shell.promptNotifications?.history ?? []).filter(row => row.at >= since).length
            const parts = [notices ? Language.text("%1 bildirim").arg(notices) : "", finished ? Language.text("%1 AI işi").arg(finished) : ""].filter(Boolean)
            if (parts.length)
                Qt.callLater(() => shell.flash("gamepad", Language.text("Oyundayken: ") + parts.join(" · "), -1, "#b9c8ff", 8000, { target: "history" }))
            if (shell.approvalId && shell.mode === "") shell.showApproval()
        }
    }
    function showApproval() {
        // Opened like a push on the edge: the keyboard stays with whatever the user is typing in.
        openedByPush = true
        mode = "approval"
    }

    // A hidden island still announces what needs attention.
    readonly property string notice: approvalId ? "approval:" + approvalId
        : ["approval", "question"].includes(promptActivity?.phase) ? promptActivity.phase + promptActivity.session
        : timerFinished ? "timer" : activityGlass.recentFinish ? promptActivity.phase + promptActivity.session : ""
    onNoticeChanged: if (notice && covered) noticeUntil = Date.now() + 5000
    // Windows run behind the rail unless the user asks for a clear strip.
    readonly property real reservedHeight: reserveTop && !slimWhenMaximized ? 40 : 0
    readonly property int openWindowCount: layouts.windowMenu.windows?.length ?? 0
    readonly property var wallpaper: typeof prizmaWallpaper === "undefined" ? ({}) : prizmaWallpaper.tones
    readonly property bool usesWallpaper: activeProfile === -1
    readonly property var presets: [
        { id: 0, name: Language.text("İris"), description: Language.text("Soğuk lavanta"), tint: "#cac6ff", glass: "#22232e" },
        { id: 1, name: Language.text("Kehribar"), description: Language.text("Sıcak altın"), tint: "#ffcc9c", glass: "#2c2421" },
        { id: 2, name: Language.text("Camgöbeği"), description: Language.text("Derin yeşil"), tint: "#9be8cf", glass: "#1b2c2a" },
        { id: 3, name: Language.text("Beyaz"), description: Language.text("Sade siyah beyaz"), tint: "#f0efea", glass: Look.card },
        { id: -1, name: Language.text("Otomatik"), description: Language.text("Duvar kâğıdı"), tint: wallpaper.accent ?? "#ddd3c9",
          glass: wallpaper.center ?? "#2b2825" }
    ]
    readonly property var appearance: presets.find(entry => entry.id === activeProfile) ?? presets[3]
    readonly property color accent: Look.bright || appearance.tint
    readonly property color glass: appearance.glass
    // Accents are pale so text stays readable; light needs a purer version of the same hue.
    readonly property real glow: lightAppearance ? 0 : (glassPreferences.glowStrength ?? 60) / 60
    readonly property var cover: typeof prizmaCover === "undefined" ? null : prizmaCover
    // Without a picture the page takes the colour of the site or program that plays.
    readonly property var coverColors: {
        const found = Array.from(cover?.colors ?? [])
        if (found.length === 4) return found
        const media = session.media ?? {}
        const base = Qt.color(Tones.media(media.brand, media.app, media.title))
        return [[0, 0.3], [0.04, 0.22], [0.96, 0.17], [0.92, 0.26]].map(shift =>
            Qt.hsla((base.hslHue + shift[0]) % 1, Math.min(0.8, base.hslSaturation), shift[1], 1))
    }
    readonly property bool coverLit: coverGlow && !presentationMode && (songPlaying || mediaPlaying && mode === "activity") && !!cover?.ready
    Binding {
        target: shell.cover
        property: "source"
        value: shell.coverGlow && !shell.presentationMode ? (shell.session.media?.cover ?? "") : ""
        when: !shell.mirror && !!shell.cover
    }
    readonly property color glowTone: coverLit ? cover.tone : glow === 0 ? accent : accent.hslSaturation < 0.06 ? "#93aeff"
        : Qt.hsla(accent.hslHue, Math.max(0.78, accent.hslSaturation), 0.68, 1)
    readonly property color leftGlass: usesWallpaper ? wallpaper.left ?? glass : glass
    readonly property color rightGlass: usesWallpaper ? wallpaper.right ?? glass : glass
    readonly property color ink: Look.ink
    readonly property color muted: Look.soft
    readonly property string typeface: Look.family
    readonly property bool narrow: width < 460
    readonly property bool mediaPlaying: !!session.media.playing
    readonly property string activityTitle: timerFinished ? Language.text("Süre doldu") : timerRunning ? timerText : watchStarted && !songPlaying ? watchText
        : !presentationMode && songPlaying && session.media.title ? session.media.title : quietText
    // Controls may choose a local level presentation without wearing another theme.
    readonly property string controlsLevelStyle: Look.get("controlsLevelStyle")
    readonly property bool controlsRingLevels: controlsLevelStyle === "rings"
        || controlsLevelStyle === "theme" && Look.dialLevels
    readonly property bool controlsSmoothLayout: Look.smoothStructure && !controlsRingLevels
    readonly property int controlsPowerRoom: (session.devices?.powerProfiles?.length ?? 0) ? 40 : 0
    readonly property int controlsDisplayRoom: (session.devices?.brightnessDisplays?.length ?? 0) > 1 ? 39 : 0
    // A dock launcher waits for the old notch search to finish unmounting
    // before acquiring its shared file and voice providers.
    readonly property bool notchLauncherMounted: popover.displayMode === "search"
    property var workspaceDockLauncher: null
    // Reference density is a default for normal text and sufficient width.
    // Small displays or an accessibility text/page setting keep the same
    // destinations but receive more vertical room rather than clipping.
    readonly property bool cloneReferenceDensity: Look.cloneLayout && shell.width >= 380
        && Look.get("textSize") <= 100 && Look.get("pageSize") >= 100
    readonly property bool cloneEmptyShelf: cloneReferenceDensity && !!tools && !presentationMode
        && !layouts?.projectContext?.path && (tools.shelfEntries?.length ?? 0) === 0
    readonly property var paneSizes: ({
        mail: [400, Math.min(420, Math.max(244, 170 + shell.mailActivity.rows.length * 70))],
        clipboardSettings: [470, 360],
        stash: [360, Math.min(350, Math.max(shell.tools?.stashPreview?.state === "ready" ? 330 : 216, 156 + (shell.tools?.stashEntries?.length ?? 0) * 52))],
        organizer: [460, 374], fileSuggestions: [460, 500], miniExplorer: [460, 390],
        search: shell.compactUnitConverter ? [420, 162] : Look.workspaceLayout === true && !shell.presentationMode && !shell.safeMode ? [700, 480] : Look.layoutId === "smooth" ? [594, 591] : Look.smoothStructure ? [514, 474] : [508, 535], windows: [650, Math.min(430, 200 + Math.ceil(Math.max(1, openWindowCount) / 3) * 123)],
        activity: Look.cloneLayout ? [356, lyricsShown && song && !!lyrics ? 390 : cloneReferenceDensity ? 135 : 188] : [Look.workspaceLayout ? 626 : 436, lyricsShown && song && !!lyrics ? 390 : Look.workspaceLayout ? 240 : 188], emoji: [452, 420], code: [400, 440], disk: [450, 520], limits: [400, 420], updates: [420, 400], game: [470, 262 + 30 * Math.min(2, (studio?.audio?.players ?? []).length)], focus: [400, focusQuietEnabled ? 307 : 276], phone: cloneReferenceDensity ? [356, 184] : [436, 330], call: cloneReferenceDensity ? [356, 156] : [436, 214], approval: [420, 268], clipboard: cloneReferenceDensity ? [356, 214] : [470, 280], controls: Look.refractLayout ? [354, (nativeShell ? 533 : 463) + controlsPowerRoom + controlsDisplayRoom - (controlsRingLevels ? 0 : 30)] : Look.cloneLayout && !controlsRingLevels ? [356, cloneReferenceDensity ? 174 + controlsDisplayRoom : 458 + controlsPowerRoom + controlsDisplayRoom] : controlsRingLevels
            ? [nativeShell ? 520 : 436, (nativeShell ? 424 : 360) + (nativeShell ? 0 : controlsDisplayRoom)
                + controlsPowerRoom + (Look.smoothStructure ? 40 : 0)]
            : controlsSmoothLayout
                ? [338, (nativeShell ? 532 : 458) + controlsPowerRoom + controlsDisplayRoom]
                : [nativeShell ? 520 : 436, (nativeShell ? 348 : 280) + (nativeShell ? 0 : controlsDisplayRoom) + controlsPowerRoom],
        calendar: Look.workspaceLayout ? [626, shell.width < 560 ? 390 : 282] : [540, 350], appearanceIntent: [428, 291], appearance: [568, 452], rules: [404, 425], profiles: [374, 314],
        sessions: cloneReferenceDensity && sessionHistory ? [356, cloneHistoryFiltersShown ? 322 : 202] : [436, sessionHistory ? 394 : (promptActivities.some(row => row.agentFeed) ? 374 : 330)], widgets: [384, 283], widgetPacks: [436, 390],
        sites: Look.cloneLayout ? [356, 200] : [436, 250], chat: [422, 395], studio: [440, 405], dashboard: Look.layoutId === "smooth" ? [411, 780] : [Look.workspaceLayout ? 626 : 540, Look.dashboardExpanded === true ? 590 : 476], overview: Look.cloneLayout && !presentationMode ? [356, cloneReferenceDensity && overviewShownCards.length === 4 ? 164 : 430] : [436, 430], day: [388, 440], mixer: [388, 420], battery: [388, 392], notes: [400, 440], record: cloneReferenceDensity ? [356, 128] : [436, 248 + 46 * Math.ceil(deckShown.length / 3)], downloads: [420, 452], tools: cloneEmptyShelf ? [356, 138] : [436, 360], wallpapers: [470, 500],
        metrics: [392, 430], system: [492, 540], processes: [430, 360], project: [436, 440], icons: [450, 510], translate: [436, 330], tour: [436, 330],
        // The list keeps room for at least four rows whatever stands above it.
        tokens: [400, 118 + (promptActivity ? 58 : 0)
            + (limits.length || limitSource?.customFeedSupported
                ? Math.min(228, 40 + (limitSource?.customFeedSupported ? 36 : 0)
                    + limits.reduce((count, row) => count + row.windows.length, 0) * 31
                    + (limits.some(row => row.unavailable) ? 20 : 0)) : 0)
            + Math.max(230, Math.min(300, tokenRows.length * 62))]
    })

    function toggle(next, centered) {
        if (presentationMode && !allowedInPresentation(next) || next === "fileSuggestions" && fileSuggestionsBlocked
            || next === "widgetPacks" && widgetPacksBlocked || next === "miniExplorer" && !miniExplorerAvailable) return
        notchTabSelected = centered === true && next !== "tokens"
        centerTokenPane = next === "tokens" && centered === true
        statusText = ""
        mode = mode === next ? "" : next
        if (mode === "calendar" && !dashboardDay) {
            calendarMonth = clock.getMonth()
            calendarYear = clock.getFullYear()
        }
        if (mode === "profiles" && layouts.refresh) {
            layouts.refresh()
        }
    }

    // Letters typed over the start card, until the search field takes them.
    property bool compactUnitConverter: false
    property string typedAhead: ""
    property bool searchHandoffPending: false
    function searchFor(letters) {
        if (mode !== "search") {
            // Keep the dock card's keyboard until the animated search has a
            // visible field with the queued text and focus ready to receive it.
            searchHandoffPending = true
            toggle("search")
        }
        if (mode !== "search") { searchHandoffPending = false; return }
        openedByPush = false // The page has to take the keyboard, also when a push on the edge had opened it.
        typedAhead += letters
    }

    function launch(appId) {
        if (desktop.launch(appId)) {
            mode = ""
            statusText = ""
            return true
        }
        report(Language.text("Uygulama açılamadı."))
        return false
    }

    // Palette selection only queues a read-only review in the existing profile page.
    // No layout operation starts during search, and no profile is applied here.
    property var pendingPaletteProfilePreview: null
    readonly property bool paletteProfilePreviewAllowed: !safeMode && !mirror && !presentationMode && tools?.clipboardPrivate !== true
        && layouts?.available === true && typeof layouts.preview === "function"
    onPaletteProfilePreviewAllowedChanged: if (!paletteProfilePreviewAllowed) pendingPaletteProfilePreview = null
    function openPaletteProfilePreview(candidate) {
        if (mode !== "search" || !paletteProfilePreviewAllowed || layouts.busy) return false
        const selected = ProfilePalette.current(layouts.profiles, candidate)
        if (!selected) return false
        pendingPaletteProfilePreview = selected
        statusText = ""
        mode = "profiles"
        return true
    }

    // One click brings a project back: its programs start and every window returns to its place.
    function openProject(id) {
        if (layouts.apply(id) === false)
            report(layouts.status || Language.text("Profil uygulanamadı."))
        else
            mode = ""
    }

    function requestQuit() {
        if (desktop.quitPanel)
            desktop.quitPanel()
        else
            Qt.quit()
    }

    function showMetrics(source) {
        if (mode === "metrics" && metricsSource === source) {
            mode = ""
        } else {
            metricsSource = source
            mode = "metrics"
        }
    }

    function durationText(seconds) {
        const minutes = Math.floor(seconds / 60)
        return minutes < 60 ? Language.text("%1 dk").arg(minutes) : Language.text("%1 sa %2 dk").arg(Math.floor(minutes / 60)).arg(minutes % 60)
    }

    function agoText(at) {
        const minutes = Math.floor((clock.getTime() - at) / 60000)
        return minutes < 1 ? Language.text("şimdi") : minutes < 60 ? Language.text("%1 dk").arg(minutes)
            : minutes < 1440 ? Language.text("%1 sa").arg(Math.floor(minutes / 60)) : Language.locale().toString(new Date(at), "d MMM")
    }
    function spanText(milliseconds) {
        const seconds = Math.max(0, Math.floor(milliseconds / 1000))
        const pad = value => String(value).padStart(2, "0")
        return (seconds >= 3600 ? Math.floor(seconds / 3600) + ":" + pad(Math.floor(seconds / 60) % 60) : Math.floor(seconds / 60)) + ":" + pad(seconds % 60)
    }
    // Since when some program has been listening to the microphone.
    property double callSince: 0
    readonly property bool inCall: (studio?.audio?.apps ?? []).length > 0
    onInCallChanged: callSince = inCall ? Date.now() : 0
    // The last minutes of load, for the small curves.
    property var metricsPast: []

    function shortTokens(count) {
        const locale = Language.locale()
        if (count >= 1000000)
            return locale.toString(count / 1000000, "f", 1) + Language.text(" Mn")
        if (count >= 1000)
            return locale.toString(count / 1000, "f", count >= 100000 ? 0 : 1) + Language.text(" B")
        return String(count)
    }

    function providerBrand(source, name) {
        if (source === "Gemini CLI" || name === "Google Gemini")
            return { icon: "gemini", title: "Gemini", color: "#a8bcff" }
        if (source === "Claude Code" || name === "Anthropic")
            return { icon: "claude", title: "Claude", color: "#f0a584" }
        if (source === "Codex" || name === "OpenAI")
            return { icon: "codex", title: "Codex", color: "#c8baff" }
        return { icon: "spark", title: name || Language.text("Kullanım"), color: "#ddd9e8" }
    }

    function promptStatus(activity) {
        if (activity.phase === "question")
            return Language.text("Soru bekliyor")
        if (activity.phase === "approval")
            return Language.text("Onay bekliyor")
        if (activity.agentFeed && activity.phase === "running")
            return Language.text("İşleniyor")
        if (activity.active && clock.getTime() - activity.updated > 90000)
            return Language.text("Olay bekleniyor")
        switch (activity.phase) {
        case "tools": return Language.text("Araç adımı")
        case "writing": return Language.text("Yanıt yazılıyor")
        case "finished": return Language.text("Tamamlandı")
        case "stopped": return Language.text("Durduruldu")
        case "failed": return Language.text("İstek hatası")
        default: return Language.text("İşleniyor")
        }
    }

    function promptElapsed(activity) {
        if (activity.agentFeed) return AgentObservation.elapsed(activity)
        if (!activity.started)
            return ""
        const end = activity.active ? clock.getTime() : activity.updated
        const seconds = Math.max(0, Math.floor((end - activity.started) / 1000))
        return String(Math.floor(seconds / 60)).padStart(2, "0") + ":" + String(seconds % 60).padStart(2, "0")
    }

    function report(message) {
        statusText = message
        if (mode === "")
            mode = "search"
    }

    function selectAppearance(index) {
        if (safeMode) return
        activeProfile = index
        customize("accent", "")
        desktop.saveAppearance(index)
    }

    function setGlassPreference(name, value) {
        if (safeMode) return
        if (glassPreferences[name] === value)
            return
        const updated = Object.assign({}, glassPreferences)
        updated[name] = value
        glassPreferences = updated
        desktop.saveGlassPreference(name, value)
    }

    // Themes are listed in Themes.js; docs/SOZLESME.md says what belongs to one. The user's own are a theme with changes.
    readonly property var builtInThemes: Themes.list
    // Widget packs are validated visual presets, never executable extensions.
    // Raw settings remain unchanged on invalid input; only manifest data persists.
    readonly property bool widgetPacksBlocked: safeMode || presentationMode || focusQuiet
        || tools?.clipboardPrivate !== false || tools?.presentationMode !== false
    readonly property var widgetPackState: widgetPacksBlocked ? ({ok:true,packs:[]}) : WidgetPacks.decodeStore(widgetPackStore)
    readonly property var installedWidgetPacks: widgetPackState.packs
    onWidgetPacksBlockedChanged: if (widgetPacksBlocked && mode === "widgetPacks") mode = ""
    function installWidgetPack(code) {
        if (widgetPacksBlocked || mode !== "widgetPacks") return false
        const next = WidgetPacks.install(widgetPackStore, code)
        if (next === null) return false
        widgetPackStore = next
        return true
    }
    function removeWidgetPack(id) {
        if (widgetPacksBlocked || mode !== "widgetPacks") return false
        const next = WidgetPacks.remove(widgetPackStore, id)
        if (next === null) return false
        widgetPackStore = next
        return true
    }
    function moveWidgetPack(id, delta, expectedStore) {
        if (widgetPacksBlocked || mode !== "widgetPacks" || pendingAppearanceTrial
                || typeof expectedStore !== "string" || widgetPackStore !== expectedStore) return false
        const next = WidgetPacks.move(widgetPackStore, id, delta)
        if (next === null) return false
        widgetPackStore = next
        return true
    }
    function exportWidgetPack(id) {
        return widgetPacksBlocked || mode !== "widgetPacks" ? "" : WidgetPacks.exportCode(widgetPackStore, id)
    }
    readonly property bool themePacksBlocked: safeMode || presentationMode || tools?.clipboardPrivate === true
    readonly property var communityPacks: ThemePacks.installed(themePackStore)
    readonly property var communityThemes: communityPacks.map(pack => pack.theme)
    readonly property var availableThemes: builtInThemes.concat(communityThemes)
    function installThemePack(code) {
        if (themePacksBlocked) return false
        const pack = ThemePacks.parse(code)
        if (!pack || communityPacks.length >= ThemePacks.maximum || availableThemes.some(theme => theme.id === pack.theme.id)) return false
        themePackStore = JSON.stringify(communityPacks.concat([pack]))
        return true
    }
    function removeThemePack(id) {
        if (themePacksBlocked || !communityPacks.some(pack => pack.theme.id === id)) return false
        if (Look.theme.id === id) applyTheme(Themes.find("klasik"), true)
        if (lookBefore?.base === id) lookBefore = null
        themePackStore = JSON.stringify(communityPacks.filter(pack => pack.theme.id !== id))
        return true
    }
    readonly property var storedOwnThemes: Themes.storedOwnThemes(savedThemes)
    readonly property var ownThemes: storedOwnThemes.filter(theme => !String(theme.base ?? "").startsWith("community.") || communityThemes.some(pack => pack.id === theme.base))
    // Alt+Tab is drawn by KWin and has to be told. Not at every step of a slider.
    readonly property string switcherLook: mirror ? "" : JSON.stringify(Look.switcher)
    onSwitcherLookChanged: if (!mirror) switcherDress.restart()
    Timer { id: switcherDress; interval: 900; onTriggered: if (typeof prizmaSwitcher !== "undefined") prizmaSwitcher?.dress(shell.switcherLook) }
    property var lookBefore: null
    function ownedLook() {
        const look = {}
        for (const key of Themes.owned) if (customized[key] !== undefined) look[key] = customized[key]
        return look
    }
    function currentLook(name) {
        return { name, base: Look.theme.id, preset: activeProfile, values: Object.assign({}, glassPreferences), look: ownedLook(), icons: { tab: tabIconStyle } }
    }
    function sameEntries(one, other) { return Object.keys(one).length === Object.keys(other).length && Object.keys(one).every(key => one[key] === other[key]) }
    // Worn and nothing changed since.
    function wearsTheme(theme) {
        const builtIn = !!theme.id
        return Look.theme.id === (theme.id ?? themeBase(theme)) && theme.preset === activeProfile && sameEntries(builtIn ? {} : cleanLook(theme), ownedLook())
            && Object.keys(builtIn ? theme.glass : theme.values).every(key => glassPreferences[key] === (builtIn ? theme.glass : theme.values)[key])
    }
    // Saved before there were whole themes: the name of a design, or nothing.
    function themeBase(theme) { return Themes.find(theme.base ?? theme.look?.design, communityThemes).id }
    function cleanLook(theme) {
        const look = {}
        for (const key of Themes.owned) {
            const value = theme.look?.[key]
            if (value !== undefined && value !== "" && Look.sound(key, value) === value) look[key] = value
        }
        return look
    }
    function applyTheme(theme, undoing) {
        if (safeMode) return
        lookBefore = undoing ? null : currentLook("")
        const base = theme.id ?? themeBase(theme)
        activeProfile = theme.preset
        desktop.saveAppearance(theme.preset)
        // All at once, so that nothing is drawn half in one theme and half in another.
        const changed = Object.assign({}, customized)
        for (const key of Themes.owned) delete changed[key]
        delete changed.design
        if (base === "klasik") delete changed.theme
        else changed.theme = base
        custom = JSON.stringify(Object.assign(changed, theme.id ? {} : cleanLook(theme)))
        const glass = theme.id ? theme.glass : theme.values
        for (const key of Object.keys(glass)) {
            if (Number.isInteger(glass[key])) setGlassPreference(key, glass[key])
        }
        const icons = theme.icons
        if (icons?.tab && (Look.get("themeIcons") || undoing)) tabIconStyle = icons.tab
    }
    property var appearanceIntentPlan: null
    function gameLightReviewState() { return { episode: game?.since ?? 0, enabled: gameLightEffects, lowEffects } }
    function focusQuietReviewState(now) {
        return { deadline: timerDeadline, watchStarted, now: now ?? clock.getTime(), enabled: focusQuietEnabled, approvals: focusApprovals }
    }
    readonly property bool contextDraftApplicable: {
        const plan = appearanceIntentPlan
        if (!plan?.contextRule || plan.applied) return true
        if (plan.contextRule === "known-game")
            return WorkspaceRules.contextGameAppearanceAllowed(plan, contextSuggestions.observations,
                contextSuggestions.blocked, gameLightReviewState(), false)
        if (plan.contextRule === "focus-quiet")
            return WorkspaceRules.contextFocusQuietAllowed(plan, contextSuggestions.observations,
                contextSuggestions.blocked, focusQuietReviewState(), false)
        return WorkspaceRules.contextAppearanceAllowed(plan, contextSuggestions.observations, contextSuggestions.blocked, false)
    }
    onContextDraftApplicableChanged: if (!contextDraftApplicable && appearanceIntentPlan?.contextRule
            && !appearanceIntentPlan.applied && !appearanceIntentPlan.contextInvalidated) {
        // Do not revive a review when a stopped condition or privacy later
        // returns. Applying its intended setting also clears the observation;
        // the explicit transaction replaces the draft with an applied snapshot,
        // retaining the ordinary Undo of the precise change.
        appearanceIntentPlan = Object.assign({}, appearanceIntentPlan, { contextInvalidated: true })
    }
    function appearanceIntentState() {
        return { look: currentLook(""), themeIcons: Look.get("themeIcons") }
    }
    readonly property bool externalReviewContextAllowed: agentControl?.enabled === true && agentControl?.blocked !== true
        && tools?.clipboardPrivate !== true && !safeMode && !mirror && !presentationMode && !gameMode && !(approvalSource?.pending?.length > 0)
    onExternalReviewContextAllowedChanged: if (!externalReviewContextAllowed && appearanceIntentPlan?.external) {
        appearanceIntentPlan = null
        if (mode === "appearanceIntent") mode = ""
    }
    function externalAppearanceAllowed(plan) { return !plan?.external || externalReviewContextAllowed }
    function todayPlacementState() { return { side: organizerTodaySide } }
    readonly property bool dockClockReviewAvailable: !nativeShell && !safeMode && !mirror && !presentationMode
        && tools?.clipboardPrivate === false && tools?.presentationMode === false && dockStatus && !dockHidden.includes("clock")
        && !!dockOutputProfileState && AppearanceIntent.validDockClockState(dockClockState())
    onDockClockReviewAvailableChanged: if (!dockClockReviewAvailable && appearanceIntentPlan?.kind === "dock-clock") {
        appearanceIntentPlan = null
        if (mode === "appearanceIntent") mode = ""
    }
    function dockClockState() {
        return { groupOrder: Look.get("dockGroupOrder"), legacySide: Look.get("dockReadingSide"), localStore: dockOutputProfileStore }
    }
    readonly property string dockClockSignature: AppearanceIntent.stable(dockClockState())
    onDockClockSignatureChanged: if (appearanceIntentPlan?.kind === "dock-clock" && appearanceIntentPlan.external
            && !appearanceIntentPlan.applied && appearanceIntentPlan.signature !== dockClockSignature) {
        // Even restoring the former setting cannot revive an external draft.
        appearanceIntentPlan = Object.assign({}, appearanceIntentPlan, { invalidated: true })
    }
    function dockClockPreview(phrase) {
        return dockClockReviewAvailable ? AppearanceIntent.prepareDockPlan(AppearanceIntent.resolveDock(phrase), dockClockState()) : null
    }
    function appearanceReviewAllowed(plan, applied) {
        if (!plan) return false
        if (plan.kind === "game-light")
            return mode === "appearanceIntent" && WorkspaceRules.contextGameAppearanceAllowed(plan,
                contextSuggestions.observations, contextSuggestions.blocked, gameLightReviewState(), applied)
        if (plan.kind === "focus-quiet")
            return mode === "appearanceIntent" && WorkspaceRules.contextFocusQuietAllowed(plan,
                contextSuggestions.observations, contextSuggestions.blocked, focusQuietReviewState(), applied)
        if (plan.contextRule && !WorkspaceRules.contextAppearanceAllowed(plan, contextSuggestions.observations,
                contextSuggestions.blocked, applied)) return false
        if (plan.kind === "dock-clock") {
            // Observe the existing clock tick so an elapsed draft disables Apply,
            // but recheck the actual wall clock on every explicit click as well.
            const tick = clock
            return AppearanceIntent.dockAllowed(plan, dockClockState(), !dockClockReviewAvailable || mode !== "appearanceIntent",
                applied, externalReviewContextAllowed, tick ? Date.now() : 0)
        }
        if (plan.kind === "today")
            return AppearanceIntent.todayAllowed(plan, todayPlacementState(),
                !todayPlacementAvailable || mode !== "appearanceIntent", applied, externalReviewContextAllowed)
        return externalAppearanceAllowed(plan) && AppearanceIntent.allowed(plan, appearanceIntentState(),
            safeMode || mirror || mode !== "appearanceIntent", presentationMode, applied)
    }
    readonly property bool appearanceIntentCanApply: appearanceReviewAllowed(appearanceIntentPlan, false)
    // Like external dock-clock drafts, a reviewed theme/Today snapshot is
    // single-use. A changed state cannot become valid again by returning to
    // the original values; it requires a new explicit review.
    onAppearanceIntentCanApplyChanged: if (!appearanceIntentCanApply && mode === "appearanceIntent"
            && appearanceIntentPlan?.external === true && !appearanceIntentPlan.applied && !appearanceIntentPlan.invalidated
            && (appearanceIntentPlan.kind === "theme" || appearanceIntentPlan.kind === "today")) {
        appearanceIntentPlan = Object.assign({}, appearanceIntentPlan, { invalidated: true })
    }
    readonly property bool appearanceIntentCanUndo: appearanceReviewAllowed(appearanceIntentPlan, true)
    function beginAppearanceIntent(phrase) {
        if (safeMode || mirror || presentationMode || mode !== "search") return false
        const intent = AppearanceIntent.resolve(phrase)
        const candidate = intent && Themes.list.find(theme => theme.id === intent.id)
        if (candidate) return prepareAppearanceReview(candidate, intent.intent, false)
        const dock = AppearanceIntent.resolveDock(phrase)
        if (dock) {
            const plan = dockClockPreview(phrase)
            if (!plan) return false
            appearanceIntentPlan = plan
            mode = "appearanceIntent"
            return true
        }
        const today = AppearanceIntent.resolveToday(phrase)
        return prepareTodayReview(today, false)
    }
    function prepareTodayReview(today, external) {
        if (!today || !todayPlacementAvailable) return false
        const snapshot = todayPlacementState()
        appearanceIntentPlan = { kind: "today", side: today.side, beforeSide: snapshot.side,
            intent: today.intent, external, signature: AppearanceIntent.stable(snapshot), applied: false }
        mode = "appearanceIntent"
        return true
    }
    function beginExternalAppearanceIntent(themeId) {
        if (!externalReviewContextAllowed || mode !== "" || appearanceIntentPlan) return false
        const candidate = Themes.list.find(theme => theme.id === themeId)
        if (!candidate) return false
        if (!prepareAppearanceReview(candidate, "Yerel ajan isteği", true)) return false
        return verifyExternalReview()
    }
    function beginExternalDockClockIntent(side) {
        if (!externalReviewContextAllowed || mode !== "" || appearanceIntentPlan || !dockClockReviewAvailable) return false
        const intent = AppearanceIntent.dockVocabulary.find(entry => entry.side === side)
        const plan = AppearanceIntent.prepareDockPlan(intent, dockClockState(), true, Date.now())
        if (!plan) return false
        appearanceIntentPlan = plan
        mode = "appearanceIntent"
        return verifyExternalReview()
    }
    function beginExternalTodayIntent(side) {
        if (!externalReviewContextAllowed || mode !== "" || appearanceIntentPlan || !todayPlacementAvailable) return false
        const today = AppearanceIntent.todayVocabulary.find(entry => entry.side === side)
        if (!today || side === organizerTodaySide || !prepareTodayReview(today, true)) return false
        return verifyExternalReview()
    }
    function verifyExternalReview() {
        // Only acknowledge an actual, locally visible review with the Apply gate prepared.
        if (!appearanceIntentCanApply || popover.displayMode !== "appearanceIntent") {
            appearanceIntentPlan = null
            mode = ""
            return false
        }
        return true
    }
    function prepareAppearanceReview(candidate, intentLabel, external, contextRule) {
        const snapshot = appearanceIntentState()
        // A miniature of the actual currently worn colors. It has no bindings
        // that could mutate appearance or change after the user begins review.
        const currentSpecimen = Object.assign({}, Look.theme, {
            ground: String(Look.ground), bright: Look.bright || String(accent),
            card: String(Look.card), chip: String(Look.chip), pressed: String(Look.pressed)
        })
        const plan = { kind: "theme", candidate, currentSpecimen, before: snapshot.look, intent: intentLabel, external,
            signature: AppearanceIntent.stable(snapshot), applied: false }
        if (contextRule) plan.contextRule = contextRule
        appearanceIntentPlan = plan
        mode = "appearanceIntent"
        return true
    }
    function confirmAppearanceIntent() {
        const plan = appearanceIntentPlan
        if (!appearanceReviewAllowed(plan, false)) return false
        if (plan.kind === "game-light") {
            gameLightEffects = plan.afterEnabled
            appearanceIntentPlan = Object.assign({}, plan, { applied: true })
            return true
        }
        if (plan.kind === "focus-quiet") {
            // A deadline can expire in the gap between normal clock ticks;
            // clicking Apply rechecks the wall clock without adding polling.
            if (!WorkspaceRules.contextFocusQuietAllowed(plan, contextSuggestions.observations,
                    contextSuggestions.blocked, focusQuietReviewState(Date.now()), false)) {
                appearanceIntentPlan = Object.assign({}, plan, { contextInvalidated: true })
                return false
            }
            focusQuietEnabled = plan.afterEnabled
            appearanceIntentPlan = Object.assign({}, plan, { applied: true })
            return true
        }
        if (plan.kind === "dock-clock") {
            customize("dockGroupOrder", plan.afterGroupOrder)
            appearanceIntentPlan = Object.assign({}, plan, { applied: true, signature: AppearanceIntent.stable(dockClockState()) })
            return true
        }
        if (plan.kind === "today") {
            organizerTodaySide = plan.side
            appearanceIntentPlan = Object.assign({}, plan, { applied: true,
                signature: AppearanceIntent.stable(todayPlacementState()) })
            return true
        }
        // Only the built-in theme from the allowlisted intent can be applied.
        const candidate = Themes.list.find(theme => theme.id === plan.candidate.id)
        if (!candidate || (!plan.external && !AppearanceIntent.vocabulary.some(entry => entry.id === candidate.id && entry.intent === plan.intent))) return false
        applyTheme(candidate)
        appearanceIntentPlan = Object.assign({}, plan, { applied: true,
            signature: AppearanceIntent.stable(appearanceIntentState()) })
        return true
    }
    function undoAppearanceIntent() {
        const plan = appearanceIntentPlan
        if (!appearanceReviewAllowed(plan, true)) return false
        if (plan.kind === "today") organizerTodaySide = plan.beforeSide
        else if (plan.kind === "game-light") gameLightEffects = plan.beforeEnabled
        else if (plan.kind === "focus-quiet") focusQuietEnabled = plan.beforeEnabled
        else if (plan.kind === "dock-clock") customize("dockGroupOrder", plan.beforeGroupOrder)
        else applyTheme(plan.before, true)
        appearanceIntentPlan = null
        mode = ""
        return true
    }
    Timer {
        interval: 60000
        running: shell.appearanceIntentPlan?.external === true && !shell.appearanceIntentPlan?.applied
        onTriggered: {
            shell.appearanceIntentPlan = null
            if (shell.mode === "appearanceIntent") shell.mode = ""
        }
    }
    Connections {
        target: shell.mirror ? null : shell.agentControl
        ignoreUnknownSignals: true
        function onPreviewRequested(themeId) {
            if (shell.beginExternalAppearanceIntent(themeId)) shell.agentControl.acknowledgePreview(themeId)
        }
        function onFileRulePreviewRequested(extension) {
            if (shell.beginExternalFileRuleReview(extension)) shell.agentControl.acknowledgeFileRulePreview(extension)
        }
        function onDockClockPreviewRequested(side) {
            if (shell.beginExternalDockClockIntent(side)) shell.agentControl.acknowledgeDockClockPreview(side)
        }
        function onTodayPreviewRequested(side) {
            if (shell.beginExternalTodayIntent(side)) shell.agentControl.acknowledgeTodayPreview(side)
        }
        function onChanged() {
            if (shell.appearanceIntentPlan?.external && shell.agentControl?.enabled !== true) {
                shell.appearanceIntentPlan = null
                if (shell.mode === "appearanceIntent") shell.mode = ""
            }
        }
    }
    // Whoever wore one of the old themes gets the whole of it, once.
    function settleTheme() {
        if (mirror || safeMode || themesSettled) return
        themesSettled = true
        const former = Themes.formerly(customized.design, glassPreferences)
        // The icons were chosen by hand and stay; the way back stays open.
        if (former && customized.theme === undefined) applyTheme(Object.assign({}, Themes.find(former), { icons: null }))
    }
    function saveTheme(name) {
        const wanted = name.trim().slice(0, 24)
        if (safeMode || !wanted) return
        savedThemes = JSON.stringify(storedOwnThemes.filter(theme => theme.name !== wanted).concat([currentLook(wanted)]).slice(-12))
    }
    function removeTheme(name) {
        savedThemes = JSON.stringify(storedOwnThemes.filter(theme => theme.name !== name))
    }

    function widgetStorageKey(output) {
        const mode = layouts?.activeProfileMode
        const id = layouts?.activeProfileId
        return mode && id ? "mode/" + id + "/" + output : output
    }

    // QVariantList values arrive in QML as sequences, not always JS arrays.
    // Normalize only bounded list-like objects before applying catalog validation.
    function widgetEntries(value) {
        if (!value || typeof value !== "object" || !Number.isInteger(value.length)
                || value.length < 0 || value.length > Object.keys(widgetCatalog).length)
            return null
        return Array.from(value)
    }
    function widgetLayoutFor(output) {
        const scoped = widgetStorageKey(output)
        const stored = (desktop.widgetArrangement ? desktop.widgetArrangement(scoped) : {}) ?? {}
        const defaults = scoped !== output && desktop.widgetArrangement
            ? desktop.widgetArrangement(output) ?? {} : {}
        const arrangement = {left: [], right: []}
        const seen = new Set()
        for (const side of ["left", "right"]) {
            const entries = widgetEntries(stored[side]) ?? widgetEntries(defaults[side]) ?? defaultWidgetLayout[side]
            for (const key of entries) {
                if (typeof key === "string" && Object.prototype.hasOwnProperty.call(widgetCatalog, key) && !seen.has(key)) {
                    arrangement[side].push(key)
                    seen.add(key)
                }
            }
        }
        for (const side of ["left", "right"]) {
            for (const key of defaultWidgetLayout[side]) {
                if (!seen.has(key))
                    arrangement[side].push(key)
            }
        }
        return arrangement
    }

    function placeWidget(output, key, side, index) {
        const arrangement = widgetLayoutFor(output)
        for (const group of ["left", "right"])
            arrangement[group] = arrangement[group].filter(entry => entry !== key)
        arrangement[side].splice(index, 0, key)
        desktop.saveWidgetArrangement(widgetStorageKey(output), arrangement)
        widgetRevision++
    }

    function resetWidgetLayout(output) {
        desktop.saveWidgetArrangement(widgetStorageKey(output), defaultWidgetLayout)
        widgetRevision++
    }

    function glassRadius(defaultRadius, maximum) {
        if (Look.ownCorners || Look.cut) return Look.outer(0)
        const amount = cornerRoundness / 50
        return amount <= 1 ? 2 + (defaultRadius - 2) * amount
            : defaultRadius + (maximum - defaultRadius) * (amount - 1)
    }

    function changeMonth(offset) {
        const date = new Date(calendarYear, calendarMonth + offset, 1)
        calendarYear = date.getFullYear()
        calendarMonth = date.getMonth()
    }

    function selectTime(minutes) {
        showStopwatch = false
        if (mirror) { primary.selectTime(minutes); return }
        timerDeadline = 0
        focusProjectName = ""
        focusSessionStarted = false
        timerMinutes = minutes
        pausedSeconds = minutes * 60
        timerFinishedUntil = 0
        timerReviewDeadline = 0
    }

    function startFocusTimer(minutes) {
        if (minutes > 0)
            selectTime(minutes)
        if (!timerRunning)
            toggleTimer()
    }

    function toggleTimer() {
        clock = new Date()
        if (mirror) { primary.toggleTimer(); return }
        if (timerRunning) {
            pausedSeconds = remainingSeconds
            timerDeadline = 0
        } else {
            if (pausedSeconds <= 0)
                pausedSeconds = timerMinutes * 60
            timerFinishedUntil = 0
            timerReviewDeadline = 0
            if (!focusSessionStarted) {
                focusProjectName = layouts?.projectContext?.name ?? ""
                focusSessionStarted = true
            }
            timerDeadline = clock.getTime() + pausedSeconds * 1000
        }
    }

    function tick() {
        clock = new Date()
        const now = clock.getTime()
        pruneHistorySnoozes(now)
        if (mirror) {
            // The first rail runs the clock.
        } else if (timerRunning && remainingSeconds === 0) {
            timerDeadline = 0
            focusSessionStarted = false
            pausedSeconds = 0
            showStopwatch = false
            timerReviewDeadline = now + IslandAttention.reviewLifetimeMs
            timerFinishedUntil = now + IslandAttention.visibleMs
            if (session.notifyTimer)
                session.notifyTimer()
            else nativeHub?.post(Language.text("Odak sayacı"), Language.text("Süre doldu"), "focus")
        } else if (timerFinished) {
            const blocked = mode !== "focus" && !(activityGlass.timerAttention && activityGlass.visible)
            timerFinishedUntil = IslandAttention.advanceReview({now, expiry: timerFinishedUntil, deadline: timerReviewDeadline, blocked})
            if (!timerFinishedUntil) {
                timerReviewDeadline = 0
                pausedSeconds = timerMinutes * 60
            }
        }
        if (reminders.length > 0) checkReminders(now)
        if (noticeUntil > 0 && now >= noticeUntil)
            noticeUntil = 0
        if (captureUntil > 0 && now >= captureUntil)
            captureUntil = 0
    }

    function refreshRegions() {
        if (overlaid) {
            // Seen above the game, never in the way of it.
            desktop.updateSurfaces([{ x: -20, y: -20, width: 1, height: 1, radius: 0, inputOnly: true }])
            return
        }
        const surfaces = !islandShown ? [] : wingsShown ? [appsGlass, activityGlass, systemGlass] : [activityGlass]
        for (const widget of [resourcesGlass, batteryGlass, tokenGlass, calendarGlass]) {
            if (wingsShown && widget.visible)
                surfaces.push(widget)
        }
        if (notificationCenter.visible && notificationCenter.enabled)
            surfaces.push(notificationCenter)
        const regions = surfaces.map(surface => {
            const point = surface.mapToItem(null, 0, 0)
            const end = surface.mapToItem(null, surface.width, surface.height)
            return { x: point.x, y: point.y, width: end.x - point.x,
                     height: end.y - point.y, radius: surface.radius }
        })
        // Preserve the visible retreating capsule while the normal island
        // unfolds. When neither surface is ready, the original two-pixel
        // edge guard still accepts a deliberate click.
        if (notched && (!islandShown || peeking && mode === "" || openedByPush && lip.visible)) {
            const top = Math.max(0, lip.y)
            if (lip.visible && lip.shownBottom > top)
                regions.push({ x: lip.x, y: top, width: lip.width, height: lip.shownBottom - top, radius: 0, inputOnly: true })
            else
                regions.push({ x: width / 2 - 120, y: 0, width: 240, height: 2, radius: 0, inputOnly: true })
        }
        desktop.updateSurfaces(regions)
    }

    onModeChanged: {
        if (mode !== "sessions") cloneHistoryFiltersShown = false
        if (mode !== "code") codeText = ""
        if (mode !== "") { screenAction.stop(); cancelCodeRead() }
        if (mode === "code" && !screenToolsAllowed) { mode = ""; return }
        if (mode !== "fileSuggestions") externalFileRuleSuffix = ""
        if (mode !== "profiles") pendingPaletteProfilePreview = null
        if (mode !== "search") compactUnitConverter = false
        if (mode !== "appearanceIntent") appearanceIntentPlan = null
        showPanelTabs = false
        if (mode !== "search") { typedAhead = ""; searchHandoffPending = false }
        if (mode === "") { hadFocus = false; openedByPush = false }
        if (rememberTab && ["activity","overview","sites","sessions","tools","calendar","controls","studio","chat","wallpapers"].includes(mode)) preferences.lastTab = mode
        if (paneSizes[mode]) {
            // A second click can reopen the same page while its exit animation is running.
            if (popover.displayMode === mode)
                popover.displayMode = ""
            popover.displayMode = mode
            Look.page = mode
        }
        Qt.callLater(refreshRegions)
    }
    onCornerRoundnessChanged: Qt.callLater(refreshRegions)
    onIslandShownChanged: Qt.callLater(refreshRegions)
    onNotchedChanged: Qt.callLater(refreshRegions)
    onWidthChanged: Qt.callLater(refreshRegions)
    onHeightChanged: Qt.callLater(refreshRegions)
    onVisibleChanged: Qt.callLater(refreshRegions)

    Connections {
        target: desktop
        ignoreUnknownSignals: true
        function onLaunchFailed(message) { shell.report(message) }
        function onPanelOutputsChanged() {
            if (shell.mirror) return
            if (!monitorSettle.running)
                monitorSettle.activeAtChange = shell.layouts?.activeProfileId ?? ""
            monitorAdapt.stop()
            monitorSettle.restart()
        }
    }
    Timer {
        id: monitorSettle
        property string activeAtChange: ""
        interval: 500
        onTriggered: {
            const count = desktop.panelOutputs?.length ?? 0
            if (count <= 0)
                return
            const proposal = WorkspaceRules.evaluate({
                type: "outputs-changed", previous: shell.knownMonitorCount, next: count
            }, {
                suggestOnSecondMonitor: shell.suggestOnSecondMonitor,
                presentationMode: shell.presentationMode,
                profile: shell.layouts?.projectSuggestion,
                chosenProfileId: shell.monitorSuggestionProfile,
                profiles: shell.layouts?.profiles ?? [],
                adaptOnDisconnect: shell.adaptOnDisconnect,
                activeProfileId: activeAtChange === shell.layouts?.activeProfileId ? activeAtChange : ""
            })
            if (proposal?.rule === "single-monitor-adapt") {
                monitorAdapt.profileId = proposal.profileId
                monitorAdapt.restart()
            }
            if (proposal?.rule === "additional-monitor")
                shell.monitorSuggestedProfileId = proposal.profileId
            else if (count <= 1)
                shell.monitorSuggestedProfileId = ""
            shell.knownMonitorCount = count
        }
    }
    Binding {
        target: shell.nativeHub
        property: "quiet"
        value: shell.focusQuiet || shell.presentationMode
        when: !!shell.nativeHub
    }
    function deviceError(message) {
        if (["controls", "mixer", "sessions"].includes(mode)) report(message)
        else flash("close", message, -1, "#ffad9d", 4500)
    }
    Connections {
        target: shell.nativeHub
        function onNavigate(page) { Qt.callLater(() => shell.toggle(page, true)) }
        function onFailed(reason) {
            shell.deviceError(reason === "notifications" ? Language.text("Windows bildirimlerine erişilemedi.")
                : Language.text("Ses değiştirilemedi. Aygıtı ve ses izinlerini kontrol et."))
        }
    }
    Connections {
        target: typeof prizmaSession === "undefined" ? null : prizmaSession
        ignoreUnknownSignals: true
        function onMicrophoneFeedback(muted) {
            shell.flash(muted ? "mic-muted" : "microphone",
                muted ? Language.text("Mikrofon kapandı") : Language.text("Mikrofon açıldı"),
                -1, muted ? "#ffad9d" : "#a5edc5", 650, {urgent: true, target: "systemMic"})
        }
        function onVolumeFeedback(level, silent) {
            if (shell.osd?.replacesDesktop === false) return
            shell.showVolume(level, silent)
        }
        function onActionFailed(message) { shell.report(message) }
        function onRadioFailed(device) {
            shell.deviceError(Language.text("%1 değiştirilemedi. Aygıt izinlerini kontrol et.").arg(device === "wifi" ? "Wi-Fi" : "Bluetooth"))
        }
        function onBrightnessFailed() {
            shell.deviceError(Language.text("Parlaklık değiştirilemedi. Monitörün DDC/CI ayarını kontrol et veya Karartma’yı seç."))
        }
    }
    Connections {
        target: shell.tools
        ignoreUnknownSignals: true
        function onCaptureSaved(fileUrl) {
            if (shell.presentationMode) return
            // One card for all displays, and with it no need for the island's own notice.
            if (shell.shots) { if (!shell.mirror) shell.shots.offer(fileUrl); return }
            shell.recentCapture = fileUrl
            shell.captureUntil = Date.now() + 6500
        }
    }

    Shortcut { sequence: "Escape"; onActivated: if (shell.mode !== "appearance" || !pane.item?.clearSearch?.()) {
        shell.cancelCodeRead(); shell.mode = ""
    } }
    Shortcut { enabled: !shell.islandOnly && !shell.gameMode; sequence: "Meta+Shift+K"; onActivated: shell.toggle("search") }
    Shortcut { sequence: "Ctrl+Q"; onActivated: shell.requestQuit() }
    Timer { objectName: "panelClockTimer"; running: true; repeat: true; interval: 500; onTriggered: shell.tick() }

    GlassSurface {
        id: notificationCenter
        objectName: "notificationCenterSurface"
        z: 4
        visible: popover.sideHistory && (popover.opened || popover.reveal > 0) && !shell.presentationMode
        enabled: shell.rightHistoryOpened && !shell.presentationMode
        width: Math.min(444 * Look.get("pageSize") / 100, shell.width - 20)
        height: Math.max(0, Math.min(620, shell.height - y - 14))
        x: shell.width - width - 10 + (1 - popover.reveal) * 8
        y: rail.y + rail.height + 10
        opacity: popover.reveal
        deep: true
        material: shell.glassMaterial
        tint: shell.accent
        radius: shell.glassRadius(13, 20)
        onXChanged: Qt.callLater(shell.refreshRegions)
        onYChanged: Qt.callLater(shell.refreshRegions)
        onWidthChanged: Qt.callLater(shell.refreshRegions)
        onHeightChanged: Qt.callLater(shell.refreshRegions)
        onVisibleChanged: Qt.callLater(shell.refreshRegions)
        onEnabledChanged: Qt.callLater(shell.refreshRegions)
        onRadiusChanged: Qt.callLater(shell.refreshRegions)
        ColumnLayout {
            id: notificationHeader
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 4
            RowLayout {
                Layout.fillWidth: true
                spacing: Look.gap
                Text {
                    text: Language.text("Bildirim merkezi")
                    color: shell.ink
                    font { family: shell.typeface; pixelSize: Look.type(16); weight: Font.DemiBold }
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                PanelButton {
                    objectName: "notificationCenterClose"
                    text: Language.text("Kapat")
                    symbol: "close"
                    iconOnly: true
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    accent: shell.accent
                    onClicked: shell.mode = ""
                }
            }
            Text {
                objectName: "notificationCenterLocalOnly"
                Layout.fillWidth: true
                visible: shell.localOnlyHistory
                text: Language.text("Yalnızca Prisma bildirimleri · Sistem bildirimleri desteklenmiyor")
                color: shell.muted
                wrapMode: Text.WordWrap
                font { family: shell.typeface; pixelSize: Look.captionSize }
            }
        }
    }

    Item {
        id: popover
        objectName: "popoverSurface"
        readonly property bool sideHistory: shell.rightHistoryAvailable && !Look.cloneLayout && displayMode === "sessions" && shell.sessionHistory
        readonly property bool opened: !!shell.paneSizes[shell.mode]
        property string displayMode: ""
        property real reveal: opened ? 1 : 0
        readonly property real pageWidth: sideHistory ? notificationCenter.width : Math.min((shell.paneSizes[displayMode]?.[0] ?? 0) * Look.get("pageSize") / 100 + 44, shell.width - 16)
        readonly property real pageHeight: sideHistory ? Math.max(0, notificationCenter.height - notificationHeader.height - 20) : Math.min((shell.paneSizes[displayMode]?.[1] ?? 0) * Look.get("pageSize") / 100,
            Math.max(0, shell.height - rail.y - rail.height - 23))
        readonly property real radius: shell.glassRadius(13, 20)
        // History uses the edge card; other pages unfold from the island.
        parent: sideHistory ? notificationCenter : activityGlass
        z: 1
        visible: opened || reveal > 0
        enabled: opened
        width: sideHistory ? notificationCenter.width : activityGlass.width
        height: sideHistory ? pageHeight : Math.max(0, activityGlass.height - activityGlass.compactHeight)
        clip: true
        opacity: sideHistory ? 1 : reveal
        Behavior on reveal {
            enabled: !shell.motionDisabled
            NumberAnimation { duration: shell.motionDisabled ? 0 : Look.time(275); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0, 0.18, 1, 1, 1] }
        }
        onRevealChanged: {
            if (!opened && reveal <= 0) { displayMode = ""; Look.page = "" }
            Qt.callLater(shell.refreshRegions)
        }
        onVisibleChanged: Qt.callLater(shell.refreshRegions)
        y: sideHistory ? notificationHeader.height + 20 : activityGlass.compactHeight
        onXChanged: if (visible) Qt.callLater(shell.refreshRegions)
        onHeightChanged: if (visible) Qt.callLater(shell.refreshRegions)

        Item {
            id: pageFrame
            anchors.horizontalCenter: parent.horizontalCenter
            width: popover.pageWidth
            // Keep stash actions in the currently visible frame during preview resize.
            height: popover.displayMode === "stash" ? Math.min(popover.pageHeight, popover.height) : popover.pageHeight
        }
        Loader {
            id: pane
            parent: pageFrame
            anchors.fill: parent
            // Wide enough at the sides and below for the island's round corners.
            anchors.leftMargin: Look.cloneLayout && ["overview", "activity", "controls", "sites", "sessions", "clipboard", "tools", "phone", "call", "record"].includes(popover.displayMode) ? 16 : shell.width < 420 || (Look.smoothStructure && ["controls","dashboard","search"].includes(shell.mode)) ? 12 : 21
            anchors.rightMargin: anchors.leftMargin
            anchors.topMargin: 4
            anchors.bottomMargin: Look.cloneLayout && ["overview", "activity", "controls", "sites", "sessions", "clipboard", "tools", "phone", "call", "record"].includes(popover.displayMode) ? 7 : 19
            opacity: 1
            transform: Translate { id: paneEntrance }
            // Durations are selected at animation start. A live policy change must
            // also settle an already-running entrance, not leave a faded pane.
            function finishEntrance() {
                showPane.stop()
                opacity = 1
                paneEntrance.y = 0
            }
            Connections {
                target: shell
                function onMotionDisabledChanged() { if (shell.motionDisabled) pane.finishEntrance() }
            }
            ParallelAnimation {
                id: showPane
                NumberAnimation { target: pane; property: "opacity"; from: 0; to: 1; duration: Look.time(210); easing.type: Easing.OutCubic }
                NumberAnimation {
                    target: paneEntrance; property: "y"
                    from: Look.smoothStructure ? 10 : -16; to: 0; duration: Look.time(Look.smoothStructure ? 200 : 290); easing.type: Easing.OutCubic
                }
            }
            sourceComponent: {
                if (shell.presentationMode && !shell.allowedInPresentation(popover.displayMode)) return null
                switch (popover.displayMode) {
                case "search": return launcherPane
                case "windows": return windowsPane
                case "activity": return activityPane
                case "focus": return focusPane
                case "phone": return phonePane
                case "call": return callPane
                case "controls": return controlsPane
                case "approval": return approvalPane
                case "clipboard": return clipboardPane
                case "clipboardSettings": return snippetsPane
                case "calendar": return calendarPane
                case "appearanceIntent": return appearanceIntentPane
                case "appearance": return appearancePane
                case "rules": return workspaceRulesPane
                case "profiles": return profilesPane
                case "metrics": return metricsPane
                case "system": return systemPane
                case "processes": return processPane
                case "tokens": return tokensPane
                case "sessions": return sessionsPane
                case "studio": return studioPane
                case "sites": return sitesPane
                case "chat": return chatPane
                case "dashboard": return dashboardPane
                case "mail": return mailPane
                case "overview": return overviewPane
                case "day": return dayPane
                case "mixer": return mixerPane
                case "battery": return batteryPane
                case "notes": return notesPane
                case "project": return projectPane
                case "icons": return iconsPane
                case "translate": return translatePane
                case "emoji": return emojiPane
                case "code": return codePane
                case "disk": return diskPane
                case "limits": return limitsPane
                case "updates": return updatesPane
                case "game": return gamePane
                case "tour": return tourPane
                case "record": return recordPane
                case "downloads": return downloadsPane
                case "stash": return stashPane
                case "organizer": return organizerPane
                case "miniExplorer": return shell.miniExplorerAvailable ? miniExplorerPane : null
                case "fileSuggestions": return shell.fileSuggestionsBlocked ? null : fileSuggestionsPane
                case "tools": return toolsPane
                case "wallpapers": return wallpapersPane
                case "widgets": return widgetsPane
                case "widgetPacks": return shell.widgetPacksBlocked ? null : widgetPacksPane
                default: return null
                }
            }
            onLoaded: {
                if (shell.motionDisabled) finishEntrance()
                else showPane.restart()
                if (item.focusSearch && ["search", "windows", "clipboard", "notes", "translate", "emoji", "code", "limits"].includes(shell.mode))
                    Qt.callLater(item.focusSearch)
            }
        }
        Component { id: launcherPane; LauncherPane { panel: shell } }
        Component { id: windowsPane; WindowsPane { panel: shell } }
        Component { id: focusPane; FocusPane { panel: shell } }
        Component { id: phonePane; PhonePane { panel: shell } }
        Component { id: callPane; CallPane { panel: shell } }
        Component { id: activityPane; ActivityPane { panel: shell } }
        Component { id: snippetsPane; NotchToolsPane { tools: shell.tools; panel: shell; currentTab: 1; onHideRequested: shell.mode = "" } }
        Component { id: clipboardPane; ClipboardPane { panel: shell } }
        Component { id: stashPane; StashPane { panel: shell; tools: shell.tools } }
        Component { id: approvalPane; ApprovalPane { panel: shell } }
        Component { id: controlsPane; ControlsPane { panel: shell } }
        Component { id: calendarPane; CalendarPane { panel: shell } }
        Component { id: appearanceIntentPane; AppearanceIntentPane { panel: shell } }
        Component { id: appearancePane; AppearancePane { panel: shell } }
        Component { id: workspaceRulesPane; WorkspaceRulesPane { panel: shell } }
        Component { id: profilesPane; ProfilesPane { panel: shell } }
        Component { id: metricsPane; MetricsPane { panel: shell } }
        Component { id: systemPane; SystemPane { panel: shell } }
        Component { id: processPane; ProcessPane { panel: shell } }
        Component { id: tokensPane; TokensPane { panel: shell } }
        Component { id: sessionsPane; SessionsPane { panel: shell } }
        Component { id: studioPane; DeviceStudioPane { panel: shell } }
        Component { id: sitesPane; SitesPane { panel: shell } }
        Component { id: chatPane; IslandChatPane { panel: shell } }
        Component { id: downloadsPane; DownloadsPane { panel: shell } }
        Component { id: recordPane; RecordPane { panel: shell } }
        Component { id: notesPane; NotesPane { panel: shell } }
        Component { id: iconsPane; IconsPane { panel: shell } }
        Component { id: projectPane; ProjectPane { panel: shell } }
        Component { id: translatePane; TranslatePane { panel: shell } }
        Component { id: diskPane; DiskPane { panel: shell } }
        Component { id: limitsPane; LimitsPane { panel: shell } }
        Component { id: codePane; QrPane { panel: shell } }
        Component { id: emojiPane; EmojiPane { panel: shell } }
        Component { id: updatesPane; UpdatesPane { panel: shell } }
        Component { id: gamePane; GamePane { panel: shell } }
        Component { id: tourPane; TourPane { panel: shell } }
        Component { id: batteryPane; BatteryPane { panel: shell } }
        Component { id: mixerPane; MixerPane { panel: shell } }
        Component { id: dayPane; DayPane { panel: shell } }
        Component { id: dashboardPane; DashboardPane { panel: shell } }
        Component { id: mailPane; MailPane { panel: shell } }
        Component { id: overviewPane; NotchOverviewPane { panel: shell } }
        Component { id: toolsPane; NotchToolsPane { tools: shell.tools; panel: shell; onHideRequested: shell.mode = "" } }
        Component { id: organizerPane; DesktopOrganizerPane { panel: shell } }
        Component { id: miniExplorerPane; MiniExplorerPane { panel: shell } }
        Component { id: fileSuggestionsPane; FileSuggestionsPane { panel: shell } }
        Component { id: wallpapersPane; WallpapersPane { panel: shell } }
        Component { id: widgetsPane; WidgetArrangementPane { panel: shell; bridge: desktop } }
        Component { id: widgetPacksPane; WidgetPacksPane { panel: shell } }
    }

    Item {
        id: rail
        width: parent.width
        // The track card hangs below the rail instead of pushing its neighbours down.
        height: Math.max(28, activityGlass.showsTrackCard ? 34 : activityGlass.compactHeight)
        anchors.top: parent.top
        anchors.topMargin: 9
        readonly property int edge: Math.max(shell.narrow ? 8 : 12, Math.floor((width - 1120) / 2))
        readonly property int gap: Math.max(0, (shell.glassPreferences.widgetSpacing ?? 8) - (shell.width >= 900 ? 0 : 3))
        readonly property var positions: locateWidgets()
        onPositionsChanged: Qt.callLater(shell.refreshRegions)

        function locateWidgets() {
            const result = {}
            const widths = {
                resources: shell.hasMetrics && (shell.cpuPercent >= 0 || shell.memoryPercent >= 0) ? resourcesGlass.width : 0,
                battery: shell.batteryPercent >= 0 ? batteryGlass.width : 0,
                tokens: shell.tokens ? tokenGlass.width : 0,
                calendar: calendarGlass.width
            }
            let start = appsGlass.x + appsGlass.width + gap
            for (const key of shell.widgetLayout.left) {
                if (shell.presentationMode && !shell.presentationWidgets.includes(key)) continue
                const size = widths[key]
                if (size && start + size + gap <= activityGlass.x) {
                    result[key] = { x: start, side: "left" }
                    start += size + gap
                }
            }
            let end = systemGlass.x - gap
            const centerEnd = activityGlass.x + activityGlass.width
            for (const key of shell.widgetLayout.right) {
                if (shell.presentationMode && !shell.presentationWidgets.includes(key)) continue
                const size = widths[key]
                if (size && end - size - gap >= centerEnd) {
                    result[key] = { x: end - size, side: "right" }
                    end -= size + gap
                }
            }
            return result
        }
        readonly property int controlSize: width < 400 ? 20 : 22
        readonly property int wingWidth: Math.min(shell.width >= 900 ? 150 : 128, Math.floor((width - activityGlass.compactWidth - 2 * edge - 12) / 2))

        GlassSurface {
            id: appsGlass
            objectName: "appsGlass"
            visible: shell.wings > 0
            // Under an open page of clear glass they would show through.
            opacity: Look.frosted && shell.mode && !shell.rightHistoryOpened ? 0 : shell.wings
            transform: Translate { y: -40 * (1 - shell.wings) }
            width: rail.wingWidth + (shell.width >= 800 ? 22 : 0)
            height: 28
            material: shell.glassMaterial
            radius: shell.glassRadius(8, height / 2)
            anchors.left: parent.left
            anchors.leftMargin: rail.edge
            anchors.verticalCenter: parent.verticalCenter
            tint: shell.accent
            shade: shell.leftGlass
            slim: true

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 5
                anchors.rightMargin: 5
                spacing: 1
                Item { Layout.fillWidth: true }

                PanelButton {
                    soft: true
                    objectName: "launchButton"
                    text: Language.text("Uygulama ara")
                    symbol: "search"
                    accent: shell.accent
                    iconOnly: true
                    selected: shell.mode === "search"
                    iconSize: 13
                    Layout.preferredWidth: rail.controlSize
                    Layout.preferredHeight: 24
                    onClicked: shell.toggle("search")
                }
                PanelButton {
                    soft: true
                    objectName: "windowsButton"
                    text: Language.text("Pencereler ve masaüstleri")
                    symbol: "windows"
                    accent: shell.accent
                    iconOnly: true
                    selected: shell.mode === "windows"
                    iconSize: 13
                    Layout.preferredWidth: rail.controlSize
                    Layout.preferredHeight: 24
                    onClicked: shell.toggle("windows")
                }
                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 10
                    Layout.leftMargin: 2
                    Layout.rightMargin: 2
                    color: Qt.alpha(shell.ink, 0.13)
                }
                Repeater {
                    model: shell.favorites
                    delegate: PanelButton {
                        required property int index
                        required property var modelData
                        readonly property var style: shell.appIcons[modelData.id]
                        visible: index < Math.max(1, Math.floor((appsGlass.width - 2 * rail.controlSize - 14) / (rail.controlSize + 1)))
                        text: modelData.name
                        glyph: modelData.icon
                        symbol: style ? style[0] : ""
                        iconInk: style ? style[1] : shell.ink
                        appIcon: true
                        iconOnly: true
                        iconSize: 16
                        Layout.preferredWidth: rail.controlSize
                        Layout.preferredHeight: 24
                        onClicked: shell.launch(modelData.id)
                    }
                }
                Item { Layout.fillWidth: true }
            }
        }

        RailWidget {
            id: resourcesGlass
            width: 103
            panel: shell
            placement: rail.positions.resources
            railHeight: appsGlass.height
            railRadius: appsGlass.radius
            emphasis: resourcesButton.hovered || resourcesButton.activeFocus
                || (shell.mode === "metrics" && shell.metricsSource === "resources") ? 1 : 0

            Button {
                id: resourcesButton
                objectName: "resourcesButton"
                anchors.fill: parent
                Accessible.name: Language.text("İşlemci ve bellek")
                padding: Look.unit
                hoverEnabled: true
                background: null
                onClicked: shell.showMetrics("resources")
                HoverHandler { cursorShape: Qt.PointingHandCursor }

                contentItem: RowLayout {
                    spacing: Look.unit
                    Item { Layout.fillWidth: true }
                    MetricReading {
                        objectName: "cpuReading"
                        symbol: "cpu"
                        value: shell.cpuPercent
                        tint: "#f3bd9f"
                    }
                    Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 11; color: "#35ffffff" }
                    MetricReading {
                        symbol: "memory"
                        value: shell.memoryPercent
                        tint: "#d3c4fc"
                    }
                    Item { Layout.fillWidth: true }
                }
            }
        }

        ActivityIsland {
            id: activityGlass
            z: 1
            expanded: popover.opened && !popover.sideHistory
            expandedWidth: popover.pageWidth
            expandedHeight: compactHeight + popover.pageHeight
            panel: shell
            // Resting in the rail, attached to the screen edge as a notch, or out of sight above it.
            // Start just outside the visible edge instead of spending the
            // first frames travelling unseen. The shape, fade and slide settle together.
            y: shell.islandShown ? (shell.notched ? -rail.y : 0) : -rail.y - compactHeight - 12
            attached: shell.notched
            visible: y > -rail.y - compactHeight - 11
            opacity: shell.islandShown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: shell.motionDisabled ? 0 : Look.time(260); easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: shell.motionDisabled ? 0 : Look.time(285); easing.type: Easing.OutCubic } }
            onYChanged: Qt.callLater(shell.refreshRegions)
            anchors.horizontalCenter: parent.horizontalCenter
            onWidthChanged: Qt.callLater(shell.refreshRegions)
            onHeightChanged: Qt.callLater(shell.refreshRegions)
            onRadiusChanged: Qt.callLater(shell.refreshRegions)
        }

        GlassSurface {
            id: systemGlass
            objectName: "systemGlass"
            visible: shell.wings > 0
            // Under an open page of clear glass they would show through.
            opacity: Look.frosted && shell.mode && !shell.rightHistoryOpened ? 0 : shell.wings
            transform: Translate { y: -40 * (1 - shell.wings) }
            readonly property bool showNotificationButton: shell.rightHistoryAvailable && !shell.presentationMode && width >= 112
            readonly property int buttonSize: Math.min(rail.controlSize, Math.max(16, Math.floor((width - 16) / (showNotificationButton ? 6 : 5))))
            width: rail.wingWidth
            height: appsGlass.height
            material: shell.glassMaterial
            radius: appsGlass.radius
            anchors.right: parent.right
            anchors.rightMargin: rail.edge
            anchors.verticalCenter: parent.verticalCenter
            tint: shell.accent
            shade: shell.rightGlass
            slim: true

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 5
                anchors.rightMargin: 5
                spacing: 1
                Item { Layout.fillWidth: true }

                PanelButton {
                    soft: true
                    objectName: "profilesButton"
                    visible: !shell.nativeShell
                    text: shell.monitorRuleHint || Language.text("Masaüstü profilleri")
                    symbol: "layouts"
                    iconOnly: true
                    iconSize: 13
                    accent: shell.accent
                    selected: shell.mode === "profiles"
                    hasIndicator: !!shell.monitorRuleHint || !!shell.layouts.projectSuggestion?.id || (!shell.presentationMode && !shell.safeMode && !!shell.layouts.resumeSuggestion?.id)
                    Layout.preferredWidth: systemGlass.buttonSize
                    Layout.preferredHeight: 24
                    onClicked: shell.toggle("profiles")
                }
                PanelButton {
                    soft: true
                    objectName: "appearanceButton"
                    text: Language.text("Görünüm · ") + shell.appearance.name + (shell.contextProposal ? " · " + Language.text("Bağlam önerisi") : "")
                    symbol: "appearance"
                    iconOnly: true
                    iconSize: 13
                    accent: shell.accent
                    selected: shell.mode === "appearance"
                    hasIndicator: !!shell.contextProposal
                    Layout.preferredWidth: systemGlass.buttonSize
                    Layout.preferredHeight: 24
                    onClicked: shell.toggle("appearance")
                }
                PanelButton {
                    soft: true
                    objectName: "controlsButton"
                    text: Language.text("Hızlı ayarlar")
                    symbol: shell.session.muted ? "muted" : "volume"
                    iconOnly: true
                    iconSize: 13
                    accent: shell.accent
                    selected: shell.mode === "controls"
                    Layout.preferredWidth: systemGlass.buttonSize
                    Layout.preferredHeight: 24
                    onClicked: shell.toggle("controls")
                }
                PanelButton {
                    soft: true
                    objectName: visible ? "calendarButton" : ""
                    visible: !calendarGlass.visible
                    text: Language.text("Takvim")
                    symbol: "calendar"
                    iconOnly: true
                    iconSize: 13
                    accent: shell.accent
                    selected: shell.mode === "calendar"
                    Layout.preferredWidth: systemGlass.buttonSize
                    Layout.preferredHeight: 24
                    onClicked: shell.toggle("calendar")
                }
                PanelButton {
                    soft: true
                    objectName: "notificationCenterButton"
                    visible: systemGlass.showNotificationButton
                    text: Language.text("Bildirim merkezi")
                    symbol: "bell"
                    iconOnly: true
                    iconSize: 13
                    accent: shell.accent
                    selected: shell.mode === "sessions" && shell.sessionHistory
                    Layout.preferredWidth: systemGlass.buttonSize
                    Layout.preferredHeight: 24
                    onClicked: shell.toggleNotificationCenter()
                }
                PanelButton {
                    soft: true
                    objectName: "quitPanelButton"
                    text: Language.text("Prisma’yı kapat")
                    symbol: "power"
                    iconOnly: true
                    iconSize: 13
                    iconInk: hovered ? "#ffc3ba" : "#eeeae5"
                    accent: "#ffc3ba"
                    Layout.preferredWidth: systemGlass.buttonSize
                    Layout.preferredHeight: 24
                    onClicked: shell.requestQuit()
                }
                Item { Layout.fillWidth: true }
            }
        }

        RailWidget {
            id: calendarGlass
            objectName: "calendarGlass"
            width: 52
            panel: shell
            placement: rail.positions.calendar
            railHeight: systemGlass.height
            railRadius: systemGlass.radius
            emphasis: calendarButton.hovered || calendarButton.activeFocus || shell.mode === "calendar" ? 1 : 0

            Button {
                id: calendarButton
                objectName: calendarGlass.visible ? "calendarButton" : ""
                anchors.fill: parent
                Accessible.name: Language.text("Takvim")
                hoverEnabled: true
                padding: 0
                onClicked: shell.toggle("calendar")
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                background: null
                contentItem: Text {
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: Language.locale().toString(shell.clock, "d MMM")
                    color: shell.ink
                    font { family: shell.typeface; pixelSize: Look.type(10); weight: Font.Medium }
                }
            }
        }

        RailWidget {
            id: batteryGlass
            width: 56
            panel: shell
            placement: rail.positions.battery
            railHeight: systemGlass.height
            railRadius: systemGlass.radius
            emphasis: batteryButton.hovered || batteryButton.activeFocus
                || (shell.mode === "metrics" && shell.metricsSource === "battery") ? 1 : 0

            Button {
                id: batteryButton
                objectName: "batteryButton"
                anchors.fill: parent
                Accessible.name: Language.text("Pil ") + shell.batteryPercent + "%"
                padding: 0
                hoverEnabled: true
                background: null
                onClicked: shell.toggle("battery", true)
                HoverHandler { cursorShape: Qt.PointingHandCursor }

                contentItem: Item {
                    MetricReading {
                        anchors.centerIn: parent
                        symbol: shell.metrics.charging ? "charging" : "battery"
                        value: shell.batteryPercent
                        tint: shell.batteryPercent <= 20 ? "#ffad9d" : "#b6e4c4"
                    }
                }
            }
        }

        RailWidget {
            id: tokenGlass
            width: 64
            panel: shell
            placement: rail.positions.tokens
            railHeight: systemGlass.height
            railRadius: systemGlass.radius
            emphasis: tokenButton.hovered || tokenButton.activeFocus || shell.mode === "tokens" ? 1 : 0

            Button {
                id: tokenButton
                objectName: "tokenUsageButton"
                anchors.fill: parent
                Accessible.name: shell.usageBrand.title + Language.text(" · Bugünkü token kullanımı")
                hoverEnabled: true
                padding: 0
                background: null
                onClicked: shell.toggle("tokens")
                HoverHandler { cursorShape: Qt.PointingHandCursor }

                contentItem: Item {
                    Row {
                        anchors.centerIn: parent
                        spacing: 5
                        SymbolIcon {
                            width: 14
                            height: 14
                            objectName: "usageProviderIcon"
                            name: shell.usageBrand.icon
                            ink: shell.usageBrand.color
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            objectName: "tokenWidgetReading"
                            text: shell.measuredTokens.length ? shell.shortTokens(shell.tokenCount) : shell.usageBrand.title
                            color: shell.ink
                            anchors.verticalCenter: parent.verticalCenter
                            font { family: shell.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
                        }
                    }
                }
            }
        }
    }
}
