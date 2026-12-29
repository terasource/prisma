pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "ProfilePalette.js" as ProfilePalette
import "Tones.js" as Tones
import "QuickAnswers.js" as Answers
import "Reminders.js" as Reminders
import "AppearanceIntent.js" as AppearanceIntent
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: launcher
    required property var panel
    // The very same launcher can be mounted in the dock's own popup. Never
    // emulate the notch's search mode just to fetch private local results.
    property bool dockHosted: false
    property bool hostedActive: false
    property var dismiss: null
    property string localStatus: ""
    readonly property bool entryActive: visible && (dockHosted ? hostedActive : panel.mode === "search")
    function closeLauncher() {
        if (dockHosted) dismiss?.()
        else panel.mode = ""
    }
    function report(message) {
        if (dockHosted) localStatus = message
        else panel.report(message)
    }
    function clearStatus() {
        if (dockHosted) localStatus = ""
        else panel.statusText = ""
    }
    function handoffReview(action) {
        // These deliberate commands need the existing notch review flow.
        if (!dockHosted) return action()
        const destination = panel
        closeLauncher()
        destination.mode = "search"
        return action()
    }
    readonly property var library: typeof prizmaWorkspaceLibrary === "undefined" ? null : prizmaWorkspaceLibrary
    readonly property var pinnedApps: desktop.launcherPins ?? desktop.favorites()
    readonly property var sessionActions: desktop.sessionActions
    readonly property var deviceStudio: typeof prizmaDeviceStudio === "undefined" ? null : prizmaDeviceStudio
    readonly property bool presentation: panel.presentationMode ?? false
    readonly property string searchKind: /^(?:pencere(?:ler)?|windows?)(?:\s|$)/.test(normalized(query.text)) ? "windows"
        : /^(?:ses cikisi|audio output|output)(?:\s|$)/.test(normalized(query.text)) ? "audio" : ""
    onSearchKindChanged: {
        if (presentation || !entryActive) return
        if (searchKind === "windows")
            panel.layouts?.refreshWindows?.(panel.outputName)
        if (searchKind === "audio")
            deviceStudio?.refreshAudio()
    }
    property bool confirmingSleep: false
    readonly property bool fileScopeAllowed: !presentation && !panel.safeMode
        && panel.tools?.clipboardPrivate !== true && panel.tools?.presentationMode !== true && files?.blocked !== true
    readonly property bool localFilesAllowed: entryActive && fileScopeAllowed
    readonly property var recentFiles: localFilesAllowed ? library?.recentFiles ?? [] : []
    readonly property var savedSites: library?.sites ?? []
    readonly property var files: typeof prizmaFiles === "undefined" ? null : prizmaFiles
    readonly property var steam: typeof prizmaSteam === "undefined" ? null : prizmaSteam
    readonly property var rates: typeof prizmaRates === "undefined" ? null : prizmaRates
    // An explicitly requested unit tool never performs file/app/network search.
    readonly property bool localUnitMode: !presentation && Answers.isUnitCommand(query.text)
    readonly property bool profileQueryMode: !presentation && ProfilePalette.recognizes(query.text)
    onLocalUnitModeChanged: if (!dockHosted && panel && panel.mode === "search") panel.compactUnitConverter = localUnitMode
    // "dosya rapor" looks only at files.
    readonly property string fileQuery: !localFilesAllowed || localUnitMode || profileQueryMode ? "" : query.text.replace(/^\s*(?:dosya|file)\s+/i, "")
    readonly property bool onlyFiles: localFilesAllowed && fileQuery !== query.text && !localUnitMode && !profileQueryMode
    // Switching into/out of privacy never replays a query typed in the other mode.
    property bool fileScopeReady: false
    // Revoke queued input even if the animated pane is not visible yet.
    onFileScopeAllowedChanged: if (fileScopeReady && !dockHosted) panel.typedAhead = ""
    onLocalFilesAllowedChanged: if (fileScopeReady && query) {
        query.clear()
        if (localFilesAllowed && dockHosted) library?.refreshRecentFiles()
    }
    onEntryActiveChanged: if (fileScopeReady) {
        if (entryActive && !dockHosted) Qt.callLater(takeTyped)
        else if (!entryActive) {
            library?.cancelVoiceSearch?.()
            files?.search("")
        }
    }
    onFileQueryChanged: {
        if (dockHosted && !hostedActive) return
        files?.search(fileQuery)
        if (fileQuery.trim().length >= 2 && !onlyFiles) steam?.refresh()
    }
    readonly property var answer: presentation || profileQueryMode ? null : Answers.answer(query.text, rates?.rates, panel.language)
    readonly property var results: localUnitMode ? withExtras([], answer, []) : withExtras(buildResults(query.text), answer, localFilesAllowed && fileQuery.trim().length >= 3 ? files?.results ?? [] : [])
    readonly property bool searching: query.text.trim() !== ""
    readonly property bool workspaceHome: Look.workspaceLayout === true && width >= 550
        && !presentation && !panel.safeMode
    readonly property bool workspaceDockStart: workspaceHome && dockHosted
    readonly property bool refractStart: dockHosted && Look.refractLayout && !presentation && !panel.safeMode
    readonly property bool smoothStart: Look.layoutId === "smooth" && !presentation && !panel.safeMode
    readonly property bool workspacePrivate: panel.tools?.clipboardPrivate === true || panel.tools?.presentationMode === true
    readonly property var workspaceMedia: workspaceHome && !workspacePrivate && entryActive && !searching
        && page === "home" ? panel.session?.media ?? ({}) : ({})
    readonly property bool workspaceMediaReady: workspaceMedia.available === true
    function workspaceTransport(action) {
        if (!workspaceHome || workspacePrivate || !workspaceMediaReady || !entryActive || searching || page !== "home") return
        const allowed = action === "Previous" ? workspaceMedia.previous === true
            : action === "Next" ? workspaceMedia.next === true
            : action === "PlayPause" && (workspaceMedia.playing ? workspaceMedia.pausable === true : workspaceMedia.playable === true)
        if (!allowed) return
        if (typeof panel.session.mediaCommandFor === "function")
            panel.session.mediaCommandFor(String(workspaceMedia.sourceId ?? ""), action)
        else panel.session.mediaCommand(action)
    }
    // Read by the lists below, so that they follow an installed or removed program.
    readonly property int appsRevision: desktop.appsRevision ?? 0
    readonly property var systemCommands: appsRevision >= 0 && typeof desktop.systemSettingsCommands === "function"
        ? desktop.systemSettingsCommands() : []
    readonly property var hiddenApps: Look.list("appsHidden")
    readonly property bool plain: page !== "editor" && page !== "remove"
    property var leavingApp: null
    // A bounded, editable Start grid: pins first, then real unhidden apps.
    // The full application list and search remain available below.
    function refractApps() {
        const catalog = typeof desktop.allApps === "function" ? desktop.allApps() : desktop.search("")
        const seen = new Set()
        return unhidden(Array.from(pinnedApps).concat(Array.from(catalog))).filter(app => {
            if (!app.id || seen.has(app.id)) return false
            seen.add(app.id)
            return true
        }).slice(0, Math.max(12, pinnedApps.length))
    }
    function unhidden(apps) { return appsRevision < 0 || !hiddenApps.length ? apps : Array.from(apps).filter(app => !hiddenApps.includes(app.id)) }
    function hideApp(app, hidden) { panel.customizeEntry("appsHidden", app.id, hidden) }
    function askRemoval(app) { leavingApp = app; clearStatus(); navigate("remove") }
    function openMenu(app, item, x, y) {
        if (!entryActive || presentation || !app || app.action) return
        appMenu.app = app
        const spot = item.mapToItem(launcher, x, y)
        appMenu.popup(launcher, Math.max(0, Math.min(spot.x, width - appMenu.width)), Math.max(0, Math.min(spot.y, height - appMenu.implicitHeight)))
    }
    PanelMenu {
        id: appMenu
        objectName: "launcherAppMenu"
        property var app: null
        readonly property bool pinned: launcher.pinnedApps.some(entry => entry.id === app?.id)
        readonly property bool hidden: launcher.hiddenApps.includes(app?.id)
        PanelMenuItem { text: Language.text("Aç"); onTriggered: launcher.activate(appMenu.app) }
        PanelMenuItem {
            objectName: "appMenuPin"
            text: appMenu.pinned ? Language.text("Sabitlemeyi kaldır") : Language.text("Başlata sabitle")
            onTriggered: desktop.setLauncherPinned(appMenu.app.id, !appMenu.pinned)
        }
        PanelMenuItem {
            objectName: "appMenuHide"
            text: appMenu.hidden ? Language.text("Listede göster") : Language.text("Listeden gizle")
            onTriggered: launcher.hideApp(appMenu.app, !appMenu.hidden)
        }
        PanelMenuItem {
            objectName: "appMenuRemove"
            text: Language.text("Bilgisayardan kaldır…")
            enabled: !!launcher.panel.removal && launcher.panel.removal.stage !== "removing"
            onTriggered: launcher.askRemoval(appMenu.app)
        }
    }
    Connections {
        target: launcher.panel?.removal ?? null
        ignoreUnknownSignals: true
        function onRemoved() { if (launcher.page === "remove") launcher.navigate("apps") }
    }
    readonly property var displayedResults: searching ? results
        : page === "apps" ? unhidden(typeof desktop.allApps === "function" ? desktop.allApps() : desktop.search(""))
        : page === "hidden" ? desktop.allApps().filter(app => hiddenApps.includes(app.id))
        : page === "files" ? fileResults()
        : page === "sites" ? siteResults()
        : []
    property string page: "home"
    property int editingSite: -1
    spacing: 9

    Component.onCompleted: { fileScopeReady = true; if (localFilesAllowed) library?.refreshRecentFiles(); if (!dockHosted) { Qt.callLater(takeTyped); panel.compactUnitConverter = localUnitMode } }
    readonly property string typedAhead: panel?.typedAhead ?? ""
    onTypedAheadChanged: if (!dockHosted) Qt.callLater(takeTyped)
    function takeTyped() {
        // The loader can exist before the island's visibility animation has
        // begun. Wait for its active file scope, whose initial transition
        // clears the field, rather than consuming the first key prematurely.
        if (!entryActive) return
        const letters = panel?.typedAhead ?? ""
        if (letters) {
            panel.typedAhead = ""
            query.insert(query.length, letters)
            query.cursorPosition = query.length
        }
        if (letters || panel.searchHandoffPending) query.forceActiveFocus()
        // Ask the compositor for the keyboard only after the field can take
        // it, including if privacy invalidated all the queued letters.
        if (panel.searchHandoffPending) panel.searchHandoffPending = false
    }

    Component.onDestruction: {
        if (entryActive) { library?.cancelVoiceSearch?.(); files?.search("") }
        if (panel && !dockHosted) panel.compactUnitConverter = false
    }
    Connections {
        target: launcher.library
        ignoreUnknownSignals: true
        function onVoiceResult(text) { if (launcher.entryActive) { query.text = text; query.forceActiveFocus() } }
        function onVoiceError(message) { if (launcher.entryActive) launcher.report(Language.text(message)) }
    }

    function focusSearch() { query.forceActiveFocus() }

    function navigate(next) {
        page = next
        query.clear()
        appList.currentIndex = 0
    }

    function fileResults() {
        return !localFilesAllowed ? [] : Array.from(recentFiles, file => ({
            action: "file", path: file.path, name: file.name, detail: file.detail, fileIcon: file.icon
        }))
    }

    function siteResults() {
        return presentation || (workspaceHome && workspacePrivate) ? [] : Array.from(savedSites, (site, index) => ({
            action: "site", siteIndex: index, name: site.name, detail: site.detail, icon: "globe"
        }))
    }

    function editSite(index) {
        navigate("editor")
        editingSite = index
        const site = savedSites[index]
        siteName.text = site?.name ?? ""
        siteAddress.text = site?.url ?? ""
        siteAddress.forceActiveFocus()
    }

    function saveSite() {
        if (library?.saveSite(editingSite, siteName.text, siteAddress.text)) {
            clearStatus()
            navigate("sites")
        } else {
            report(Language.text("Geçerli bir web adresi girin."))
        }
    }

    function normalized(value) {
        return String(value ?? "").trim().toLowerCase().replace(/ı/g, "i")
            .normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    }

    function withExtras(base, answer, found) {
        if (presentation || profileQueryMode) return base
        const errors = {
            syntax: ["Birim dönüştürücü", "Örnek: birim 5 km -> m"],
            incompatible: ["Birimler birbiriyle uyumlu değil", "Aynı türden iki birim seç"],
            unknown: ["Birim tanınmadı", "Örnek: birim 5 km -> m"],
            "ambiguous-data": ["Bit ve bayt ayrımı belirsiz", "MB bayt, Mbit bit, MiB ikili bayt"],
            temperature: ["Mutlak sıfırın altında sıcaklık", "En düşük sıcaklık 0 K"],
            range: ["Sayı güvenli aralıkta değil", "Daha küçük bir sayı gir"]
        }
        const families = { length: "Uzunluk", mass: "Kütle", volume: "Hacim", area: "Alan", speed: "Hız",
            data: "Veri boyutu", time: "Zaman", temperature: "Sıcaklık" }
        let first = []
        if (answer?.kind === "unit-info") {
            const info = errors[answer.error] ?? errors.syntax
            first = [{action: "unit-info", name: Language.text(info[0]), detail: Language.text(info[1]), icon: "ruler"}]
        } else if (answer) {
            const context = answer.kind === "currency" && rates?.day
                ? Language.text("Avrupa Merkez Bankası, %1").arg(rates.day) + " · "
                : answer.kind === "unit" && families[answer.family]
                ? Language.text(families[answer.family]) + " · " : ""
            first = [{ action: "copy", value: answer.copy, name: answer.text,
                icon: ({ currency: "currency", unit: "ruler" })[answer.kind] ?? "calculator",
                detail: context + Language.text("Enter sonucu kopyalar") }]
        }
        if (localUnitMode) return first
        const known = new Set(base.map(entry => entry.path).filter(Boolean))
        const listed = Array.from(found).filter(file => !known.has(file.path)).map(file => ({
            action: "found", path: file.path, name: file.name, detail: file.detail, fileIcon: file.icon, folder: file.folder }))
        return first.concat(onlyFiles ? base.filter(entry => entry.action === "file") : base, listed)
    }

    function systemSettingResults(queryText) {
        if (presentation || !queryText) return []
        const scope = /^(?:system settings|sistem ayarlari|os settings)(?: (.*))?$/.exec(queryText)
        const filter = scope ? (scope[1] || "").trim() : queryText
        return systemCommands.filter(command => {
            const terms = [command.label, Language.text(command.label), ...command.aliases].map(normalized)
            return scope ? !filter || terms.some(term => term.includes(filter)) : terms.includes(filter)
        }).map(command => ({ action: "system-setting", id: command.id, name: Language.text(command.label),
            detail: Language.text("İşletim sistemi ayarını aç · Enter"), icon: command.icon || "gear" }))
    }

    function profilePreviewResult(candidate) {
        return {action:"profile-preview", candidate, id:candidate.id, name:candidate.label, icon:"layouts",
            detail:[Language.text("Düzeni önizle · Enter"), ...candidate.projectLabels,
                Language.text("%1 pencere").arg(candidate.windows)].filter(Boolean).join(" · ")}
    }
    function buildResults(input) {
        if (!panel)
            return []
        const queryText = normalized(input)
        const actions = []
        if (presentation)
            return AppearanceIntent.resolveDock(input) ? [{action:"appearance-intent-info", name:Language.text("Dock yerleşimi önizlemesi kullanılamıyor"), icon:"timer"}] : desktop.search(input)
        const profileRequest = ProfilePalette.parse(input)
        if (ProfilePalette.recognizes(input)) {
            if (!profileRequest) return [{action:"profile-preview-info", name:Language.text("Geçersiz profil sorgusu"), icon:"layouts"}]
            if (!panel.paletteProfilePreviewAllowed)
                return [{action:"profile-preview-info", name:Language.text("Profil önizlemesi kullanılamıyor"), icon:"layouts"}]
            const matches = ProfilePalette.candidates(panel.layouts?.profiles, profileRequest)
            return matches.length ? matches.map(profilePreviewResult) : [{action:"profile-preview-info", name:Language.text("Eşleşen profil yok"), icon:"layouts"}]
        }
        if ((panel.safeMode || panel.mirror) && AppearanceIntent.resolveDock(input)) return [{action:"appearance-intent-info", name:Language.text("Dock yerleşimi önizlemesi kullanılamıyor"), icon:"timer"}]
        if (!panel.safeMode && !panel.mirror) {
            const intent = AppearanceIntent.resolve(input)
            if (intent) return [{ action: "appearance-intent", phrase: input,
                name: Language.text(intent.intent), detail: Language.text("Görünümü önizle · Enter"), icon: "appearance" }]
            const dock = AppearanceIntent.resolveDock(input)
            if (dock) {
                const candidate = panel.dockClockPreview(input)
                return candidate ? [{action:"appearance-intent", phrase:input, name:Language.text(dock.intent),
                    detail:Language.text("Genel dock yerleşimini önizle · Enter"), icon:"timer"}]
                    : [{action:"appearance-intent-info", name:Language.text(panel.dockClockReviewAvailable ? "Saat zaten bu tarafta" : "Dock yerleşimi önizlemesi kullanılamıyor"), icon:"timer"}]
            }
            const today = panel.todayPlacementAvailable ? AppearanceIntent.resolveToday(input) : null
            if (today) return [{ action: "appearance-intent", phrase: input,
                name: Language.text(today.intent), detail: Language.text("Bugün yerleşimini önizle · Enter"), icon: "calendar" }]
        }
        actions.push(...systemSettingResults(queryText))
        if (queryText.length >= 2) {
            const steamOnly = /^steam( |$)/.test(queryText)
            const needle = steamOnly ? queryText.slice(5).trim() : queryText
            for (const game of steam?.games ?? []) {
                if (normalized(game.name).includes(needle))
                    actions.push({action:"steam", steamId:game.steamId, name:game.name, detail:"Steam", icon:"gamepad"})
            }
            if (steamOnly && actions.length) return actions
        }
        const web = /^\s*(gh|yt)\s+(.+)$/i.exec(input.trim())
        if (web) {
            const github = web[1].toLowerCase() === "gh"
            const url = github ? "https://github.com/search?q=" : "https://www.youtube.com/results?search_query="
            return [{ action: "web", name: github ? "GitHub" : "YouTube", detail: web[2],
                url: url + encodeURIComponent(web[2]), icon: "globe" }]
        }
        if (!panel.safeMode && /^(tema|theme)( |$)/.test(queryText)) {
            const filter = queryText.replace(/^(tema|theme) */, "")
            return panel.availableThemes.concat(panel.ownThemes)
                .filter(theme => normalized(theme.name).includes(filter) || normalized(Language.text(theme.name)).includes(filter))
                .map(theme => ({ action: "theme", theme, name: Language.text(theme.name), detail: Language.text(theme.about || "Tema"), icon: "appearance" }))
        }
        const suggestion = panel.layouts?.projectSuggestion
        const pages = [
            { mode: "dashboard", name: Language.text("Ana sayfa"), icon: "grid", aliases: ["home", "ana sayfa", "dashboard"] },
            { mode: "appearance", name: Language.text("Ayarlar"), icon: "gear", aliases: ["settings", "ayarlar"] },
            { mode: "profiles", name: Language.text("Profil seç"), icon: "layouts",
              aliases: ["profiller", "profil sec", "profil degistir", "profiles", "switch profile"] },
            { mode: "windows", name: Language.text("Pencerelerde ara"), icon: "windows",
              aliases: ["pencere", "pencereler", "window", "windows"] },
            { mode: "controls", name: Language.text("Ses denetimleri"), icon: "volume",
              aliases: ["ses", "ses denetimleri", "audio", "volume"] },
            { mode: "processes", name: Language.text("Süreç listesi (salt okunur)"), icon: "terminal",
              aliases: ["processes", "process list", "surecler", "surec listesi", "prizma gorev yoneticisi"] }
        ]
        for (const command of pages) {
            if (command.aliases.includes(queryText))
                actions.push({ action: "panel", mode: command.mode, name: command.name, icon: command.icon })
        }
        const reminder = panel.planner ? Reminders.parse(input, Date.now()) : null
        if (reminder)
            actions.push({ action: "remind", at: reminder.at, value: reminder.text, name: reminder.text,
                detail: Language.text("Hatırlat: ") + panel.momentText(reminder.at), icon: "timer" })
        if (["emoji", "simge", "sembol", "symbol", "symbols"].includes(queryText) && panel.emoji)
            actions.push({ action: "panel", mode: "emoji", name: Language.text("Emoji ve simgeler"), detail: "Meta+Shift+E", icon: "smile" })
        if (["disk", "disk temizligi", "temizlik", "temizle", "disk space", "clean"].includes(queryText) && panel.disk)
            actions.push({ action: "panel", mode: "disk", name: Language.text("Disk temizliği"), icon: "trash" })
        if (["sinir", "sinirlar", "sure siniri", "sure sinirlari", "limit", "limits"].includes(queryText) && panel.timeLimits)
            actions.push({ action: "panel", mode: "limits", name: Language.text("Süre sınırları"), icon: "timer" })
        if (["dikte", "konusarak yaz", "sesle yaz", "dictation"].includes(queryText) && panel.dictation)
            actions.push({ action: "settings", section: 6, name: Language.text("Konuşarak yazma"), detail: Language.text("Ayarlar"), icon: "microphone" })
        if (["karekod", "qr", "qr kod", "qr code"].includes(queryText) && panel.screenTools)
            actions.push({ action: "panel", mode: "code", name: Language.text("Karekod"), icon: "scan" })
        if (["guncelleme", "guncellemeler", "guncelle", "update", "updates"].includes(queryText) && panel.updates?.available)
            actions.push({ action: "panel", mode: "updates", name: Language.text("Güncellemeler"), icon: "refresh" })
        if (["oyun", "oyun paneli", "fps", "game"].includes(queryText) && panel.game)
            actions.push({ action: "panel", mode: "game", name: Language.text("Oyun paneli"), detail: "Meta+Shift+G", icon: "gamepad" })
        if (["kayit", "kaydet", "ekran kaydi", "record", "screen recording"].includes(queryText))
            actions.push({ action: "panel", mode: "record", name: Language.text("Ekran kaydı"), detail: "Meta+Shift+R", icon: "record" })
        if (["indirilenler", "indirme", "indirmeler", "downloads"].includes(queryText))
            actions.push({ action: "panel", mode: "downloads", name: Language.text("İndirilenler"), icon: "download" })
        if (["renk", "renk sec", "renk secici", "color", "pick color"].includes(queryText))
            actions.push({ action: "screen", what: "color", name: Language.text("Renk seç"), detail: "Meta+Shift+C", icon: "dropper" })
        if (["yazi", "yazi kopyala", "ocr", "metin", "copy text"].includes(queryText))
            actions.push({ action: "screen", what: "text", name: Language.text("Yazı kopyala"), detail: "Meta+Shift+T", icon: "scan" })
        if (["proje", "projeler", "proje modu", "project", "projects"].includes(queryText))
            actions.push({ action: "panel", mode: "project", name: Language.text("Proje sayfası"), icon: "folder" })
        if (["cevir", "ceviri", "translate"].includes(queryText) && panel.translator)
            actions.push({ action: "panel", mode: "translate", name: Language.text("Çeviri"), detail: "Meta+Shift+D", icon: "text" })
        if (["tur", "tanitim", "kisayollar", "yardim", "tour", "help", "shortcuts"].includes(queryText))
            actions.push({ action: "panel", mode: "tour", name: Language.text("Tanıtım ve kısayollar"), icon: "spark" })
        if (["sistem", "sicaklik", "isi", "fan", "ssd", "islemci", "ekran karti", "gpu", "cpu", "ram", "system", "temperature"].includes(queryText))
            actions.push({ action: "panel", mode: "system", name: Language.text("Sistem ve sıcaklıklar"), icon: "heat" })
        if (["not", "notlar", "notes"].includes(queryText))
            actions.push({ action: "panel", mode: "notes", name: Language.text("Notlar"), icon: "note" })
        const noted = /^\s*(?:not|note)\s+(\S[\s\S]*)$/i.exec(input)?.[1]
        if (noted && panel.notes)
            actions.push({ action: "note", value: noted, name: Language.text("Not al: ") + noted, icon: "note" })
        const windowFilter = /^(?:pencere(?:ler)?|windows?)\s+(.+)$/.exec(queryText)?.[1]
        if (windowFilter) {
            for (const window of panel.layouts?.windowMenu?.windows ?? []) {
                const details = [window.app, window.desktop, window.output].filter(Boolean).join(" · ")
                if (window.id && normalized((window.title || "") + " " + details).includes(windowFilter))
                    actions.push({ action: "window", id: window.id, name: window.title || window.app, detail: details, icon: "windows" })
            }
            if (!actions.length)
                actions.push({ action: "panel", mode: "windows", name: Language.text("Pencerelerde ara"), icon: "windows" })
        }
        const output = /^(?:ses cikisi|audio output|output)(?:\s+(.+))?$/.exec(queryText)
        if (output) {
            const filter = output[1] || ""
            for (const device of deviceStudio?.audio?.outputs ?? []) {
                const label = device.label || device.name
                if (device.name && normalized(label).includes(filter))
                    actions.push({ action: "audio-output", id: device.name, name: label,
                        detail: deviceStudio.audio.output === device.name ? Language.text("Etkin ses çıkışı") : Language.text("Ses çıkışı olarak seç"),
                        icon: "volume" })
            }
            if (!actions.length)
                actions.push({ action: "audio-panel", name: Language.text("Ses çıkışlarını aç"), icon: "volume" })
        }
        if (queryText === "sesi kapat" || queryText === "sesi ac" || queryText === "mute" || queryText === "unmute") {
            const muted = queryText === "sesi kapat" || queryText === "mute"
            if (panel.session.audioReady && panel.session.muted !== muted)
                actions.push({ action: "mute", muted, name: muted ? Language.text("Sesi kapat") : Language.text("Sesi aç"), icon: "volume" })
        }
        if (!queryText && suggestion?.id && panel.paletteProfilePreviewAllowed) {
            const candidate = ProfilePalette.byId(panel.layouts?.profiles, suggestion.id)
            if (candidate) actions.push(profilePreviewResult(candidate))
        }
        const focus = /^(?:odak|timer|sayac)(?:\s+(\d+)(?:\s+(?:dk|dakika|min))?)?$|^(\d+)\s*(?:dk|dakika|min)(?:\s+odak)?$/.exec(queryText)
        if (focus) {
            const minutes = Number(focus[1] || focus[2] || 25)
            if (minutes > 0 && minutes <= 720)
                actions.push({action: "focus", minutes, icon: "timer", name: minutes + Language.text(" dk odaklan")})
        } else if (!queryText) {
            actions.push({action: "focus", minutes: 25, icon: "timer", name: Language.text("25 dk odaklan")})
        }

        if (queryText) {
            const wantedSession = queryText.replace(/\b(?:oturumuna|oturumunu|oturumu|oturum|git|ac)\b/g, " ").trim()
            for (const session of panel.promptActivities ?? []) {
                if (session.agentFeed || !session.session || !(wantedSession
                    ? normalized(session.source + " " + (session.project ?? "")).includes(wantedSession)
                    : queryText.includes("oturum")))
                    continue
                const brand = panel.providerBrand(session.source)
                actions.push({action: "session", session, icon: brand.icon,
                              name: session.source + (session.project ? " · " + session.project : "")})
            }
            if (queryText === "oturumlar" || queryText === "bildirim gecmisi")
                actions.push({action: "sessions", history: queryText !== "oturumlar", icon: "terminal",
                              name: queryText === "oturumlar" ? Language.text("Oturumlar") : Language.text("Bildirim geçmişi")})
        }
        const apps = unhidden(desktop.search(input))
        if (!queryText)
            return apps.concat(actions)
        const related = fileResults().concat(siteResults()).filter(entry =>
            normalized(entry.name + " " + entry.detail).includes(queryText))
        return actions.concat(apps, related)
    }

    function activate(selection) {
        if (!entryActive || !selection || (presentation && selection.action)
            || (!localFilesAllowed && ["file", "found"].includes(selection.action)))
            return
        switch (selection.action) {
        case "steam":
            if (/^[1-9][0-9]{0,9}$/.test(selection.steamId) && Qt.openUrlExternally("steam://rungameid/" + selection.steamId))
                closeLauncher()
            else report(Language.text("Uygulama açılamadı."))
            break
        case "web":
            if (Qt.openUrlExternally(selection.url)) closeLauncher()
            else report(Language.text("Site açılamadı."))
            break
        case "appearance-intent":
            handoffReview(() => panel.beginAppearanceIntent(selection.phrase))
            break
        case "appearance-intent-info":
            query.forceActiveFocus()
            break
        case "theme":
            panel.applyTheme(selection.theme)
            closeLauncher()
            break
        case "unit-info":
            query.forceActiveFocus()
            break
        case "copy":
            panel.clips?.copy(selection.value)
            closeLauncher()
            panel.flash("clipboard", Language.text("%1 kopyalandı").arg(selection.name), -1, "#a5edc5", 1800)
            break
        case "screen":
            if (dockHosted) closeLauncher()
            if (selection.what === "color") panel.pickColor()
            else panel.copyScreenText()
            break
        case "remind":
            if (dockHosted) closeLauncher()
            panel.addReminder(selection.at, selection.value)
            break
        case "note":
            if (panel.notes.add(selection.value)) {
                closeLauncher()
                panel.flash("note", Language.text("Not alındı"), -1, "#a5edc5", 1800)
            } else {
                report(Language.text("Not kaydedilemedi."))
            }
            break
        case "found":
            if (files.open(selection.path, false)) closeLauncher()
            else report(Language.text("Dosya açılamadı."))
            break
        case "system-setting":
            if (systemCommands.some(command => command.id === selection.id) && desktop.openSystemSettings?.(selection.id))
                closeLauncher()
            else report(Language.text("Sistem ayarı açılamadı."))
            break
        case "settings":
            panel.openSettings(selection.section)
            break
        case "panel":
            panel.toggle(selection.mode, true)
            break
        case "window":
            panel.layouts.focusWindow(selection.id, panel.outputName)
            closeLauncher()
            break
        case "audio-output":
            deviceStudio?.selectAudio(false, selection.id)
            closeLauncher()
            break
        case "audio-panel":
            panel.openStudio(0)
            break
        case "mute":
            if (panel.session.audioReady && panel.session.muted !== selection.muted)
                panel.session.toggleMute()
            closeLauncher()
            break
        case "focus":
            panel.startFocusTimer(selection.minutes)
            closeLauncher()
            break
        case "profile-preview":
            if (!handoffReview(() => panel.openPaletteProfilePreview(selection.candidate)))
                report(Language.text("Profil değişti veya önizlenemiyor."))
            break
        case "profile-preview-info":
            query.forceActiveFocus()
            break
        case "session": {
            const entry = selection.session
            if (panel.promptNotifications?.openSession(entry.source, entry.session, entry.cwd ?? ""))
                closeLauncher()
            else
                report(Language.text("Oturum açılamadı."))
            break
        }
        case "sessions":
            panel.sessionHistory = selection.history
            panel.mode = "sessions"
            break
        case "file":
            if (!localFilesAllowed) break
            if (library?.openRecentFile(selection.path))
                closeLauncher()
            else
                report(Language.text("Dosya açılamadı."))
            break
        case "site":
            if (presentation || (workspaceHome && workspacePrivate)) break
            if (library?.openSite(selection.siteIndex))
                closeLauncher()
            else
                report(Language.text("Site açılamadı."))
            break
        default:
            if (dockHosted) {
                if (desktop.launch(selection.id)) closeLauncher()
                else report(Language.text("Uygulama açılamadı."))
            } else panel.launch(selection.id)
        }
    }

    component AppTile: Button {
        id: pin
        required property var modelData
        scale: Look.smoothStructure && down ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: Look.time(115); easing.type: Easing.OutCubic } }
        Layout.fillWidth: true
        Layout.preferredWidth: 0
        Layout.preferredHeight: launcher.smoothStart ? 76 : Look.smoothStructure ? 69 : 76
        text: modelData.name
        Accessible.name: text
        hoverEnabled: true
        onClicked: launcher.activate(modelData)
        Keys.onMenuPressed: launcher.openMenu(modelData, pin, width / 2, height / 2)
        TapHandler { acceptedButtons: Qt.RightButton; onTapped: point => launcher.openMenu(pin.modelData, pin, point.position.x, point.position.y) }
        ToolTip.visible: hovered
        ToolTip.delay: 600
        ToolTip.text: text
        background: PanelCard {
            radius: Look.controlRadius
            opacity: pin.hovered || pin.activeFocus ? 1 : 0
            hovered: pin.hovered
            focused: pin.activeFocus
            Behavior on opacity { NumberAnimation { duration: Look.time(130) } }
        }
        contentItem: ColumnLayout {
            spacing: 2
            AppIcon {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: launcher.smoothStart ? 42 : Look.smoothStructure ? 34 : 42
                Layout.preferredHeight: launcher.smoothStart ? 42 : Look.smoothStructure ? 34 : 42
                icon: pin.modelData.icon ?? ""
                name: pin.text
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: pin.text
                color: launcher.panel.ink
                font { family: launcher.panel.typeface; pixelSize: Look.captionSize }
            }
        }
    }

    component ShelfLabel: Text {
        color: launcher.panel.ink
        font { family: launcher.panel.typeface; pixelSize: Look.type(13); weight: Font.DemiBold }
        elide: Text.ElideRight
    }

    component ShelfHint: Text {
        color: launcher.panel.muted
        font { family: launcher.panel.typeface; pixelSize: Look.bodySize }
        wrapMode: Text.WordWrap
    }

    component SiteField: PanelTextField {
        implicitHeight: 40
        Accessible.name: placeholderText
        font.pixelSize: Look.type(13)
    }



    // Only the dock-hosted Start composition places its existing field in
    // the footer. Its parent does not change during typing or result updates.
    // All other search hosts retain the original top position.
    Item {
        id: topQuery
        visible: launcher.plain && !launcher.workspaceDockStart
        Layout.fillWidth: true
        Layout.preferredHeight: launcher.refractStart ? 44 : launcher.smoothStart ? 48 : Look.smoothStructure ? 38 : 45
    }
    PanelTextField {
        id: query
        objectName: "commandQuery"
        visible: launcher.plain
        parent: launcher.workspaceDockStart ? dockFooterQuery : topQuery
        anchors.fill: parent
        leftPadding: 38
        rightPadding: 82
        placeholderText: launcher.workspaceHome || Look.smoothStructure ? Language.text("Uygulama, dosya veya web’de ara") : Language.text("Uygulama, dosya, 12*8, 100 dolar kaç tl…")
        Accessible.name: Language.text("Uygulama veya komut ara")
        Accessible.description: Language.text("Örnek: birim 5 km -> m")
        placeholderTextColor: launcher.panel.muted
        color: launcher.panel.ink
        selectByMouse: true
        font { family: launcher.panel.typeface; pixelSize: Look.type(Look.smoothStructure ? 13 : 16); weight: Font.Medium }
        SymbolIcon {
            anchors.left: parent.left
            anchors.leftMargin: 13
            anchors.verticalCenter: parent.verticalCenter
            name: "search"
            ink: launcher.panel.muted
            width: 16; height: 16
        }
        PanelButton {
            objectName: "launcherVoiceSearch"
            anchors.right: parent.right
            anchors.rightMargin: 48
            anchors.verticalCenter: parent.verticalCenter
            width: 30; height: 30
            text: selected ? "Sesli aramayı iptal et" : "Sesli ara"
            selected: !!launcher.library?.voiceStatus
            enabled: typeof launcher.library?.startVoiceSearch === "function"
            glyph: "audio-input-microphone"
            iconOnly: true
            onClicked: {
                launcher.clearStatus()
                if (selected) launcher.library.cancelVoiceSearch()
                else launcher.library.startVoiceSearch()
            }
        }
        background: Rectangle { radius: Look.corner(14); color: launcher.refractStart || launcher.smoothStart || Look.smoothPanels || launcher.workspaceDockStart ? Qt.alpha(Look.ink, 0.09) : query.text ? Look.card : "transparent" }
        PanelButton {
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 38; height: 26
            ground: Look.chip
            fontSize: 11
            tipEnabled: false
            Accessible.name: query.text !== "" ? "Aramayı temizle" : "Menüyü kapat"
            text: query.text !== "" ? "✕" : "esc"
            onClicked: { if (!query.text) launcher.closeLauncher(); else { query.clear(); query.forceActiveFocus() } }
        }
        Keys.onEscapePressed: launcher.closeLauncher()
        Keys.onDownPressed: {
            if (appList.visible && appList.count)
                appList.forceActiveFocus()
            else if (launcher.refractStart && refractTiles.count)
                refractTiles.itemAt(0)?.forceActiveFocus()
            else if (pinnedTiles.count)
                pinnedTiles.itemAt(0)?.forceActiveFocus()
        }
        onAccepted: launcher.activate((launcher.page === "home" ? launcher.results : launcher.displayedResults)[0])
        onTextChanged: {
            appList.currentIndex = 0
            if (!launcher.presentation && !launcher.localUnitMode && !launcher.profileQueryMode && Answers.needsRates(text)) launcher.rates?.need()
        }
    }

    ShelfHint {
        Layout.fillWidth: true
        visible: text.length > 0
        text: Language.text(launcher.library?.voiceStatus ?? "")
    }

    ShelfHint {
        Layout.fillWidth: true
        visible: !launcher.refractStart && !launcher.workspaceHome && !launcher.smoothStart && !launcher.presentation && !launcher.searching && launcher.page === "home"
        text: Language.text("Yerel dönüşüm · birim 5 km -> m")
    }

    ScrollView {
        id: home
        visible: launcher.page === "home" && !launcher.searching
        Layout.fillHeight: true
        Layout.fillWidth: true
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        ColumnLayout {
            width: home.availableWidth
            // The dock Start view holds its two shelves to the footer even
            // when the user has only a few pins or no recent entries.
            height: launcher.workspaceDockStart ? Math.max(home.availableHeight, implicitHeight) : implicitHeight
            spacing: Look.smoothStructure ? Look.gap : 13

            RowLayout {
                objectName: "launcherWorkspaceHeader"
                visible: launcher.workspaceHome
                Layout.fillWidth: true
                spacing: Look.gap
                PanelCard {
                    objectName: "launcherWorkspaceClock"
                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    Layout.preferredHeight: launcher.workspaceDockStart ? 140 : 120
                    lit: true
                    stain: "blue"
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: Look.inset
                        spacing: Look.unit
                        ShelfLabel {
                            Layout.fillWidth: true
                            readonly property int hour: launcher.panel.clock.getHours()
                            text: Language.text(hour < 6 ? "İyi geceler" : hour < 12 ? "Günaydın" : hour < 18 ? "İyi günler" : "İyi akşamlar")
                            color: launcher.panel.muted
                        }
                        Text {
                            Layout.fillWidth: true
                            text: launcher.panel.timeText()
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: launcher.panel.ink
                            font { family: launcher.panel.typeface; pixelSize: Look.type(37); weight: Font.Light; features: ({ "tnum": 1 }) }
                        }
                        ShelfLabel {
                            Layout.fillWidth: true
                            text: Language.locale().toString(launcher.panel.clock, "dddd, d MMMM yyyy")
                            font.pixelSize: Look.captionSize
                            color: launcher.panel.muted
                        }
                    }
                }
                PanelCard {
                    objectName: "launcherWorkspaceMedia"
                    visible: launcher.workspaceMediaReady
                    Layout.preferredWidth: Math.max(200, Math.round(home.availableWidth * 0.36))
                    Layout.preferredHeight: launcher.workspaceDockStart ? 140 : 120
                    stain: "plum"
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: Look.inset
                        spacing: Look.gap
                        Item {
                            Layout.preferredWidth: 50
                            Layout.preferredHeight: 50
                            Image {
                                id: workspaceCover
                                anchors.fill: parent
                                source: launcher.workspaceMediaReady ? launcher.panel.cover?.image?.toString() || (launcher.workspaceMedia.artwork ?? "") : ""
                                asynchronous: true
                                fillMode: Image.PreserveAspectCrop
                                sourceSize: Qt.size(128, 128)
                                visible: status === Image.Ready
                            }
                            CoverStandIn {
                                anchors.fill: parent
                                visible: !workspaceCover.visible
                                media: launcher.workspaceMedia
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 3
                            ShelfLabel {
                                objectName: "launcherWorkspaceTrack"
                                Layout.fillWidth: true
                                text: launcher.workspaceMedia.title ?? launcher.workspaceMedia.player ?? Language.text("Medya")
                                textFormat: Text.PlainText
                                maximumLineCount: 1
                            }
                            ShelfLabel {
                                Layout.fillWidth: true
                                text: launcher.workspaceMedia.artist ?? launcher.workspaceMedia.album ?? ""
                                textFormat: Text.PlainText
                                font.pixelSize: Look.captionSize
                                color: launcher.panel.muted
                            }
                            RowLayout {
                                spacing: 2
                                Repeater {
                                    model: [{ action: "Previous", symbol: "rewind", name: Language.text("Önceki parça"), enabled: launcher.workspaceMedia.previous === true },
                                        { action: "PlayPause", symbol: launcher.workspaceMedia.playing ? "pause-filled" : "play-filled",
                                            name: Language.text(launcher.workspaceMedia.playing ? "Duraklat" : "Oynat"),
                                            enabled: launcher.workspaceMedia.playing ? launcher.workspaceMedia.pausable === true : launcher.workspaceMedia.playable === true },
                                        { action: "Next", symbol: "fast-forward", name: Language.text("Sonraki parça"), enabled: launcher.workspaceMedia.next === true }]
                                    delegate: PanelButton {
                                        required property var modelData
                                        objectName: "launcherWorkspaceMedia-" + modelData.action
                                        text: modelData.name
                                        symbol: modelData.symbol
                                        enabled: modelData.enabled
                                        iconOnly: true
                                        selected: modelData.action === "PlayPause"
                                        accent: launcher.panel.accent
                                        Layout.preferredWidth: 29
                                        Layout.preferredHeight: 28
                                        onClicked: launcher.workspaceTransport(modelData.action)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            GridLayout {
                id: refractGrid
                objectName: "launcherRefractGrid"
                visible: launcher.refractStart
                Layout.fillWidth: true
                columns: Math.max(1, Math.min(6, Math.floor(home.availableWidth / 72)))
                uniformCellWidths: true
                columnSpacing: Look.unit
                rowSpacing: Look.unit
                Repeater {
                    id: refractTiles
                    model: launcher.refractStart && home.visible ? launcher.refractApps() : []
                    delegate: AppTile { objectName: "launcherRefractApp" }
                }
                Repeater {
                    model: refractTiles.count ? Math.max(0, refractGrid.columns - refractTiles.count) : 0
                    Item { Layout.fillWidth: true; Layout.preferredWidth: 0 }
                }
            }
            GridLayout {
                visible: !launcher.refractStart
                objectName: "launcherWorkspaceShelves"
                Layout.fillWidth: true
                Layout.fillHeight: launcher.workspaceDockStart
                columns: launcher.workspaceHome ? 2 : 1
                columnSpacing: Look.gap
                rowSpacing: Look.smoothStructure ? Look.gap : 13
                Item {
                    objectName: "launcherPinnedShelf"
                    Layout.fillWidth: true
                    Layout.preferredWidth: launcher.workspaceHome ? Math.round(home.availableWidth * 0.64) - Look.gap : 0
                    Layout.alignment: Qt.AlignTop
                    Layout.fillHeight: launcher.workspaceHome
                    implicitHeight: pinColumn.implicitHeight + (launcher.workspaceHome ? Look.inset * 2 : 0)
                    PanelCard { anchors.fill: parent; visible: launcher.workspaceHome }
                    ColumnLayout {
                        id: pinColumn
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: launcher.workspaceHome ? Look.inset : 0 }
                        spacing: Look.smoothStructure || launcher.workspaceHome ? Look.gap : 13
                        RowLayout {
                            Layout.fillWidth: true
                            ShelfLabel { text: Language.text("Sabitlenenler"); color: launcher.panel.muted; Layout.fillWidth: true }
                            PanelButton {
                                visible: launcher.workspaceHome || !Look.smoothStructure
                                objectName: "launcherAllApps"
                                text: Language.text("Tüm uygulamalar")
                                quiet: true
                                iconInk: launcher.panel.muted
                                Layout.preferredHeight: 28
                                onClicked: launcher.navigate("apps")
                            }
                        }

                        GridLayout {
                            id: pinnedGrid
                            Layout.fillWidth: true
                            columns: Math.max(2, Math.min(launcher.workspaceHome ? 5 : 6, Math.floor((width + 4) / 73)))
                            uniformCellWidths: true
                            columnSpacing: Look.unit
                            rowSpacing: Look.smoothStructure ? Look.unit : 2

                            Repeater {
                                id: pinnedTiles
                                model: launcher.pinnedApps
                                delegate: AppTile { objectName: "launcherPinnedApp" }
                            }
                            Repeater {
                                model: (Look.smoothStructure || launcher.workspaceHome) && pinnedTiles.count ? Math.max(0, pinnedGrid.columns - pinnedTiles.count) : 0
                                Item { Layout.fillWidth: true; Layout.preferredWidth: 0 }
                            }
                        }

                    }
                }
                Item {
                    objectName: "launcherRecentShelf"
                    Layout.fillWidth: true
                    Layout.preferredWidth: launcher.workspaceHome ? Math.round(home.availableWidth * 0.36) : 0
                    Layout.alignment: Qt.AlignTop
                    Layout.fillHeight: launcher.workspaceHome
                    implicitHeight: recentColumn.implicitHeight + (launcher.workspaceHome ? Look.inset * 2 : 0)
                    PanelCard { anchors.fill: parent; visible: launcher.workspaceHome }
                    ColumnLayout {
                        id: recentColumn
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: launcher.workspaceHome ? Look.inset : 0 }
                        spacing: Look.smoothStructure || launcher.workspaceHome ? Look.gap : 13
                        Repeater {
                            model: [
                                {page: "files", name: Language.text("Son dosyalar"), glyph: "folder", entries: launcher.fileResults().slice(0, launcher.workspaceHome ? 4 : Look.smoothStructure ? 2 : 6)},
                                {page: "sites", name: Language.text("Sabitlenen siteler"), glyph: "globe", entries: launcher.workspaceHome && launcher.workspacePrivate ? [] : launcher.siteResults().slice(0, 4)}
                            ]
                            delegate: ColumnLayout {
                                id: section
                                visible: launcher.workspaceHome || !Look.smoothStructure || modelData.entries.length > 0
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: Look.unit

                                PanelButton {
                                    objectName: section.modelData.page === "sites" ? "launcherSites" : "launcherFiles"
                                    text: section.modelData.name
                                    symbol: launcher.workspaceHome || !Look.smoothStructure ? section.modelData.glyph : ""
                                    iconInk: Tones.of(symbol)
                                    iconSize: 15
                                    quiet: true
                                    Layout.leftMargin: -10
                                    Layout.preferredHeight: 28
                                    enabled: !(launcher.workspaceHome && launcher.workspacePrivate)
                                    onClicked: launcher.navigate(section.modelData.page)
                                }

                                ShelfHint {
                                    Layout.fillWidth: true
                                    visible: launcher.workspaceHome && section.modelData.entries.length === 0
                                    text: launcher.workspacePrivate ? (Qt.uiLanguage === "en" ? "Hidden in private mode" : "Özel modda gizli")
                                        : (section.modelData.page === "files" ? (Qt.uiLanguage === "en" ? "No recent files" : "Son dosya yok")
                                            : (Qt.uiLanguage === "en" ? "No pinned sites" : "Sabitlenen site yok"))
                                }
                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: launcher.workspaceHome || home.availableWidth < 350 ? 1 : 2
                                    uniformCellWidths: true
                                    columnSpacing: Look.inset
                                    rowSpacing: 3
                                    Repeater {
                                        model: section.modelData.entries
                                        delegate: ItemDelegate {
                                            id: shortcut
                                            required property var modelData
                                            objectName: modelData.action === "site" ? "launcherPinnedSite" : "launcherRecentFile"
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 0
                                            Layout.preferredHeight: launcher.workspaceHome ? 36 : Look.smoothStructure ? 33 : 41
                                            // The style's own padding is taller than the row.
                                            padding: 0
                                            leftPadding: Look.gap
                                            rightPadding: Look.gap
                                            text: modelData.name
                                            Accessible.name: text
                                            onClicked: launcher.activate(modelData)
                                            background: Rectangle {
                                                radius: Look.corner(13)
                                                color: shortcut.hovered || shortcut.visualFocus ? Look.raised : Look.smoothPanels ? "transparent" : "#141416"
                                            }
                                            contentItem: RowLayout {
                                                spacing: 9
                                                Image {
                                                    visible: !!shortcut.modelData.fileIcon
                                                    Layout.preferredWidth: 23
                                                    Layout.preferredHeight: 23
                                                    sourceSize: Qt.size(48, 48)
                                                    source: visible ? "image://desktop-icons/app/" + shortcut.modelData.fileIcon : ""
                                                }
                                                SymbolIcon {
                                                    visible: !shortcut.modelData.fileIcon
                                                    Layout.preferredWidth: 17
                                                    Layout.preferredHeight: 17
                                                    name: shortcut.modelData.action === "site" ? "globe" : "editor"
                                                    ink: Tones.of(name)
                                                }
                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 1
                                                    ShelfLabel { Layout.fillWidth: true; Layout.minimumWidth: 0; text: shortcut.text; font.pixelSize: Look.bodySize }
                                                    Text {
                                                        Layout.fillWidth: true
                                                        Layout.minimumWidth: 0
                                                        visible: !launcher.workspaceHome && !Look.smoothStructure
                                                        text: shortcut.modelData.detail ?? ""
                                                        color: launcher.panel.muted
                                                        elide: shortcut.modelData.action === "file" ? Text.ElideLeft : Text.ElideRight
                                                        font { family: launcher.panel.typeface; pixelSize: Look.type(10) }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            RowLayout {
                visible: Look.smoothStructure && !launcher.workspaceHome
                Layout.fillWidth: true
                ShelfLabel { text: Language.text("Tüm uygulamalar"); Layout.fillWidth: true }
                PanelButton {
                    text: Language.text("Tüm uygulamalar")
                    iconOnly: true
                    symbol: "grid"
                    Layout.preferredHeight: 28
                    onClicked: launcher.navigate("apps")
                }
                PanelButton {
                    visible: !launcher.presentation
                    text: Language.text("Siteler")
                    iconOnly: true
                    symbol: "globe"
                    Layout.preferredHeight: 28
                    onClicked: launcher.navigate("sites")
                }
            }
            GridLayout {
                visible: Look.smoothStructure && !launcher.workspaceHome
                Layout.fillWidth: true
                columns: pinnedGrid.columns
                uniformCellWidths: true
                columnSpacing: Look.unit
                rowSpacing: Look.smoothStructure ? Look.unit : 2
                Repeater {
                    id: gridTiles
                    model: Look.smoothStructure && !launcher.workspaceHome && home.visible
                        ? launcher.unhidden(typeof desktop.allApps === "function" ? desktop.allApps() : desktop.search("")).slice(0, pinnedGrid.columns * 2) : []
                    delegate: AppTile { objectName: "launcherGridApp" }
                }
                Repeater {
                    model: Look.smoothStructure && gridTiles.count ? Math.max(0, pinnedGrid.columns - gridTiles.count) : 0
                    Item { Layout.fillWidth: true; Layout.preferredWidth: 0 }
                }
            }
        }
    }

    RowLayout {
        visible: launcher.page !== "home" && !launcher.searching
        Layout.fillWidth: true
        spacing: Look.gap
        PanelButton {
            text: launcher.page === "editor" ? Language.text("Sitelere dön") : launcher.page === "remove" || launcher.page === "hidden" ? Language.text("Geri dön") : Language.text("Başlata dön")
            symbol: "back"
            iconOnly: true
            accent: launcher.panel.accent
            Layout.preferredWidth: 33
            Layout.preferredHeight: 32
            onClicked: launcher.navigate(launcher.page === "editor" ? "sites" : launcher.page === "remove" || launcher.page === "hidden" ? "apps" : "home")
        }
        ShelfLabel {
            Layout.fillWidth: true
            text: launcher.page === "apps" ? Language.text("Tüm uygulamalar")
                : launcher.page === "hidden" ? Language.text("Gizlenen uygulamalar")
                : launcher.page === "remove" ? Language.text("Uygulamayı kaldır")
                : launcher.page === "files" ? Language.text("Son dosyalar")
                : launcher.page === "sites" ? Language.text("Sabitlenen siteler")
                : launcher.editingSite < 0 ? Language.text("Site ekle") : Language.text("Siteyi düzenle")
        }
        PanelButton {
            objectName: "launcherHidden"
            visible: launcher.page === "apps" && launcher.hiddenApps.length > 0
            text: Language.text("Gizlenenler · %1").arg(launcher.hiddenApps.length)
            quiet: true
            Layout.preferredHeight: 32
            onClicked: launcher.navigate("hidden")
        }
        PanelButton {
            objectName: "launcherAddSite"
            visible: launcher.page === "sites"
            enabled: !!launcher.library
            text: Language.text("Site ekle")
            symbol: "plus"
            accent: launcher.panel.accent
            Layout.preferredHeight: 32
            onClicked: launcher.editSite(-1)
        }
    }

    Loader {
        Layout.fillWidth: true
        Layout.fillHeight: true
        active: launcher.page === "remove"
        visible: active
        sourceComponent: AppRemovalPane {
            panel: launcher.panel
            app: launcher.leavingApp
            onFinished: { launcher.clearStatus(); launcher.navigate("apps") }
        }
    }

    ScrollView {
        id: editor
        visible: launcher.page === "editor"
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ColumnLayout {
            width: editor.availableWidth
            spacing: Look.gap
            SiteField {
                id: siteName
                objectName: "launcherSiteName"
                Layout.fillWidth: true
                placeholderText: Language.text("Site adı (isteğe bağlı)")
                maximumLength: 100
                onAccepted: siteAddress.forceActiveFocus()
            }
            SiteField {
                id: siteAddress
                objectName: "launcherSiteAddress"
                Layout.fillWidth: true
                placeholderText: "https://örnek.com"
                Accessible.name: Language.text("Site adresi")
                maximumLength: 2048
                onAccepted: launcher.saveSite()
            }
            RowLayout {
                Layout.fillWidth: true
                PanelButton {
                    visible: launcher.editingSite >= 0
                    text: Language.text("Kaldır")
                    symbol: "trash"
                    accent: launcher.panel.accent
                    onClicked: {
                        if (launcher.library?.removeSite(launcher.editingSite))
                            launcher.navigate("sites")
                    }
                }
                Item { Layout.fillWidth: true }
                PanelButton {
                    objectName: "launcherSaveSite"
                    text: Language.text("Kaydet")
                    symbol: "check"
                    accent: launcher.panel.accent
                    selected: true
                    enabled: siteAddress.text.trim() !== ""
                    onClicked: launcher.saveSite()
                }
            }
        }
    }

    ListView {
        id: appList
        objectName: "launcherResults"
        visible: launcher.plain && (launcher.searching || launcher.page !== "home")
        model: visible ? launcher.displayedResults : []
        Layout.fillHeight: true
        Layout.fillWidth: true
        clip: true
        spacing: 3
        keyNavigationEnabled: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        Keys.onReturnPressed: launcher.activate(launcher.displayedResults[currentIndex])
        Keys.onEnterPressed: launcher.activate(launcher.displayedResults[currentIndex])
        Keys.onEscapePressed: launcher.closeLauncher()
        Keys.onMenuPressed: launcher.openMenu(launcher.displayedResults[currentIndex], currentItem ?? appList, 60, 20)

        delegate: ItemDelegate {
            id: result
            required property var modelData
            width: ListView.view.width - 10
            height: modelData.detail ? 47 : 42
            text: modelData.name
            hoverEnabled: true
            highlighted: ListView.isCurrentItem
            onClicked: launcher.activate(modelData)
            TapHandler { acceptedButtons: Qt.RightButton; onTapped: point => launcher.openMenu(result.modelData, result, point.position.x, point.position.y) }
            // The style's own padding is taller than the row and pushed the text off its plate.
            padding: 0
            leftPadding: 9
            rightPadding: 6
            background: Rectangle {
                radius: Look.corner(10)
                color: result.down ? "#26ffffff" : result.highlighted ? "#1affffff" : result.hovered ? "#10ffffff" : "transparent"
                border.color: result.highlighted ? "#14ffffff" : "transparent"
            }
            contentItem: RowLayout {
                spacing: 10
                AppIcon {
                    visible: !result.modelData.action
                    Layout.preferredWidth: 27
                    Layout.preferredHeight: 27
                    icon: visible ? result.modelData.icon ?? "" : ""
                    name: result.text
                }
                Image {
                    visible: !!result.modelData.fileIcon
                    Layout.preferredWidth: 25
                    Layout.preferredHeight: 25
                    sourceSize: Qt.size(64, 64)
                    source: visible ? "image://desktop-icons/app/" + result.modelData.fileIcon : ""
                }
                SymbolIcon {
                    visible: !!result.modelData.action && !result.modelData.fileIcon
                    Layout.preferredWidth: 20
                    Layout.preferredHeight: 20
                    name: visible ? result.modelData.icon : ""
                    ink: Tones.of(name, launcher.panel.accent)
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    ShelfLabel {
                        Layout.fillWidth: true
                        text: result.text
                        font.weight: Font.Medium
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        elide: Text.ElideRight
                        text: result.modelData.detail ?? ""
                        color: launcher.panel.muted
                        font { family: launcher.panel.typeface; pixelSize: Look.captionSize }
                    }
                }
                PanelButton {
                    readonly property bool pinned: launcher.pinnedApps.some(app => app.id === result.modelData.id)
                    objectName: "launcherTogglePin"
                    visible: !result.modelData.action && typeof desktop.setLauncherPinned === "function"
                        && (pinned || result.hovered || result.highlighted)
                    iconSize: 14
                    text: pinned ? Language.text("Sabitlemeyi kaldır") : Language.text("Başlata sabitle")
                    glyph: "pin"
                    iconOnly: true
                    selected: pinned
                    accent: launcher.panel.accent
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    onClicked: desktop.setLauncherPinned(result.modelData.id, !pinned)
                }
                PanelButton {
                    id: moreButton
                    objectName: "launcherAppMore"
                    visible: !result.modelData.action && !launcher.presentation && (result.hovered || result.highlighted)
                    text: "⋯"
                    tipText: Language.text("Diğer işlemler")
                    Accessible.name: tipText
                    fontSize: 15
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    onClicked: launcher.openMenu(result.modelData, moreButton, 0, height)
                }
                PanelButton {
                    visible: launcher.localFilesAllowed && result.modelData.action === "found"
                    text: Language.text("Klasörünü aç")
                    symbol: "folder"
                    iconOnly: true
                    accent: launcher.panel.accent
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    onClicked: if (launcher.localFilesAllowed && launcher.files.open(result.modelData.path, true)) launcher.closeLauncher()
                }
                PanelButton {
                    objectName: "launcherEditSite"
                    visible: result.modelData.action === "site"
                    text: Language.text("Siteyi düzenle")
                    symbol: "editor"
                    iconOnly: true
                    accent: launcher.panel.accent
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    onClicked: launcher.editSite(result.modelData.siteIndex)
                }
                Text {
                    visible: result.highlighted && result.modelData.action !== "unit-info"
                    Layout.rightMargin: 7
                    text: "↵"
                    color: launcher.panel.accent
                    font.pixelSize: Look.type(15)
                }
            }
        }
        ListFade { parent: appList; list: appList; z: 2; anchors.rightMargin: 9 }
        EmptyState {
            anchors.centerIn: parent
            visible: appList.count === 0
            symbol: launcher.page === "files" ? "folder" : launcher.page === "sites" ? "globe" : "search"
            title: launcher.searching ? Language.text("Eşleşen sonuç yok.")
                : launcher.page === "files" ? Language.text("Son açılan dosya yok.")
                : launcher.page === "sites" ? Language.text("Henüz bir site eklenmedi.")
                : Language.text("Uygulama bulunamadı.")
        }
    }
    Text {
        visible: (launcher.dockHosted ? launcher.localStatus : launcher.panel.statusText) !== ""
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: launcher.dockHosted ? launcher.localStatus : launcher.panel.statusText
        color: "#ffd0bc"
        font { family: launcher.panel.typeface; pixelSize: Look.bodySize }
    }
    Rectangle {
        objectName: "launcherFooter"
        Layout.fillWidth: true
        Layout.preferredHeight: 52
        visible: launcher.workspaceDockStart ? launcher.plain : !launcher.searching && launcher.page === "home"
        radius: Look.corner(18)
        color: launcher.refractStart || launcher.smoothStart || Look.smoothPanels ? "transparent" : Look.card
        RowLayout {
            anchors.fill: parent
            anchors.margins: 9
            spacing: 2
            Button {
                objectName: "launcherAccount"
                visible: !launcher.refractStart
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                Layout.rightMargin: 8
                hoverEnabled: true
                Accessible.name: Language.text("Ayarlar")
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: launcher.panel.toggle("appearance", true)
                background: Rectangle {
                    radius: launcher.smoothStart || Look.smoothPanels ? width / 2 : Look.controlRadius
                    gradient: Gradient { GradientStop { position: 0; color: launcher.smoothStart ? launcher.panel.accent : Look.smoothPanels ? Look.bright : "#ffb36b" } GradientStop { position: 1; color: launcher.smoothStart ? launcher.panel.accent : Look.smoothPanels ? Look.bright : "#e8734a" } }
                    Text { anchors.centerIn: parent; text: (desktop.accountName ?? "").charAt(0).toLocaleUpperCase() || "P"; color: launcher.smoothStart || Look.smoothPanels ? Look.foregroundFor(launcher.panel.accent) : "#2a1208"; font { family: launcher.panel.typeface; pixelSize: Look.type(16); weight: Look.heavy } }
                }
            }
            Item {
                id: dockFooterQuery
                objectName: "workspaceFooterSearch"
                visible: launcher.workspaceDockStart && launcher.plain
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 100
            }
            PanelButton {
                objectName: "launcherRefractPersonalize"
                visible: launcher.refractStart && !launcher.confirmingSleep
                text: Language.text("Görünüm")
                symbol: "sliders"
                iconOnly: launcher.width < 490
                quiet: true
                Layout.preferredHeight: 32
                onClicked: { launcher.closeLauncher(); launcher.panel.toggle("appearance", true) }
            }
            Repeater {
                model: launcher.refractStart && !launcher.confirmingSleep ? [
                    { page: "apps", name: Language.text("Tüm uygulamalar"), glyph: "grid" },
                    { page: "files", name: Language.text("Son dosyalar"), glyph: "folder" },
                    { page: "sites", name: Language.text("Siteler"), glyph: "globe" }
                ] : []
                delegate: PanelButton {
                    required property var modelData
                    objectName: "launcherRefract-" + modelData.page
                    text: modelData.name
                    symbol: modelData.glyph
                    iconOnly: true
                    quiet: true
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    enabled: modelData.page !== "files" || launcher.localFilesAllowed
                    onClicked: launcher.navigate(modelData.page)
                }
            }
            ShelfLabel {
                visible: !launcher.workspaceDockStart
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: launcher.confirmingSleep ? Language.text("Uykuya alınsın mı?") : launcher.refractStart ? "" : (desktop.accountName ?? "")
            }
            PanelButton {
                objectName: "launcherSmoothSettings"
                visible: launcher.smoothStart && !launcher.confirmingSleep
                text: Language.text("Ayarlar")
                symbol: "gear"
                iconOnly: true
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                onClicked: { launcher.closeLauncher(); launcher.panel.openSettings(0) }
            }
            PanelButton {
                visible: !launcher.confirmingSleep
                text: Language.text("Ekranı kilitle")
                glyph: "system-lock-screen"
                enabled: launcher.sessionActions?.canLock ?? false
                iconOnly: true
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                onClicked: { launcher.closeLauncher(); launcher.sessionActions.lock() }
            }
            PanelButton {
                visible: !launcher.confirmingSleep
                text: Language.text("Uykuya al")
                glyph: "system-suspend"
                enabled: launcher.sessionActions?.canSuspend ?? false
                iconOnly: true
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                onClicked: launcher.confirmingSleep = true
            }
            PanelButton {
                visible: launcher.confirmingSleep
                text: Language.text("Vazgeç")
                symbol: "close"
                Layout.preferredHeight: 32
                onClicked: launcher.confirmingSleep = false
            }
            PanelButton {
                visible: launcher.confirmingSleep
                text: Language.text("Uykuya al")
                symbol: "check"
                Layout.preferredHeight: 32
                onClicked: { launcher.confirmingSleep = false; launcher.closeLauncher(); launcher.sessionActions.suspend() }
            }
            PanelButton {
                objectName: "restartComputer"
                visible: !launcher.confirmingSleep
                enabled: launcher.sessionActions?.canReboot ?? true
                text: Language.text("Bilgisayarı yeniden başlat")
                symbol: "refresh"
                iconOnly: true
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                onClicked: desktop.restartComputer()
            }
            PanelButton {
                visible: !launcher.confirmingSleep
                enabled: launcher.sessionActions?.canShutdown ?? false
                text: Language.text("Bilgisayarı kapat")
                symbol: "power"
                iconOnly: true
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                onClicked: desktop.shutdownComputer()
            }
            PanelButton {
                objectName: "launcherQuit"
                visible: !launcher.confirmingSleep
                text: Language.text("Prisma'dan çık")
                glyph: "application-exit"
                iconOnly: true
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                onClicked: launcher.panel.requestQuit()
            }
        }
    }
}
