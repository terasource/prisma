pragma ComponentBehavior: Bound
import QtQuick
import "."
import QtQuick.Shapes
import "Language.js" as Language
import "NoticePrivacy.js" as NoticePrivacy
import "DockReadings.js" as DockReadings
import "DockTray.js" as DockTray
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window

Window {
    id: dock
    required property var island
    title: "Prisma Dock"
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.Tool | Qt.WindowStaysOnTopHint
    // Read by the shared controls through their window.
    readonly property color accent: island.accent
    readonly property color glowTone: island.glowTone
    readonly property real glow: island.glow
    readonly property var allWindows: prizmaLayouts.windowMenu.windows ?? []
    // Pinned applications stay global. Only running windows are scoped; a
    // single-screen dock still lists every window even if the local option is stored.
    readonly property var localWindows: island.dockOnAllOutputs && !Look.get("dockAllWindows")
        ? allWindows.filter(window => window.output === screen.name) : allWindows
    // Windows keep their place when focus changes; dragging edits this list.
    property var windowOrder: []
    readonly property var openWindows: arrangeWindows(localWindows, windowOrder)
    readonly property bool grouping: island.dockGrouping !== false
    // One icon per program: windows of pinned programs live under their pin, the rest form their own groups.
    readonly property var windowGroups: {
        const groups = {}
        for (const win of openWindows) {
            const key = windowKey(win)
            if (!groups[key]) groups[key] = []
            groups[key].push(win)
        }
        return groups
    }
    readonly property var windows: grouping ? groupLeaders(openWindows, windowGroups, pinnedApps.map(pin => pin.id)) : openWindows
    onLocalWindowsChanged: {
        const ids = arrangeWindows(localWindows, windowOrder).map(window => window.id)
        if (ids.join() !== windowOrder.join())
            windowOrder = ids
    }
    // KWin says when a full-screen window is really in front; one left behind another window hides nothing.
    readonly property bool fullscreenHidden: prizmaLayouts.fullscreenOutputs !== undefined
        ? Array.from(prizmaLayouts.fullscreenOutputs).includes(screen.name) : openWindows.some(win =>
        win.fullscreen === true && win.output === screen.name && win.isCurrent && !win.minimized)
    readonly property bool inPresentation: island.presentationMode
    readonly property string projectPath: prizmaLayouts.projectContext?.path ?? ""
    readonly property var projectPinIds: island.dockProjectPins[projectPath] ?? []
    readonly property var pinnedApps: mergePins(desktop.launcherPins ?? desktop.favorites(), projectPinIds,
                                                id => desktop.windowApp(id, ""))
    // Several pinned programs can share one place, as a folder.
    readonly property var pins: foldPins(pinnedApps, island.dockFolders)
    // The actual dock screen, not the island's screen, determines its local
    // visual override. A preview/synthetic host without this helper uses globals.
    readonly property var visualProfile: typeof island.dockVisualForOutput === "function"
        ? island.dockVisualForOutput(screen?.name ?? "")
        : ({ size: island.dockSize ?? 80, gap: Look.get("dockGap"), localSize: false, localGap: false, groupOrder: Look.get("dockGroupOrder"), localGroupOrder: false, alignment: Look.get("dockPlace"), localAlignment: false, edge: Look.get("dockTop") ? "top" : "bottom", localEdge: false, outputHidden: false, target: null })
    // DockManager owns visibility and never creates an output solely because
    // of a local profile. This policy only suppresses a globally selected dock.
    readonly property bool outputHidden: visualProfile.outputHidden === true
    readonly property bool canOpenPopup: visible && !outputHidden && !fullscreenHidden
    readonly property real unit: Math.max(smallestSize, Math.min(largestSize, visualProfile.size)) / 100
    function px(size) { return Math.max(1, Math.round(size * unit)) }
    function type(size) { return Math.max(8, Math.round(size * unit)) }
    readonly property var hiddenParts: island.dockHidden ?? []
    readonly property int buttonWidth: px(Math.max(42, Look.get("dockIcon") + 10))
    readonly property int buttonHeight: px(Look.workspaceLayout ? 46 : 38)
    // The tray floats inside a larger window that leaves room for its glow and for growing icons.
    readonly property int baseTrayHeight: Look.workspaceLayout ? 66 : 46
    readonly property int trayHeight: px(baseTrayHeight)
    readonly property int bottomGap: Look.get("dockBottom")
    readonly property int iconRoom: visualProfile.gap
    readonly property int iconPixels: px(Look.get("dockIcon"))
    // Read by the window's owner, which fastens it to that side.
    readonly property string place: visualProfile.alignment ?? Look.get("dockPlace")
    readonly property bool atTop: (visualProfile.edge ?? (Look.get("dockTop") ? "top" : "bottom")) === "top"
    readonly property int topInset: atTop ? 48 : 0
    function popupY(anchor, size, margin) { return atTop ? (anchor?.height ?? trayHeight) + margin : -size - margin }
    // Dock position and Screen geometry are in the same logical coordinate
    // space, including negative/staggered output origins. Return an offset
    // relative to the actual trigger; the native popup anchor is mapped from
    // that same trigger into the dock surface, not from a remote clock item.
    function readingPopupOffset(anchor, menuWidth, menuHeight, localX) {
        const origin = anchor.mapToItem(null, 0, 0)
        const left = screen.virtualX - dock.x
        const top = screen.virtualY - dock.y
        const right = left + screen.width
        const bottom = top + screen.height
        const desiredX = origin.x + (localX ?? 0)
        const desiredY = origin.y + popupY(anchor, menuHeight, 8)
        return Qt.point(Math.max(left, Math.min(desiredX, right - menuWidth)) - origin.x,
                        Math.max(top, Math.min(desiredY, bottom - menuHeight)) - origin.y)
    }

    // These pages are opened by the status widget itself, on its own output.
    // Older Qt has no native Popup.Window and must keep the island fallback.
    function openDockPage(anchor, page) {
        if (!canOpenPopup || !anchor?.visible || !anchor.enabled || !readingPopover.permitted(page)) return
        if (!floatingMenus) { island.toggle(page, true); return }
        if (readingPopover.visible) {
            // A second trigger must wait for the old native popup to unmap.
            // Never move a popup's parent while Wayland still owns its anchor.
            readingPopover.pendingPage = readingPopover.anchorItem === anchor ? "" : page
            readingPopover.pendingAnchor = readingPopover.pendingPage ? anchor : null
            readingPopover.close()
            return
        }
        // Prevent the outside press that just dismissed this same popup from
        // reopening it on release. Different readings are still actionable.
        if (readingPopover.lastAnchor === anchor && Date.now() - readingPopover.closedAt < 100)
            return
        readingPopover.routeGeneration++
        island.mode = ""
        island.statusText = ""
        readingPopover.anchorItem = anchor
        readingPopover.group = readingPopover.groupFor(page)
        readingPopover.selectPage(page)
        readingPopover.sizeForGroup()
        tipsBlocked = true
        readingPopover.open()
    }

    // Capture the native route identity before deferring the open to the
    // next event turn. Layout/policy revocation or another open cancels it.
    function openDockPageLater(anchor, page) {
        const generation = readingPopover.routeGeneration
        Qt.callLater(() => {
            if (generation === readingPopover.routeGeneration) dock.openDockPage(anchor, page)
        })
    }

    // While the dividing line is dragged the window keeps one height with room for the largest size. The pointer
    // is reported relative to the window, so a window that grew along would make the size tremble.
    property bool resizing: false
    readonly property int headroom: resizing ? 22 + Math.round(baseTrayHeight * largestSize / 100) - trayHeight : 22
    // A frosted bar without its blur would be unreadable over a light window.
    readonly property real solidity: Look.liquidGlass ? Look.liquidOpacity(1 - Look.get("dockOpacity") / 100, tray.clear)
        : Look.frosted && !Look.blurred ? Math.max(0.9, Look.get("dockOpacity") / 100) : Look.get("dockOpacity") / 100
    readonly property int smallestSize: 60
    readonly property int largestSize: 130
    readonly property int sideRoom: 22
    readonly property int trayExtent: trayHeight + bottomGap
    // When asked to, the dock makes way for windows and returns while the pointer rests on the lower edge.
    readonly property bool hides: island.dockAutoHide === true
    readonly property bool inTheWay: hides && (atTop ? Array.from(prizmaLayouts.coveredOutputs ?? []).includes(screen.name)
        : Array.from(prizmaLayouts.dockOutputs ?? []).includes(screen.name + (place === "left" ? ":left" : place === "right" ? ":right" : "")))
    property bool summoned: false
    readonly property bool occupied: resizing || pressing || dragFrom >= 0 || readingDrag !== "" || projectMenu.visible || projectChoices.visible
        || workspaceStart.visible || keyboardMenu.visible || trayPopup.visible || overflow.visible || quick.visible || readingMenu.visible || partMenu.visible || preview.visible || folder.visible || folderMenu.visible || readingPopover.visible
    readonly property bool tucked: (island.dockAlwaysHide === true || inTheWay) && !summoned && !occupied
    readonly property bool pointed: edge.hovered || trayHover.hovered || fileOver.containsDrag
    readonly property bool keepOpen: pointed || occupied
    onKeepOpenChanged: {
        summoning.stop()
        retreating.stop()
        if (occupied) summoned = true
        else if (pointed) summoning.start()
        else if (summoned) retreating.start()
    }
    Timer { id: summoning; interval: 110; onTriggered: dock.summoned = true }
    Timer { id: retreating; interval: Qt.platform.os === "linux" ? 900 : 320; onTriggered: if (!dock.keepOpen) dock.summoned = false }
    property real slide: tucked ? 1 : 0
    Behavior on slide { NumberAnimation { duration: dock.island.motionDisabled ? 0 : Look.time(210); easing.type: Easing.OutCubic } }
    // Tucked away it leaves a thin strip that notices the pointer.
    readonly property rect inputArea: tucked ? Qt.rect(sideRoom, atTop ? 0 : height - 3, Math.max(1, width - 2 * sideRoom), 3)
        : Qt.rect(sideRoom, atTop ? topInset : headroom, Math.max(1, width - 2 * sideRoom), trayExtent)
    readonly property bool magnifies: island.dockMagnify !== false && !island.motionDisabled
    readonly property bool showsStatus: island.dockStatus !== false
    readonly property bool readingsFirst: showsStatus && Look.get("dockReadingSide") === "left"
    readonly property int islandGap: showsStatus && Look.get("dockIslands") ? px(8) : 0
    readonly property bool separateReadings: islandGap > 0 && Look.segmentedDockLayout
    readonly property bool refractStatus: separateReadings && Look.refractLayout
    readonly property string effectiveGroupOrder: visualProfile.groupOrder ?? Look.get("dockGroupOrder")
    readonly property bool groupOverride: showsStatus && DockReadings.validGroupOrder(effectiveGroupOrder)
    readonly property var groupOrder: DockReadings.groupOrder(effectiveGroupOrder, Look.get("dockReadingSide"))
    readonly property var groupLanes: groupOverride ? DockReadings.groupLanes(groupOrder,
        {status: statusCore.width, tray: trayStrip.visible ? trayStrip.width : 0, clock: clockButton.visible ? clockButton.width : 0},
        statusRow.spacing, 3, px(11), islandGap) : null
    // Reserve at least the launcher and one overflow slot before allowing split
    // groups. Narrow outputs keep their previously supported legacy layout.
    readonly property int minimumAppsRoom: 14 + 2 * sideRoom + buttonWidth + leadWidth + groupGap
        + (pins.length + windows.length > 0 ? buttonStride : 0)
    readonly property bool customGroups: groupOverride && groupLanes.left.width + groupLanes.right.width
        + minimumAppsRoom <= availableWidth
    readonly property bool groupOrderDeferred: groupOverride && !customGroups
    readonly property int legacyTail: showsStatus ? Math.ceil(statusRow.implicitWidth) + px(11) + 3 + islandGap : 0
    // If neither the custom arrangement nor the legacy tail fits, reserve
    // the launcher/overflow and hide the tail without altering its preference.
    readonly property bool statusLaneShown: showsStatus && (customGroups || legacyTail + minimumAppsRoom <= availableWidth)
    readonly property int leftTail: !statusLaneShown ? 0 : customGroups ? groupLanes.left.width : readingsFirst ? legacyTail : 0
    readonly property int rightTail: !statusLaneShown ? 0 : customGroups ? groupLanes.right.width : readingsFirst ? 0 : legacyTail
    onStatusLaneShownChanged: if (!statusLaneShown) {
        keyboardMenu?.close()
        trayPopup?.close()
        readingMenu?.close()
        partMenu?.close()
        readingPopover?.abandon()
    }
    readonly property int tailWidth: leftTail + rightTail
    readonly property var groupTargets: customGroups ? DockReadings.groupTargets(groupLanes, tray.width, statusRow.spacing, 3, islandGap) : ({})
    readonly property int buttonStride: buttonWidth + iconRoom
    property int availableWidth: Math.max(12, screen.width - 24)
    readonly property int preferredWidth: 14 + 2 * sideRoom + tailWidth + buttonWidth + leadWidth + groupGap + (pins.length + windows.length) * buttonStride
    // Extra readings appear while the icons leave room for them, the most useful first.
    readonly property real spare: (availableWidth - islandGap * (groupOverride && groupOrder.indexOf("apps") > 0 && groupOrder.indexOf("apps") < 3 ? 2 : 1) - (14 + 2 * sideRoom + buttonWidth + leadWidth + groupGap
        + (pins.length + windows.length) * buttonStride)) / unit - 210
    // What is left of each assistant's plan. The tightest window decides, because that one stops the work.
    // One assistant only: the chosen one, or else the one with the most left.
    readonly property var limitRows: {
        if (inPresentation || hiddenParts.includes("limits")) return []
        const rows = Array.from(island.limits ?? []).filter(row => row.windows?.length > 0).map(row => Object.assign({}, row,
            { left: 100 - Math.max(...Array.from(row.windows, window => window.used)) }))
        const chosen = rows.find(row => row.source === island.dockLimitSource)
        return chosen ? [chosen] : rows.sort((a, b) => b.left - a.left).slice(0, 1)
    }
    readonly property int limitRoom: limitRows.length ? 125 : 0
    property bool requestedDesktopToggle: false
    function desktopToggleFailed() {
        island.flash("close", Language.text("Masaüstü değiştirilemedi"), -1, "#ffad9d", 3500)
    }
    function toggleDesktopView() {
        if (prizmaLayouts.showDesktopSupported !== true || prizmaLayouts.showDesktopPending === true) return
        requestedDesktopToggle = true
        if (!prizmaLayouts.toggleDesktop()) {
            requestedDesktopToggle = false
            desktopToggleFailed()
        }
    }
    Connections {
        target: prizmaLayouts
        ignoreUnknownSignals: true
        function onShowDesktopFinished(success) {
            if (!dock.requestedDesktopToggle) return
            dock.requestedDesktopToggle = false
            if (!success) dock.desktopToggleFailed()
        }
    }
    // No new tracking or polling: display only the local logger's existing minute updates.
    readonly property var screenTime: showsStatus && !hiddenParts.includes("screenTime") && !inPresentation
        && !island.nativeShell && prizmaLayouts.available === true && island.dayLog?.available === true
        && island.dayLog.enabled === true && Number.isFinite(island.dayLog.seconds)
        && island.dayLog.seconds >= 0 ? island.dayLog.seconds : null
    readonly property var weather: island.overview?.weather ?? ({})
    readonly property var traySource: typeof prizmaTray === "undefined" ? null : prizmaTray
    readonly property var trayItems: Array.from(traySource?.items ?? [])
    readonly property var trayPins: DockTray.normalized(Look.get("dockTrayPins"))
    readonly property bool wantsTray: showsStatus && !inPresentation && traySource?.dockSupported === true && !hiddenParts.includes("tray")
    // A single overflow button is reserved first. Pinned icons only fit where apps leave room.
    readonly property int trayUnit: 42
    readonly property int trayCapacity: wantsTray ? Math.max(0, Math.min(3, Math.floor((spare - systemRoom - limitRoom) / trayUnit) - 1)) : 0
    readonly property var trayShown: DockTray.shown(trayItems, trayPins, trayCapacity)
    readonly property int trayRoom: wantsTray ? (trayShown.length + 1) * trayUnit : 0
    onWantsTrayChanged: {
        if (wantsTray) traySource.refresh()
        else trayPopup?.close()
    }
    function setTrayPin(item) {
        if (!wantsTray || !DockTray.pinnable(trayItems, item)) return
        island.customize("dockTrayPins", DockTray.toggled(trayPins, item.pinKey).join(","))
    }
    function activateTray(id) {
        if (!wantsTray || !statusLaneShown || !DockTray.current(trayItems, id)) return false
        traySource.activate(id)
        return true
    }
    readonly property var keyboardSource: typeof prizmaKeyboard === "undefined" ? null : prizmaKeyboard
    readonly property var keyboardState: keyboardSource?.state ?? ({})
    readonly property bool showsKeyboard: showsStatus && !inPresentation && !island.safeMode
        && keyboardState.available === true && !hiddenParts.includes("keyboard") && spare >= 54
    readonly property int keyboardRoom: showsKeyboard ? 54 : 0
    readonly property int systemRoom: keyboardRoom + (hiddenParts.includes("sound") ? 0 : 37) + (hiddenParts.includes("battery") ? 0 : 88)
    readonly property bool showsSystem: systemRoom > 0 && spare >= systemRoom + trayRoom
    readonly property bool showsLimits: limitRoom > 0 && spare >= systemRoom + limitRoom + trayRoom
    // What was asked for by name comes before what is merely nice to have.
    readonly property var extras: {
        if (inPresentation) return []
        const metrics = island.metrics ?? ({})
        const next = island.nextEvent
        const wanted = [["desktop", 42, prizmaLayouts.showDesktopSupported === true], ["screenTime", 112, screenTime !== null], ["diskSpace", 100, island.homeVolume != null], ["updates", 48, (island.updates?.count ?? 0) > 0], ["event", 132, !!next],
            ["network", 84, (metrics.rxBytesPerSecond ?? -1) >= 0], ["heat", (metrics.gpuTemp ?? -1) >= 0 && (metrics.cpuTemp ?? -1) >= 0 ? 92 : 58, (metrics.cpuTemp ?? -1) >= 0 || (metrics.gpuTemp ?? -1) >= 0],
            ["load", 62, (metrics.cpu ?? -1) >= 0]]
        const fits = []
        let room = systemRoom + limitRoom + trayRoom
        for (const [part, size, there] of wanted) {
            if (!there || hiddenParts.includes(part) || spare < room + size) continue
            room += size
            fits.push([part, size])
        }
        return fits
    }
    readonly property int extraRoom: extras.reduce((sum, entry) => sum + entry[1], 0)
    function showsExtra(part) { return extras.some(entry => entry[0] === part) }
    function rateText(bytes) {
        const amount = Math.max(0, bytes)
        return amount >= 1048576 ? Language.locale().toString(amount / 1048576, "f", amount >= 10485760 ? 0 : 1) + " MB" : Math.round(amount / 1024) + " KB"
    }
    readonly property bool showsWeather: !hiddenParts.includes("weather") && weather.temperature !== undefined
        && spare >= systemRoom + limitRoom + trayRoom + extraRoom + 125
    readonly property bool showsMemory: !hiddenParts.includes("memory") && !inPresentation && (island.memoryPercent ?? -1) >= 0
        && spare >= systemRoom + limitRoom + trayRoom + extraRoom + (showsWeather ? 125 : 0) + 100
    readonly property bool showsSong: !hiddenParts.includes("music") && spare >= systemRoom + limitRoom + trayRoom + extraRoom + (showsWeather ? 125 : 0) + (showsMemory ? 100 : 0) + (Look.refractLayout ? 198 : 140)
    readonly property int entrySlots: Math.max(0, Math.floor((width - 14 - 2 * sideRoom - tailWidth - buttonWidth - leadWidth - groupGap) / buttonStride))
    // Popup.Window was added in Qt 6.8. Older Qt keeps the dock usable by scrolling.
    readonly property bool floatingMenus: typeof overflow.popupType !== "undefined"
    readonly property bool overflowing: floatingMenus && pins.length + windows.length > entrySlots
    readonly property var readingOrder: DockReadings.normalized(Look.get("dockReadingOrder") || (Look.refractLayout ? "music" : ""))
    readonly property var visibleReadings: DockReadings.visibleOrder(readingOrder, statusRow.readingEntries)
    property string readingDrag: ""
    property string readingDragTarget: ""
    readonly property var presentedReadingOrder: readingDrag
        ? DockReadings.moved(readingOrder, visibleReadings, readingDrag, readingDragTarget) : readingOrder
    function readingNeighbour(part, step) {
        const index = visibleReadings.indexOf(part)
        return index < 0 ? "" : visibleReadings[index + step] ?? ""
    }
    function moveReading(part, target) {
        if (inPresentation || !target || part === target || !visibleReadings.includes(part) || !visibleReadings.includes(target)) return
        island.customize("dockReadingOrder", DockReadings.moved(readingOrder, visibleReadings, part, target).join(","))
    }
    function readingKey(part, anchor, event) {
        if (inPresentation) return
        if (event.key === Qt.Key_Escape && readingDrag) {
            finishReadingDrag(false)
            event.accepted = true
            return
        }
        if (DockReadings.defaultOrder.includes(part) && event.modifiers === Qt.ShiftModifier && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
            moveReading(part, readingNeighbour(part, event.key === Qt.Key_Left ? -1 : 1))
            event.accepted = true
        } else if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && event.modifiers === Qt.ShiftModifier)) {
            if (part) openReadingMenu(anchor, part, anchor.spot ?? "")
            else openPartMenu(anchor)
            event.accepted = true
        }
    }
    function finishReadingDrag(commit) {
        const part = readingDrag
        const target = readingDragTarget
        readingDrag = ""
        readingDragTarget = ""
        if (commit) moveReading(part, target)
    }

    readonly property var livePacked: packEntries(floatingMenus ? Math.max(0, entrySlots - (overflowing ? 1 : 0)) : pins.length + windows.length)
    // Hold the row still while an item is being dragged or its menu is open.
    property var packed: ({shown: [], hidden: []})
    Binding on packed {
        value: dock.livePacked
        when: dock.dragFrom < 0 && !dock.pressing && !projectMenu.visible
        restoreMode: Binding.RestoreNone
    }
    // Room for the line between pinned applications and open windows.
    readonly property var projects: inPresentation ? [] : prizmaLayouts.profiles ?? []
    // Start can always search apps/projects itself. Defer the redundant
    // leading shortcuts on very narrow outputs before sacrificing either
    // Start or access to the entries in the overflow.
    readonly property int leadBudget: availableWidth - 14 - 2 * sideRoom - buttonWidth - groupGap - leadGap
        - (pins.length + windows.length > 0 ? buttonStride : 0)
    readonly property bool showsProjects: projects.length > 0 && Look.get("dockProjects") && leadBudget >= buttonStride
    readonly property bool showsApps: Look.get("dockApps") && leadBudget >= buttonStride * (showsProjects ? 2 : 1)
    readonly property int leadWidth: (showsApps ? buttonStride : 0) + (showsProjects ? buttonStride : 0) + leadGap
    readonly property int leadGap: px(11)
    readonly property int groupGap: pins.length > 0 && windows.length > 0 ? px(11) : 0
    readonly property int splitIndex: packed.shown.findIndex(entry => entry.kind === "window")
    readonly property int splitOffset: splitIndex > 0 ? groupGap : 0
    property bool pressing: false
    property bool tipsBlocked: false
    property double menuClosedAt: 0
    // The press that closes a menu must not also activate the icon beneath it.
    function dismissingMenu() {
        return workspaceStart.visible || keyboardMenu.visible || trayPopup.visible || projectMenu.visible || overflow.visible || quick.visible || readingMenu.visible || partMenu.visible || folder.visible || folderMenu.visible || readingPopover.visible || Date.now() - menuClosedAt < 100
    }
    property int dragFrom: -1
    property int dragTo: -1
    // The icon that the dragged one rests on. Letting go there puts both into a folder.
    property int dragOver: -1
    property bool folding: false
    Timer { id: resting; onTriggered: if (dock.dragFrom >= 0 && dock.dragOver >= 0) { dock.folding = true; dock.dragged(dock.dragOffset) } }
    // Workspace uses a long single bar; retain the normal content-width bar in all other layouts.
    readonly property int workspaceDockWidth: Math.round((availableWidth + 24) * 0.86) + 2 * sideRoom
    width: Math.min(availableWidth, Look.workspaceLayout ? Math.max(preferredWidth, workspaceDockWidth) : preferredWidth)
    height: topInset + headroom + trayExtent
    x: screen.virtualX + (place === "left" ? 0 : place === "right" ? screen.width - width : (screen.width - width) / 2)
    // Qt's desktopAvailableHeight spans the virtual desktop. Bound that
    // legacy work-area hint by this screen's height on staggered/mixed outputs.
    y: screen.virtualY + (atTop ? 0 : Math.max(0, Math.min(screen.height, screen.desktopAvailableHeight) - height))

    function mergePins(globalPins, projectIds, findApp) {
        const pins = Array.from(globalPins)
        const seen = new Set(pins.map(app => app.id))
        for (const id of projectIds) {
            if (seen.has(id))
                continue
            const app = findApp(id)
            if (app?.id) {
                pins.push(app)
                seen.add(app.id)
            }
        }
        return pins
    }

    function foldPins(apps, folders) {
        const global = Array.from(desktop.launcherPins ?? []).map(app => app.id)
        const home = {}
        for (const folder of Array.from(folders ?? [])) {
            const members = Array.from(folder.apps ?? []).filter(id => global.includes(id) && !home[id]).map(id => apps.find(app => app.id === id)).filter(Boolean)
            if (members.length < 2) continue
            const place = { id: folder.id, name: folder.name, icon: "", folder: true, apps: members }
            for (const app of members) home[app.id] = place
        }
        const seen = new Set()
        const row = []
        for (const app of apps) {
            const place = home[app.id]
            if (!place) row.push(app)
            else if (!seen.has(place.id)) { seen.add(place.id); row.push(place) }
        }
        return row
    }
    function memberIds(pin) { return pin.folder ? Array.from(pin.apps, app => app.id) : [pin.id] }
    // Only what is pinned everywhere can be kept in a folder; the pins of a project come and go.
    function foldable(entry) {
        return entry?.kind === "pin" && Array.from(desktop.launcherPins ?? []).some(app => memberIds(entry.item).includes(app.id))
    }
    function kindName(ids) {
        const names = { games: Language.text("Oyunlar"), code: Language.text("Geliştirme"), office: Language.text("Ofis"), pictures: Language.text("Grafik"),
            media: Language.text("Medya"), internet: Language.text("İnternet"), system: Language.text("Araçlar") }
        return names[desktop.sharedKind?.(ids) ?? ""] ?? Language.text("Klasör")
    }
    function putTogether(target, dragged) {
        const ids = memberIds(target).concat(memberIds(dragged))
        const kept = target.folder ? target : dragged.folder ? dragged : null
        const others = Array.from(island.dockFolders ?? []).filter(folder => folder.id !== target.id && folder.id !== dragged.id)
        const order = Array.from(desktop.launcherPins ?? []).map(app => app.id)
        const anchor = order.indexOf(memberIds(target)[0])
        const before = order.slice(0, anchor).filter(id => !ids.includes(id))
        island.dockFolders = others.concat([{ id: kept?.id ?? "folder-" + Date.now(), name: kept?.name ?? kindName(ids), apps: ids }])
        desktop.setLauncherPinOrder(before.concat(ids, order.filter(id => !ids.includes(id) && !before.includes(id))))
    }
    function editFolder(id, change) {
        island.dockFolders = Array.from(island.dockFolders ?? []).map(folder => folder.id === id ? Object.assign({}, folder, change) : folder)
            .filter(folder => Array.from(folder.apps).length > 1)
    }
    function takeOut(id, app) {
        const folder = Array.from(island.dockFolders ?? []).find(entry => entry.id === id)
        if (folder) editFolder(id, { apps: Array.from(folder.apps).filter(entry => entry !== app) })
    }
    function dissolve(id) { island.dockFolders = Array.from(island.dockFolders ?? []).filter(folder => folder.id !== id) }

    // Read wherever a window's program is looked up, so that a newly found icon shows at once.
    readonly property int appsRevision: desktop.appsRevision ?? 0
    function windowKey(win) {
        return desktop.windowApp(win.desktopId ?? "", win.app ?? "").id || win.app || win.id
    }

    function groupLeaders(all, groups, pinned) {
        const leaders = []
        for (const key of Object.keys(groups)) {
            if (pinned.includes(key)) continue
            const group = groups[key]
            const current = group.find(win => win.active) ?? group[0]
            leaders.push(Object.assign({}, group[0], { active: !!current.active, title: current.title }))
        }
        return leaders.sort((a, b) => all.findIndex(win => win.id === a.id) - all.findIndex(win => win.id === b.id))
    }

    function entryWindows(entry) {
        if (!grouping) return entry.kind === "window" ? [entry.item] : []
        if (entry.item.folder) return Array.from(entry.item.apps).reduce((all, app) => all.concat(windowGroups[app.id] ?? []), [])
        return windowGroups[entry.kind === "pin" ? entry.item.id : windowKey(entry.item)] ?? []
    }

    // Step through a program's windows, starting from the one in front.
    function cycle(entry, step) {
        const group = entryWindows(entry).filter(win => win.canFocus !== false)
        if (!group.length) return
        const current = group.findIndex(isActive)
        const next = current < 0 ? 0 : (current + step + group.length) % group.length
        prizmaLayouts.focusWindow(group[next].id, screen.name)
    }

    // KWin reports focus at once; the window list only follows on its next refresh.
    // Unread notifications of programs that do not count for themselves: those since the program was last in front.
    property var lastSeen: ({})
    readonly property double startedAt: Date.now()
    readonly property string activeKey: {
        const win = openWindows.find(isActive)
        return win ? windowKey(win) : ""
    }
    property string previousKey: ""
    onActiveKeyChanged: {
        const seen = Object.assign({}, lastSeen)
        for (const key of [previousKey, activeKey]) if (key) seen[key] = Date.now()
        previousKey = activeKey
        lastSeen = seen
    }
    readonly property var notices: island.visibleDesktopNotices ?? []
    readonly property var announced: island.jobSource?.counts ?? ({})
    // The desktop's stand-ins for a missing icon count as none; the initial says more.
    function ownIcon(icon) {
        return ["application-x-executable", "application-default-icon", "wayland", "xorg", "unknown"].includes(icon) ? "" : icon ?? ""
    }
    function openReadingMenu(anchor, part, spot) {
        if (!canOpenPopup || inPresentation || !statusLaneShown || !anchor?.visible) return
        readingMenu.part = part
        readingMenu.spot = spot
        readingMenu.anchor = anchor
        tipsBlocked = true
        const offset = readingMenu.anchorOffset
        readingMenu.popup(anchor, offset.x, offset.y)
    }
    function openPartMenu(anchor, localX) {
        if (!canOpenPopup || inPresentation || !anchor?.visible || !anchor.enabled) return
        partMenu.anchor = anchor
        partMenu.triggerX = localX ?? 0
        tipsBlocked = true
        const offset = partMenu.anchorOffset
        partMenu.popup(anchor, offset.x, offset.y)
    }
    function chosenIcon(app) { return island.iconChoices?.["app:" + plainId(app.id)]?.picture || island.packIcon(island.appIconPack ?? "", [app.icon, plainId(app.id)]) || ownIcon(app.icon) }
    function plainId(id) { return String(id ?? "").toLowerCase().replace(/\.desktop$/, "") }
    function unread(entry) {
        if (inPresentation || island.dockBadges === false || !entryWindows(entry).length) return 0
        if (entry.item.folder) return Array.from(entry.item.apps).reduce((sum, app) => sum + unread({ kind: "pin", item: app }), 0)
        const app = entryApp(entry)
        if (island.mailPrivacyBlocked && (NoticePrivacy.sourceGroup(app.name) || NoticePrivacy.sourceGroup(app.id))) return 0
        const own = announced[plainId(app.id)]
        if (own !== undefined) return own
        const key = entry.kind === "pin" ? entry.item.id : windowKey(entry.item)
        if (key === activeKey) return 0
        const since = Math.max(startedAt, island.clearedHistoryAt ?? 0, lastSeen[key] ?? 0)
        const names = [String(app.name ?? "").toLowerCase(), plainId(app.id)].filter(Boolean)
        return notices.filter(row => row.at > since && names.includes(plainId(row.source))).length
    }
    // Between 0 and 1 while the program reports or is found working, otherwise -1.
    function working(entry) {
        if (entry.item.folder) return Math.max(...Array.from(entry.item.apps, app => working({ kind: "pin", item: app })))
        const id = plainId(entryApp(entry).id)
        const job = id ? Array.from(island.jobs ?? []).find(job => job.progress >= 0 && plainId(island.jobApp(job)) === id) : null
        return job ? job.progress / 100 : -1
    }

    function isActive(win) {
        const current = prizmaLayouts.activeWindowId
        return current ? win.id === current : win.active === true
    }

    function closeEntry(ids) {
        ids = ids.filter(id => openWindows.find(win => win.id === id)?.canClose !== false)
        if (ids.length > 1) prizmaLayouts.closeWindows(ids, screen.name)
        else if (ids.length) prizmaLayouts.closeWindow(ids[0], screen.name)
    }

    function arrangeWindows(windows, order) {
        const known = order.map(id => windows.find(window => window.id === id)).filter(Boolean)
        return known.concat(Array.from(windows).filter(window => !order.includes(window.id)))
    }

    function moveId(ids, id, neighbor, after) {
        if (id === neighbor || !ids.includes(id) || !ids.includes(neighbor))
            return ids
        const moved = ids.filter(entry => entry !== id)
        moved.splice(moved.indexOf(neighbor) + (after ? 1 : 0), 0, id)
        return moved
    }

    // Pinned items and running windows are separate groups within the row.
    function dropIndex(from, offset) {
        const shown = packed.shown
        const kind = shown[from].kind
        const first = shown.findIndex(entry => entry.kind === kind)
        const last = first + shown.filter(entry => entry.kind === kind).length - 1
        return Math.max(first, Math.min(last, from + Math.round(offset / buttonStride)))
    }

    // Icons make way for the dragged one. When it rests on one of them a moment, a folder is meant.
    function dragged(offset) {
        dragOffset = offset
        const step = offset / buttonStride
        const count = step < 0 ? Math.ceil(-step - 0.25) : Math.ceil(step - 0.25)
        const over = dragFrom + (step < 0 ? -count : count)
        const gap = count - Math.abs(step)
        const able = count > 0 && foldable(packed.shown[over]) && foldable(packed.shown[dragFrom])
        // Before the middle of its neighbour the icon lies on it; beyond, the neighbour has already moved aside.
        const early = able && gap > 0.2 && gap <= 0.62
        if (!able || over !== dragOver) { folding = false; dragOver = able ? over : -1; restedAt = NaN }
        if (!able) resting.stop()
        else if (!folding && !(Math.abs(step - restedAt) < 0.08)) {
            restedAt = step
            resting.interval = early ? 240 : 650
            resting.restart()
        }
        dropTo = dropIndex(dragFrom, offset)
        dragTo = folding || early ? dropIndex(dragFrom, Math.sign(step) * (count - 1) * buttonStride) : dropTo
    }
    property real dragOffset: 0
    property real restedAt: NaN
    property int dropTo: -1

    function finishDrag() {
        const from = dragFrom
        const to = dropTo
        const shown = packed.shown
        const target = folding ? shown[dragOver] : null
        dragFrom = -1
        dragTo = -1
        dropTo = -1
        dragOver = -1
        folding = false
        resting.stop()
        if (from >= 0 && target) {
            putTogether(target.item, shown[from].item)
            return
        }
        if (from < 0 || to < 0 || from === to)
            return
        const id = shown[from].item.id
        const neighbor = shown[to].item.id
        if (shown[from].kind === "window") {
            windowOrder = moveId(windowOrder, id, neighbor, to > from)
            return
        }
        const globalPins = Array.from(desktop.launcherPins ?? []).map(app => app.id)
        if (foldable(shown[from])) {
            // Project pins follow the global ones, so dropping among them means last. A folder moves as a whole.
            const places = pins.filter(pin => memberIds(pin).some(member => globalPins.includes(member)))
            const names = places.map(pin => pin.id)
            const target = names.includes(neighbor) ? neighbor : names[names.length - 1]
            desktop.setLauncherPinOrder(moveId(names, id, target, to > from).reduce((all, name) => all.concat(memberIds(places.find(pin => pin.id === name))), []))
        } else if (projectPinIds.includes(neighbor)) {
            const updated = Object.assign({}, island.dockProjectPins)
            updated[projectPath] = moveId(Array.from(projectPinIds), id, neighbor, to > from)
            island.dockProjectPins = updated
        }
    }

    function entryApp(entry) {
        return entry.kind === "pin" || appsRevision < 0 ? entry.item : desktop.windowApp(entry.item.desktopId ?? "", entry.item.app ?? "")
    }

    function entryName(entry) {
        if (entry.kind !== "window")
            return entry.item.name
        const item = entry.item
        const app = desktop.windowApp(item.desktopId ?? "", item.app ?? "")
        const safeName = app.name || item.app || (Qt.uiLanguage === "en" ? "Window" : "Pencere")
        return inPresentation ? safeName : (item.title || safeName)
    }

    function contextKey(event) {
        return event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))
    }

    // After a mouse click elsewhere, a focused icon would only look as if it had been clicked.
    function restoreFocus(anchor, keyboardDismissal = false) {
        if (!keyboardDismissal)
            return
        Qt.callLater(() => {
            if (!canOpenPopup)
                return
            requestActivate()
            const target = anchor?.visible ? anchor : launcherButton
            target.forceActiveFocus()
        })
    }

    function openEntryMenu(entry, anchor, fromOverflow = false, keyboard = false) {
        if (!floatingMenus || !canOpenPopup)
            return false
        if (entry.item.folder) {
            preview.dismiss()
            folderMenu.place = entry.item
            folderMenu.anchor = anchor
            Qt.callLater(() => {
                if (dock.canOpenPopup)
                    folderMenu.popup(anchor, 0, dock.popupY(anchor, folderMenu.implicitHeight, 8))
            })
            if (fromOverflow) overflow.close()
            return true
        }
        const app = entryApp(entry).id ?? ""
        const windowIds = entryWindows(entry).map(win => win.id)
        const projectAllowed = !!projectPath && !!app && !inPresentation
        if (!app && !windowIds.length)
            return false
        projectMenu.appId = app
        projectMenu.windowIds = windowIds
        preview.dismiss()
        projectMenu.path = projectAllowed ? projectPath : ""
        projectMenu.anchor = anchor
        projectMenu.keyboardOpening = keyboard
        projectMenu.keyboardDismissal = false
        if (fromOverflow) {
            overflow.returnFocus = false
            overflow.close()
            Qt.callLater(() => {
                if (dock.canOpenPopup)
                    projectMenu.popup(anchor, 0, dock.popupY(anchor, projectMenu.implicitHeight, 8))
            })
        } else {
            projectMenu.popup(anchor, 0, dock.popupY(anchor, projectMenu.implicitHeight, 8))
        }
        return true
    }

    function activateOverflow(entry) {
        overflow.returnFocus = false
        overflow.close()
        if (entry.item.folder) { Qt.callLater(openFolder, entry.item, overflowButton); return }
        activate(entry)
    }

    function toggleProjectPin(path, id) {
        if (!path || !id || island.presentationMode)
            return
        const updated = Object.assign({}, island.dockProjectPins)
        const current = updated[path] ?? []
        const ids = current.includes(id) ? current.filter(pin => pin !== id) : current.concat(id)
        if (ids.length) updated[path] = ids
        else delete updated[path]
        island.dockProjectPins = updated
    }

    function packEntries(slots) {
        const pinned = Array.from(pins, pin => ({ kind: "pin", item: pin }))
        const running = Array.from(windows, win => ({ kind: "window", item: win }))
        const active = running.find(entry => entry.item.active)
        const preferred = active
            ? [active].concat(pinned, running.filter(entry => entry !== active))
            : pinned.concat(running)
        const chosen = new Set(preferred.slice(0, slots))
        const originalOrder = pinned.concat(running)
        return { shown: originalOrder.filter(entry => chosen.has(entry)),
                 hidden: originalOrder.filter(entry => !chosen.has(entry)) }
    }

    function openFolder(place, anchor, renaming = false) {
        if (!canOpenPopup) return
        preview.dismiss()
        folder.placeId = place.id
        folder.anchor = anchor
        folder.renaming = renaming
        folder.open()
    }

    function activate(entry) {
        if (entryWindows(entry).length) {
            const group = entryWindows(entry)
            if (island.dockMinimize !== false && group.length === 1 && group[0].canMinimize !== false && isActive(group[0]) && !group[0].minimized)
                prizmaLayouts.minimizeWindow(group[0].id, screen.name)
            else
                cycle(entry, 1)
            return false // Existing window action, not a new launch.
        }
        const running = openWindows.find(win =>
            desktop.windowApp(win.desktopId ?? "", win.app ?? "").id === entry.item.id)
        if (running) {
            prizmaLayouts.focusWindow(running.id, screen.name)
            return false
        }
        return island.launch(entry.item.id) === true
    }

    // A press or keyboard focus shows; focus left behind by a mouse click does not.
    component Plate: Rectangle {
        required property var button
        property bool lit: false
        // On coloured glass every place on the bar is a tile of its own.
        property color stain: Look.slab
        readonly property color tile: lit ? Look.panes.teal : stain
        radius: dock.px(11)
        color: Look.stained ? Qt.lighter(tile, button.down ? 1.5 : button.hovered ? 1.25 : 1)
            : Look.neon && lit ? Qt.alpha(dock.accent, 0.2) : button.down ? "#2effffff" : lit ? "#21ffffff" : button.hovered ? "#12ffffff" : "transparent"
        border.color: button.visualFocus ? dock.accent : lit ? "#14ffffff" : "transparent"
        Behavior on color { ColorAnimation { duration: Look.time(140) } }
    }
    // Up to four small icons on one tile.
    component FolderFace: Rectangle {
        id: face
        property var apps: []
        radius: width * 0.26
        color: Look.chip
        border { width: 1; color: "#1fffffff" }
        Grid {
            anchors.centerIn: parent
            columns: 2
            spacing: face.width * 0.07
            Repeater {
                model: Array.from(face.apps).slice(0, 4)
                AppIcon {
                    required property var modelData
                    width: face.width * 0.36; height: width
                    icon: dock.chosenIcon(modelData)
                    name: modelData.name
                }
            }
        }
    }
    // Reordering is explicit (Shift-drag), so clicking a live reading still
    // performs its original action. A canceled pointer grab never persists it.
    component ReadingReorder: DragHandler {
        required property string part
        target: null
        acceptedButtons: Qt.LeftButton
        acceptedModifiers: Qt.ShiftModifier
        enabled: !dock.inPresentation && DockReadings.defaultOrder.includes(part)
        yAxis.enabled: false
        cursorShape: active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        grabPermissions: PointerHandler.CanTakeOverFromAnything
        onGrabChanged: (transition, point) => {
            if (transition === PointerDevice.GrabExclusive) {
                dock.readingDrag = part
                dock.readingDragTarget = part
            } else if (dock.readingDrag === part && (transition === PointerDevice.UngrabExclusive || transition === PointerDevice.CancelGrabExclusive)) {
                dock.finishReadingDrag(transition === PointerDevice.UngrabExclusive)
            }
        }
        onActiveTranslationChanged: if (active && dock.readingDrag === part)
            dock.readingDragTarget = DockReadings.targetAt(dock.readingOrder, statusRow.readingEntries, statusRow.spacing, part, activeTranslation.x)
    }
    component Reading: Button {
        id: reading
        property string tip: ""
        // The place whose icon a right click changes.
        property string spot: ""
        property string part: spot
        readonly property bool canReorder: DockReadings.defaultOrder.includes(part)
        transform: Translate {
            x: statusRow.readingOffsets[reading.part] ?? 0
            Behavior on x { enabled: dock.readingDrag !== "" && !dock.island.motionDisabled; NumberAnimation { duration: Look.time(120); easing.type: Easing.OutCubic } }
        }
        Accessible.description: canReorder ? Language.text("Shift ile sürükle veya Shift ve ok tuşlarıyla sırala") : ""
        Keys.onPressed: event => dock.readingKey(reading.part, reading, event)
        ReadingReorder { part: reading.part }
        // On press, like the program icons, so the menu is there before the hand moves on.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onPressed: {
                dock.tipsBlocked = true
                if (reading.part) Qt.callLater(dock.openReadingMenu, reading, reading.part, reading.spot)
                else Qt.callLater(dock.openPartMenu, reading)
            }
        }
        anchors.verticalCenter: parent?.verticalCenter
        padding: 0
        leftPadding: dock.px(dock.separateReadings ? 11 : 7)
        rightPadding: leftPadding
        height: dock.px(36)
        hoverEnabled: true
        focusPolicy: Qt.TabFocus
        Accessible.name: tip
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        background: Plate {
            button: reading; stain: Look.panes.plum; lit: dock.readingDrag === reading.part && reading.part !== ""
            radius: dock.separateReadings ? height / 2 : dock.px(10)
            Loader {
                active: dock.separateReadings && reading.visible && !(dock.refractStatus && reading.parent === statusCore && reading.canReorder)
                anchors.centerIn: parent
                width: parent.width
                z: -1
                sourceComponent: DockSurface {}
            }
        }
        PanelToolTip {
            parent: reading
            floating: dock.floatingMenus
            text: reading.tip
            visible: reading.hovered && !reading.down && !dock.tipsBlocked && !readingPopover.visible && dock.readingDrag === "" && text !== ""
        }
    }
    component ReadingIcon: Glyph {
        width: dock.px(17); height: width
        panel: dock.island
        tileScale: 1.32
    }
    component ReadingRing: Item {
        id: ring
        required property real share
        required property color tone
        readonly property real lineWidth: dock.px(2)
        readonly property real ringRadius: Math.max(1, Math.min(width, height) / 2 - lineWidth / 2)
        Shape {
            anchors.fill: parent
            ShapePath {
                strokeColor: Look.chip; strokeWidth: ring.lineWidth; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: ring.width/2; centerY: ring.height/2; radiusX: ring.ringRadius; radiusY: ring.ringRadius; startAngle: -90; sweepAngle: 359.9 }
            }
            ShapePath {
                strokeColor: ring.share > 0 ? ring.tone : "transparent"; strokeWidth: ring.lineWidth; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: ring.width/2; centerY: ring.height/2; radiusX: ring.ringRadius; radiusY: ring.ringRadius; startAngle: -90; sweepAngle: Math.max(0.1, Math.min(1, ring.share) * 359.9) }
            }
        }
    }
    component ReadingText: Text {
        maximumLineCount: 1
        color: (Look.light ? Look.ink : "#f5f3f1")
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: Look.family; pixelSize: dock.type(11); weight: Font.DemiBold; features: ({ "tnum": 1 }) }
    }
    // Also the handle for the dock's size, as on a Mac: hold it and move up or down. A double click resets it.
    component Divider: Rectangle {
        // Still there to be pulled when it is not drawn.
        opacity: Look.get("dockLines") || grip.containsMouse || grip.pressed ? 1 : 0
        width: 1
        height: dock.px(24)
        gradient: Gradient {
            GradientStop { position: 0; color: "#00ffffff" }
            GradientStop { position: 0.5; color: grip.containsMouse || grip.pressed ? "#d0ffffff" : "#52ffffff" }
            GradientStop { position: 1; color: "#00ffffff" }
        }
        MouseArea {
            id: grip
            objectName: "dockResizer"
            enabled: !dock.island.safeMode
            anchors.centerIn: parent
            width: 11
            height: dock.trayHeight
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SizeVerCursor
            property real startSize: 0
            property bool localResize: false
            property var startTarget: null
            property real startDistance: -1
            property real lastDistance: 0
            property int growth: 0
            property bool grown: false
            function distance(mouse) { const y = mapToItem(null, mouse.x, mouse.y).y; return dock.atTop ? y : dock.height - y }
            onPressed: {
                startSize = dock.visualProfile.size
                localResize = dock.visualProfile.localSize
                startTarget = dock.visualProfile.target
                startDistance = -1
                const before = dock.height
                dock.resizing = true
                growth = dock.height - before
                grown = false
                settling.restart()
            }
            // The first place that counts is the one after the window has taken its working height.
            Timer { id: settling; interval: 70 }
            onPositionChanged: mouse => {
                if (!pressed || settling.running || dock.island.safeMode) return
                const now = distance(mouse)
                if (startDistance < 0) { startDistance = lastDistance = now; return }
                // On a busy computer the window grows only now. The pointer then seems to leap by just that much.
                if (!grown && growth > 8 && Math.abs(lastDistance - now - growth) <= 3) {
                    grown = true
                    startDistance += now - lastDistance
                }
                lastDistance = now
                const size = Math.round(startSize + (now - startDistance) / 46 * 100)
                const bounded = Math.max(dock.smallestSize, Math.min(dock.largestSize, size))
                if (localResize) dock.island.setDockOutputPreference(startTarget, "size", bounded)
                else dock.island.dockSize = bounded
            }
            onReleased: dock.resizing = false
            onCanceled: dock.resizing = false
            onDoubleClicked: {
                if (dock.island.safeMode) return
                if (dock.visualProfile.localSize)
                    dock.island.setDockOutputPreference(dock.visualProfile.target, "size", null)
                else dock.island.dockSize = 80
            }
        }
    }

    // Files dragged over the dock keep it up as the pointer does.
    DropArea {
        id: fileOver
        x: dock.inputArea.x; y: dock.inputArea.y
        width: dock.inputArea.width; height: dock.inputArea.height
        z: -2
        onEntered: drag => { drag.accepted = drag.hasUrls }
        onDropped: drop => { drop.accepted = false }
        HoverHandler { id: edge }
    }
    component DockSurface: Rectangle {
        id: surface
        height: dock.trayHeight
        radius: (Look.smoothStructure || Look.refractLayout) && !("dockRadius" in Look.values) ? height / 2 : dock.px(Look.get("dockRadius"))
        HoverHandler { id: overSurface; blocking: false }
        scale: Look.smoothPanels && overSurface.hovered && !dock.island.motionDisabled ? 1 + Math.min(0.02, 3 / Math.max(width, 1)) : 1
        Behavior on scale { NumberAnimation { duration: Look.time(155); easing.type: Easing.OutCubic } }
        // The rim: lit from above, gone at the bottom.
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(Qt.tint("#4a4a4e", Qt.alpha(dock.glowTone, 0.22 * Math.min(1.4, dock.glow))), surface.cover) }
            GradientStop { position: 0.5; color: Qt.alpha("#26262a", surface.cover) }
            GradientStop { position: 1; color: Qt.alpha("#161618", surface.cover) }
        }
        // A rim below a clear bar would shine through it.
        readonly property real cover: Look.liquidGlass || Look.get("dockOpacity") < 100 ? 0 : 1
        GlassShadow { cornerRadius: surface.radius; floating: true; strength: Look.liquidGlass ? 0 : Look.smoothPanels ? 0.45 : surface.cover * 0.85 }
        Rectangle {
            anchors.fill: parent
            anchors.margins: Look.smoothPanels ? 0 : 1
            radius: surface.radius - anchors.margins
            color: Qt.alpha(Look.ground, dock.solidity)
            visible: !Look.liquidGlass
        }
        // The selected material follows the existing dock geometry, including
        // custom lanes. Split lanes do not request unsupported blur regions.
        Loader {
            anchors.fill: parent
            active: Look.liquidGlass
            sourceComponent: GlassSurface {
                objectName: "liquidDockMaterial"
                radius: surface.radius
                deep: true
                tint: dock.accent
                material: Object.assign({}, dock.island.glassMaterial, {
                    transparency: 1 - dock.solidity, blurred: tray.clear
                })
            }
        }
        // Tayf: the spectrum along the straight part of the top edge. The shape of the bar is the user's in every theme.
        Rectangle {
            visible: Look.lined
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: surface.radius; rightMargin: surface.radius }
            height: 2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Look.spectrum[0] }
                GradientStop { position: 0.2; color: Look.spectrum[1] }
                GradientStop { position: 0.4; color: Look.spectrum[2] }
                GradientStop { position: 0.6; color: Look.spectrum[3] }
                GradientStop { position: 0.8; color: Look.spectrum[4] }
                GradientStop { position: 1; color: Look.spectrum[5] }
            }
        }
        // Clear and blurred: the light edge of the glass, or the glowing one of a neon tube.
        Rectangle {
            visible: !Look.liquidGlass && (Look.frosted || Look.neon)
            anchors.fill: parent
            radius: surface.radius
            color: "transparent"
            border { width: 1; color: Look.neon ? Qt.alpha(dock.accent, 0.8) : Look.edge("") }
        }
        Halo { visible: Look.neon && dock.glow > 0; tone: dock.accent; cornerRadius: surface.radius; strength: 0.7 * dock.glow; spread: 16; layers: 9 }
    }
    Item {
        id: tray
        objectName: "dockTray"
        x: dock.sideRoom
        y: dock.atTop ? dock.topInset + dock.bottomGap - Math.round(dock.slide * dock.height)
            : dock.headroom + Math.round(dock.slide * (dock.trayExtent + 24))
        width: dock.width - 2 * dock.sideRoom
        height: dock.trayHeight
        readonly property real radius: dock.px(Look.get("dockRadius"))
        DockSurface {
            objectName: "dockAppsSurface"
            x: dock.islandGap ? dock.leftTail : 0
            width: dock.islandGap ? Math.max(0, tray.width - dock.tailWidth) : tray.width
        }
        readonly property real clockSpan: clockGap.visible ? clockButton.width + dock.px(22) + dock.islandGap : 0
        Loader {
            objectName: "dockClockSurface"
            active: dock.statusLaneShown && !dock.customGroups && tray.clockSpan > 0
            x: dock.readingsFirst ? Math.max(0, dock.tailWidth - tray.clockSpan) : tray.width - width
            width: Math.max(0, tray.clockSpan - dock.islandGap)
            sourceComponent: DockSurface {}
        }
        Loader {
            objectName: "dockStatusSurface"
            active: dock.statusLaneShown && !dock.customGroups && dock.islandGap > 0 && !dock.separateReadings
            x: dock.readingsFirst ? 0 : tray.width - tray.clockSpan - width
            width: Math.max(0, dock.tailWidth - dock.islandGap - tray.clockSpan)
            sourceComponent: DockSurface {}
        }
        // Custom lanes may occur on both sides of apps. Each lane gets
        // one solid island; smooth themes retain their individual surfaces.
        Loader {
            objectName: "dockLeftGroupSurface"
            active: dock.customGroups && dock.islandGap > 0 && !dock.separateReadings && dock.leftTail > 0
            x: 0; width: Math.max(0, dock.leftTail - dock.islandGap)
            sourceComponent: DockSurface {}
        }
        Loader {
            objectName: "dockRightGroupSurface"
            active: dock.customGroups && dock.islandGap > 0 && !dock.separateReadings && dock.rightTail > 0
            x: tray.width - dock.rightTail + dock.islandGap
            width: Math.max(0, dock.rightTail - dock.islandGap)
            sourceComponent: DockSurface {}
        }
        readonly property bool clear: !dock.islandGap && Look.blurred && Look.get("dockOpacity") < 95 && !dock.tucked
        function askBlur() { desktop.blurWindow?.(dock, Qt.rect(x, y, width, height), radius, clear) }
        onClearChanged: Qt.callLater(askBlur)
        onXChanged: Qt.callLater(askBlur)
        onYChanged: Qt.callLater(askBlur)
        onWidthChanged: Qt.callLater(askBlur)
        onHeightChanged: Qt.callLater(askBlur)
        onRadiusChanged: Qt.callLater(askBlur)
        Connections { target: dock; function onVisibleChanged() { if (dock.visible) Qt.callLater(tray.askBlur) } }
        Component.onCompleted: Qt.callLater(askBlur)
        HoverHandler { id: trayHover }
        // The bare ground of the bar offers what could stand on it.
        MouseArea {
            objectName: "dockGround"
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onPressed: mouse => { dock.tipsBlocked = true; Qt.callLater(dock.openPartMenu, tray, mouse.x) }
        }
        // Where the pointer is along the row, for icons to grow around it.
        readonly property bool waving: dock.magnifies && trayHover.hovered && dock.dragFrom < 0 && dock.readingDrag === ""
            && !projectMenu.visible && !overflow.visible && !projectChoices.visible && !quick.visible && !folder.visible
        function growth(item) {
            if (!dock.magnifies) return 1
            if (!waving || dock.resizing) return 1
            const centre = item.mapToItem(tray, item.width / 2, 0).x
            const distance = Math.abs(trayHover.point.position.x - centre) / (dock.buttonStride * 1.9)
            return distance >= 1 ? 1 : 1 + Look.get("dockGrow") / 100 * (0.5 + 0.5 * Math.cos(Math.PI * distance))
        }
        Flickable {
            id: stripViewport
            anchors.fill: parent
            anchors.margins: Look.unit
            anchors.leftMargin: 6 + dock.leftTail
            anchors.rightMargin: 6 + dock.rightTail
            clip: !dock.floatingMenus
            contentWidth: strip.implicitWidth + dock.splitOffset
            interactive: !dock.floatingMenus && contentWidth > width
            boundsBehavior: Flickable.StopAtBounds
            Divider {
                objectName: "dockSeparator"
                visible: dock.splitOffset > 0
                x: strip.x + dock.leadWidth + (dock.splitIndex + 1) * dock.buttonStride - 1 + (dock.groupGap - width) / 2
                y: (stripViewport.height - height) / 2
            }
            Row {
                id: strip
                x: Look.workspaceLayout ? 0 : Math.max(0, (stripViewport.width - implicitWidth - dock.splitOffset) / 2)
                y: (stripViewport.height - implicitHeight) / 2
                spacing: dock.iconRoom
                PanelButton {
                    id: launcherButton
                    objectName: "dockStart"
                    text: qsTr(Language.text("Başlat"))
                    iconOnly: true
                    width: dock.buttonWidth; height: dock.buttonHeight
                    background: Plate { button: launcherButton; stain: Look.panes.plum }
                    readonly property bool changed: Object.keys(dock.island.iconChoices?.search ?? {}).length > 0
                    ReadingIcon {
                        anchors.centerIn: parent
                        width: dock.px(21)
                        visible: launcherButton.changed
                        transformOrigin: Item.Bottom
                        scale: tray.growth(launcherButton)
                        spot: "search"
                        name: "search"
                    }
                    PrismMark {
                        visible: !launcherButton.changed
                        anchors.centerIn: parent
                        width: dock.px(23); height: width
                        tint: dock.accent
                        transformOrigin: Item.Bottom
                        scale: tray.growth(launcherButton) * (launcherButton.down ? 0.92 : 1)
                        Behavior on scale { enabled: dock.magnifies; NumberAnimation { duration: Look.time(110); easing.type: Easing.OutCubic } }
                    }
                    floatingTip: dock.floatingMenus
                    tipEnabled: !quick.visible && !workspaceStart.visible && !dock.tipsBlocked
                    property bool dismissal: false
                    onPressed: dismissal = dock.dismissingMenu()
                    onClicked: {
                        const ignored = dismissal
                        dismissal = false
                        if (dock.inPresentation) dock.island.toggle("search")
                        else if (workspaceStart.visible || workspaceStart.pending) workspaceStart.abandon()
                        else if (quick.visible) quick.close()
                        else if (!ignored) {
                            if (workspaceStart.permitted) workspaceStart.begin()
                            else if (Look.refractLayout) dock.island.toggle("search")
                            else if (Look.workspaceLayout !== true || !dock.floatingMenus) quick.open()
                        }
                    }
                }
                PanelButton {
                    id: appsButton
                    objectName: "dockApps"
                    visible: dock.showsApps
                    text: Language.text("Uygulamalar")
                    iconOnly: true
                    iconSize: dock.px(20)
                    width: dock.buttonWidth; height: dock.buttonHeight
                    magnify: tray.growth(appsButton)
                    Behavior on magnify { enabled: dock.magnifies; NumberAnimation { duration: Look.time(110); easing.type: Easing.OutCubic } }
                    background: Plate { button: appsButton; stain: Look.panes.plum }
                    ReadingIcon { anchors.centerIn: parent; width: dock.px(20); scale: appsButton.magnify > 0 ? appsButton.magnify : 1; spot: "apps"; name: "apps" }
                    floatingTip: dock.floatingMenus
                    onClicked: dock.island.toggle("search")
                }
                PanelButton {
                    id: projectButton
                    objectName: "dockProjects"
                    visible: dock.showsProjects
                    text: dock.projects.length === 1 ? Language.text("Projeyi aç · ") + dock.projects[0].name : Language.text("Projeler")
                    iconOnly: true
                    iconSize: dock.px(20)
                    width: dock.buttonWidth; height: dock.buttonHeight
                    magnify: tray.growth(projectButton)
                    background: Plate { button: projectButton; stain: Look.panes.plum }
                    ReadingIcon { anchors.centerIn: parent; width: dock.px(20); scale: projectButton.magnify > 0 ? projectButton.magnify : 1; spot: "projects"; name: "layouts" }
                    Behavior on magnify { enabled: dock.magnifies; NumberAnimation { duration: Look.time(110); easing.type: Easing.OutCubic } }
                    enabled: !prizmaLayouts.busy || projectChoices.visible
                    opacity: 1
                    floatingTip: dock.floatingMenus
                    onClicked: dock.projects.length === 1 ? dock.island.openProject(dock.projects[0].id)
                        : projectChoices.popup(projectButton, 0, dock.popupY(projectButton, projectChoices.implicitHeight, 8))
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: dock.island.toggle("project", true)
                    }
                }
                Item {
                    width: Math.max(1, dock.leadGap - dock.iconRoom); height: dock.buttonHeight
                    Divider { anchors.centerIn: parent }
                }
                Repeater {
                    model: dock.packed.shown
                    PanelButton {
                        id: dockEntry
                        required property var modelData
                        readonly property bool windowEntry: modelData.kind === "window"
                        readonly property var entryGroup: dock.entryWindows(modelData)
                        readonly property var item: modelData.item
                        required property int index
                        readonly property bool dragged: dock.dragFrom === index
                        objectName: "dockEntry-" + item.id
                        width: dock.buttonWidth; height: dock.buttonHeight
                        z: dragged ? 1 : 0
                        magnify: fileTarget.containsDrag ? 1.3 : index === dock.dragOver && dock.folding ? 1.12 : tray.growth(dockEntry)
                        Behavior on magnify { enabled: dock.magnifies; NumberAnimation { duration: Look.time(110); easing.type: Easing.OutCubic } }
                        // The icon stands free; only the program in front rests on a faint plate.
                        readonly property bool inFront: entryGroup.some(dock.isActive)
                        background: Plate { button: dockEntry; lit: dockEntry.inFront || dockEntry.index === dock.dragOver && dock.folding }
                        readonly property bool folded: item.folder === true
                        FolderFace {
                            visible: dockEntry.folded
                            anchors.centerIn: parent
                            width: dock.iconPixels; height: width
                            apps: dockEntry.folded ? dockEntry.item.apps : []
                            transformOrigin: Item.Bottom
                            scale: (dockEntry.magnify > 0 ? dockEntry.magnify : 1) * (dockEntry.down ? 0.92 : 1)
                        }
                        TapHandler {
                            acceptedButtons: Qt.MiddleButton
                            enabled: !dockEntry.folded
                            onTapped: {
                                if (Look.get("middleClose")) dock.closeEntry(dockEntry.entryGroup.map(w => w.id))
                                else {
                                    const id = dock.entryApp(dockEntry.modelData).id
                                    if (id) dock.island.launch(id)
                                }
                            }
                        }
                        // Files dropped on an icon open in that program.
                        DropArea {
                            id: fileTarget
                            objectName: "dockDrop"
                            anchors.fill: parent
                            onEntered: drag => { drag.accepted = drag.hasUrls && !dockEntry.folded && !!dock.entryApp(dockEntry.modelData).id }
                            onDropped: drop => {
                                const id = dock.entryApp(dockEntry.modelData).id
                                if (drop.hasUrls && id && desktop.openWith(id, drop.urls)) {
                                    drop.accept(Qt.CopyAction)
                                    dockEntry.startHop(false)
                                }
                            }
                        }
                        property real hop: 0
                        property bool launchFeedback: false
                        readonly property bool hopAllowed: visible && dock.visible && !dock.tucked && !dock.fullscreenHidden
                            && !dock.island.motionDisabled
                        readonly property bool launchHopAllowed: hopAllowed && Look.get("dockHop") && !entryGroup.length
                        function stopHop() {
                            hopping.stop()
                            hop = 0
                            launchFeedback = false
                        }
                        function startHop(forLaunch) {
                            if (!hopAllowed || (forLaunch && !launchHopAllowed)) return
                            stopHop()
                            launchFeedback = forLaunch
                            hopping.restart()
                        }
                        // A duration binding alone cannot cancel an animation
                        // already in flight. Reset immediately on policy/visibility
                        // changes, or when the launched window actually appears.
                        onHopAllowedChanged: if (!hopAllowed) stopHop()
                        onLaunchHopAllowedChanged: if (launchFeedback && !launchHopAllowed) stopHop()
                        readonly property int unread: dock.unread(modelData)
                        readonly property real working: dock.working(modelData)
                        Rectangle {
                            objectName: "dockBadge"
                            visible: dockEntry.unread > 0
                            anchors { right: parent.right; top: parent.top; rightMargin: dock.px(1); topMargin: dock.px(1) }
                            z: 2
                            height: dock.px(16)
                            width: Math.max(height, badgeText.implicitWidth + dock.px(8))
                            radius: height / 2
                            color: "#ff4d4f"
                            border { width: 1.5; color: Look.ground }
                            Text {
                                id: badgeText
                                anchors.centerIn: parent
                                text: dockEntry.unread > 99 ? "99+" : dockEntry.unread
                                color: "#ffffff"
                                font { family: Look.family; pixelSize: dock.type(10); weight: Font.Bold }
                            }
                        }
                        Rectangle {
                            objectName: "dockWorking"
                            visible: dockEntry.working >= 0
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: dock.px(5) }
                            z: 2
                            width: dock.px(30); height: dock.px(6)
                            radius: height / 2
                            color: "#e6000000"
                            GlowBar {
                                anchors { fill: parent; margins: Math.max(1, dock.px(1.5)) }
                                tone: dock.glowTone
                                progress: Math.max(0, dockEntry.working)
                            }
                        }
                        SequentialAnimation {
                            id: hopping
                            loops: 2
                            onFinished: dockEntry.launchFeedback = false
                            NumberAnimation { target: dockEntry; property: "hop"; to: dock.px(13); duration: Look.time(190); easing.type: Easing.OutQuad }
                            NumberAnimation { target: dockEntry; property: "hop"; to: 0; duration: Look.time(230); easing.type: Easing.InQuad }
                        }
                        text: dock.entryName(modelData) + (unread > 0 ? " · " + Language.text("%1 bildirim").arg(unread) : "")
                        glyph: dock.chosenIcon(dock.entryApp(modelData))
                        // Neighbours step aside to show where the item will land.
                        transform: Translate {
                            y: -dockEntry.hop
                            readonly property int base: dockEntry.windowEntry ? dock.splitOffset : 0
                            x: base + (dockEntry.dragged ? dragger.activeTranslation.x
                                : dock.dragFrom < 0 ? 0
                                : dockEntry.index > dock.dragFrom && dockEntry.index <= dock.dragTo ? -dock.buttonStride
                                : dockEntry.index < dock.dragFrom && dockEntry.index >= dock.dragTo ? dock.buttonStride : 0)
                            Behavior on x {
                                enabled: dock.dragFrom >= 0 && !dockEntry.dragged && !dock.island.motionDisabled
                                NumberAnimation { duration: Look.time(130); easing.type: Easing.OutCubic }
                            }
                        }
                        DragHandler {
                            id: dragger
                            target: null
                            yAxis.enabled: false
                            cursorShape: active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                            grabPermissions: PointerHandler.CanTakeOverFromAnything
                            onActiveChanged: {
                                if (active) {
                                    dock.dragTo = dock.dropTo = dockEntry.index
                                    dock.dragFrom = dockEntry.index
                                } else if (dockEntry.dragged) {
                                    dock.finishDrag()
                                }
                            }
                            onActiveTranslationChanged: if (active && dockEntry.dragged) dock.dragged(activeTranslation.x)
                        }
                        initial: folded ? "" : (dock.entryApp(modelData).name || modelData.item.app || dock.entryName(modelData) || "?").trim().charAt(0).toLocaleUpperCase()
                        iconShelf: "dock/"
                        appIcon: true; iconOnly: true
                        iconSize: dock.iconPixels
                        accent: dock.accent
                        floatingTip: dock.floatingMenus
                        tipEnabled: (!entryGroup.length || folded) && !folder.visible && !dock.tipsBlocked && dock.dragFrom < 0 && !projectMenu.visible && !overflow.visible
                        focusPolicy: Qt.TabFocus
                        property bool dismissal: false
                        onHoveredChanged: {
                            if (!hovered) dock.tipsBlocked = false
                            if (hovered && entryGroup.length && !dockEntry.folded && !dock.tipsBlocked) preview.offer(modelData, dockEntry)
                            else preview.leave()
                        }
                        WheelHandler {
                            property real carried: 0
                            onWheel: event => {
                                carried += event.angleDelta.y
                                if (Math.abs(carried) < 120) return
                                dock.cycle(dockEntry.modelData, carried < 0 ? 1 : -1)
                                carried = 0
                            }
                        }
                        onPressed: {
                            preview.dismiss()
                            dismissal = dock.dismissingMenu()
                            dock.pressing = true
                            dock.tipsBlocked = true
                        }
                        onReleased: dock.pressing = false
                        onCanceled: dock.pressing = false
                        Component.onDestruction: if (pressed) dock.pressing = false
                        onClicked: {
                            const ignored = dismissal
                            dismissal = false
                            if (ignored) return
                            if (folded) { if (folder.visible) folder.close(); else dock.openFolder(item, dockEntry); return }
                            if (dock.activate(modelData)) dockEntry.startHop(true)
                        }
                        Keys.onPressed: event => {
                            if (dock.contextKey(event))
                                event.accepted = dock.openEntryMenu(dockEntry.modelData, dockEntry, false, true)
                        }
                        // Opens on press like other docks, so a hand that moves slightly still gets the menu.
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.RightButton
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            onPressed: {
                                dock.tipsBlocked = true
                                // Let the label's popup close before the menu's opens.
                                Qt.callLater(dock.openEntryMenu, dockEntry.modelData, dockEntry)
                            }
                        }
                        Row {
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: -2
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 3
                            readonly property bool current: dockEntry.inFront
                            Repeater {
                                model: Math.min(3, dockEntry.entryGroup.length)
                                Rectangle {
                                    required property int index
                                    readonly property bool leading: index === 0 && !!parent?.current
                                    width: dock.px(leading ? 14 : 4); height: dock.px(leading ? 3 : 4); radius: height / 2
                                    anchors.verticalCenter: parent?.verticalCenter
                                    color: leading ? Qt.lighter(dock.glowTone, 1.15) : "#9cffffff"
                                    Behavior on width { NumberAnimation { duration: dock.island.motionDisabled ? 0 : Look.time(160); easing.type: Easing.OutCubic } }
                                    Halo { tone: dock.glowTone; cornerRadius: 1.25; strength: parent.leading ? 1.5 * dock.glow : 0; spread: 7 }
                                }
                            }
                        }
                    }
                }
                PanelButton {
                    id: overflowButton
                    objectName: "dockOverflowButton"
                    visible: dock.overflowing
                    transform: Translate { x: dock.splitOffset }
                    text: "…"
                    quiet: true
                    background: Plate { button: overflowButton; stain: Look.panes.plum }
                    width: dock.buttonWidth; height: dock.buttonHeight
                    Accessible.name: Qt.uiLanguage === "en" ? qsTr("More dock items") : "Diğer alt bar öğeleri"
                    floatingTip: dock.floatingMenus
                    tipEnabled: !dock.tipsBlocked && !overflow.visible && !projectMenu.visible
                    tipText: Accessible.name + " (" + dock.packed.hidden.length + ")"
                    property bool dismissal: false
                    onHoveredChanged: if (!hovered) dock.tipsBlocked = false
                    onPressed: {
                        dismissal = dock.dismissingMenu()
                        dock.tipsBlocked = true
                    }
                    onClicked: {
                        const ignored = dismissal
                        dismissal = false
                        if (overflow.visible) overflow.close()
                        else if (!ignored) overflow.open()
                    }
                    Keys.onReturnPressed: overflowButton.click()
                    Keys.onEnterPressed: overflowButton.click()
                }
            }
        }
    }

    // A paint-only Refract status layer, behind (not inside) the measured
    // Row. The same ordered positions drive controls and their shared ground.
    Item {
        objectName: "dockRefractStatusGroup"
        visible: dock.refractStatus && dock.statusLaneShown
        x: statusRow.x; y: statusRow.y
        width: statusRow.width; height: statusRow.height
        Repeater {
            model: dock.refractStatus ? DockReadings.statusSpans(dock.presentedReadingOrder, statusRow.readingEntries, statusRow.spacing) : []
            DockSurface {
                required property var modelData
                objectName: "dockRefractStatusSurface"
                x: (dock.customGroups ? dock.groupTargets.status ?? statusCore.x : statusCore.x) + modelData.x
                width: modelData.width
            }
        }
    }

    // Time, date and the music, visible even while windows hide the rail at the top.
    Row {
        id: statusRow
        objectName: "dockStatus"
        visible: dock.showsStatus
        opacity: dock.statusLaneShown ? 1 : 0
        enabled: dock.statusLaneShown
        x: dock.customGroups ? tray.x : dock.readingsFirst ? tray.x + 3 : tray.x + tray.width - implicitWidth - dock.px(11)
        width: dock.customGroups ? tray.width : implicitWidth
        y: tray.y
        height: tray.height
        spacing: dock.px(dock.separateReadings ? 7 : 3)
        // Group the song title with its album button; they share a single slot
        // even when the compact dock hides the title.
        readonly property var readingEntries: [
            limits, updatesReading, eventReading, networkReading, heatReading, loadReading,
            memoryReading, weatherReading, music, downloadsReading, notesReading, sound, batteryReading, desktopReading, screenTimeReading, diskSpaceReading
        ].map(reading => ({
            id: reading === music ? "music" : reading.part,
            x: reading.x,
            width: reading.width + (reading === music && songSlot.visible ? spacing + songSlot.width : 0),
            visible: reading.visible
        }))
        readonly property var readingOffsets: DockReadings.offsets(dock.presentedReadingOrder, readingEntries, spacing)
        Row {
            id: statusCore
            objectName: "dockStatusGroup"
            height: statusRow.height
            spacing: statusRow.spacing
            transform: Translate { x: dock.customGroups ? (dock.groupTargets.status ?? statusCore.x) - statusCore.x : 0 }
            Item { visible: !dock.separateReadings; width: dock.px(5); height: parent.height; Divider { visible: !dock.islandGap; anchors.verticalCenter: parent.verticalCenter } }
            Reading {
                objectName: "dockRecording"
                visible: dock.island.recording === true
                tip: Language.text("Durdur ve kaydet")
                onClicked: dock.island.toggleRecording()
                contentItem: Row {
                    spacing: dock.px(6)
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: dock.px(9); height: width; radius: width / 2; color: "#ff5c5c" }
                    ReadingText { anchors.verticalCenter: parent.verticalCenter; color: "#ffb3b3"; text: dock.island.recordTime }
                }
            }
            Reading {
                objectName: "dockMoment"
                visible: dock.island.canSaveMoment === true && !dock.inPresentation && !dock.hiddenParts.includes("moment")
                tip: Language.text("Son %1 saniyeyi kaydet").arg(dock.island.momentSeconds)
                onClicked: dock.island.saveMoment()
                contentItem: Row {
                    spacing: dock.px(5)
                    Item { anchors.verticalCenter: parent.verticalCenter; width: dock.px(17); height: width; SymbolIcon { anchors.fill: parent; name: "history"; ink: "#ff9f0a" } }
                    ReadingText { anchors.verticalCenter: parent.verticalCenter; text: Language.text("%1 sn").arg(dock.island.momentSeconds) }
                }
            }
            Reading {
                id: keyboardReading
                objectName: "dockKeyboardLayout"
                part: "keyboard"
                visible: dock.showsKeyboard
                tip: (Qt.uiLanguage === "en" ? "Keyboard layout: " : "Klavye düzeni: ") + (dock.keyboardState.name ?? "")
                Accessible.name: tip
                onVisibleChanged: if (!visible) keyboardMenu.close()
                onClicked: {
                    if (keyboardMenu.visible) { keyboardMenu.close(); return }
                    if (!dock.canOpenPopup || !dock.statusLaneShown || dock.keyboardState.busy === true) return
                    keyboardMenu.rows = Array.from(dock.keyboardState.rows ?? [])
                    keyboardMenu.revision = dock.keyboardState.revision ?? ""
                    keyboardMenu.active = dock.keyboardState.active ?? -1
                    const offset = dock.readingPopupOffset(keyboardReading, keyboardMenu.width, keyboardMenu.height, 0)
                    keyboardMenu.popup(keyboardReading, offset.x, offset.y)
                }
                contentItem: ReadingText {
                    objectName: "dockKeyboardCode"
                    text: dock.keyboardState.code ?? ""
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }
            Reading {
                id: limits
                objectName: "dockLimits"
                part: "limits"
                visible: dock.showsLimits
                tip: dock.limitRows.map(row => row.source + ": " + Array.from(row.windows, window => Language.text("%1 %2% kaldı")
                    .replace("%1", dock.island.limitName(window)).replace("%2", 100 - window.used)).join(", ")
                    + (row.left <= 0 ? " (" + dock.island.resetText(Math.max(...Array.from(row.windows).filter(window => window.used >= 100)
                        .map(window => window.resetsAt))) + ")" : "")).join("\n")
                onClicked: dock.island.toggle("tokens", true)
                contentItem: Row {
                    spacing: dock.px(12)
                    Repeater {
                        model: dock.limitRows
                        Row {
                            id: plan
                            objectName: "dockPlan"
                            required property var modelData
                            readonly property var brand: dock.island.providerBrand(modelData.source)
                            readonly property color tone: modelData.left <= 5 ? "#ff8a7a" : modelData.left <= 20 ? "#f2c583" : (Look.light ? Look.ink : "#f5f3f1")
                            anchors.verticalCenter: parent?.verticalCenter
                            spacing: dock.px(6)
                            SymbolIcon { anchors.verticalCenter: parent.verticalCenter; width: dock.px(16); height: width; name: plan.brand.icon; ink: plan.brand.color }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: dock.px(1)
                                ReadingText { color: (Look.light ? Look.quiet : "#a8a5ad"); font { pixelSize: dock.type(10); weight: Font.Normal } text: plan.modelData.source }
                                ReadingText { objectName: "dockPlanLeft"; color: plan.tone; text: Language.text("%1% kaldı").arg(plan.modelData.left) }
                            }
                        }
                    }
                }
            }
            Reading {
                id: updatesReading
                objectName: "dockUpdates"
                part: "updates"
                visible: dock.showsExtra("updates")
                tip: Language.text("%1 güncelleme bekliyor").arg(dock.island.updates?.count ?? 0)
                onClicked: dock.island.toggle("updates", true)
                contentItem: Row {
                    spacing: dock.px(5)
                    Item { anchors.verticalCenter: parent.verticalCenter; width: dock.px(18); height: width; ReadingIcon { anchors.centerIn: parent; spot: "updates"; name: "refresh" } }
                    ReadingText { anchors.verticalCenter: parent.verticalCenter; text: dock.island.updates?.count ?? 0 }
                }
            }
            Reading {
                id: eventReading
                objectName: "dockEvent"
                part: "event"
                visible: dock.showsExtra("event")
                tip: dock.island.nextEvent?.title ?? ""
                onClicked: dock.openDockPage(eventReading, "calendar")
                contentItem: Row {
                    spacing: dock.px(6)
                    Item { anchors.verticalCenter: parent.verticalCenter; width: dock.px(18); height: width; ReadingIcon { anchors.centerIn: parent; spot: "event"; name: "calendar" } }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: dock.px(1)
                        ReadingText { width: Math.min(dock.px(88), implicitWidth); text: dock.island.nextEvent?.title ?? "" }
                        ReadingText { color: (Look.light ? Look.quiet : "#a8a5ad"); font { pixelSize: dock.type(10); weight: Font.Normal } text: dock.island.nextEvent ? dock.island.momentText(dock.island.eventStart(dock.island.nextEvent)) : "" }
                    }
                }
            }
            Reading {
                id: networkReading
                objectName: "dockNetwork"
                part: "network"
                visible: dock.showsExtra("network")
                tip: Language.text("İndirme %1/sn, yükleme %2/sn").arg(dock.rateText(dock.island.metrics?.rxBytesPerSecond ?? 0)).arg(dock.rateText(dock.island.metrics?.txBytesPerSecond ?? 0))
                onClicked: dock.island.showMetrics("dock")
                // Always equally wide, or the whole bar would tremble with every reading.
                contentItem: Item {
                    implicitWidth: dock.px(66)
                    Column {
                        anchors.centerIn: parent
                        width: parent.width
                        spacing: dock.px(1)
                        ReadingText { width: parent.width; text: "↓ " + dock.rateText(dock.island.metrics?.rxBytesPerSecond ?? 0) }
                        ReadingText { width: parent.width; color: (Look.light ? Look.quiet : "#a8a5ad"); font { pixelSize: dock.type(10); weight: Font.Normal } text: "↑ " + dock.rateText(dock.island.metrics?.txBytesPerSecond ?? 0) }
                    }
                }
            }
            Reading {
                id: heatReading
                objectName: "dockHeat"
                part: "heat"
                visible: dock.showsExtra("heat")
                readonly property int cpu: dock.island.metrics?.cpuTemp ?? -1
                readonly property int gpu: dock.island.metrics?.gpuTemp ?? -1
                tip: [cpu >= 0 ? Language.text("İşlemci") + " " + cpu + "°" : "", gpu >= 0 ? Language.text("Ekran kartı") + " " + gpu + "°" : ""].filter(Boolean).join(" · ")
                onClicked: dock.island.toggle("system", true)
                contentItem: Row {
                    spacing: dock.px(8)
                    Repeater {
                        model: [["CPU", dock.island.metrics?.cpuTemp ?? -1], ["GPU", dock.island.metrics?.gpuTemp ?? -1]].filter(row => row[1] >= 0)
                        Column {
                            id: degree
                            required property var modelData
                            anchors.verticalCenter: parent?.verticalCenter
                            spacing: dock.px(1)
                            ReadingText { color: (Look.light ? Look.quiet : "#a8a5ad"); font { pixelSize: dock.type(9); weight: Font.Medium } text: degree.modelData[0] }
                            ReadingText { color: degree.modelData[1] >= 90 ? "#ff8a7a" : degree.modelData[1] >= 80 ? "#f2c583" : (Look.light ? Look.ink : "#f5f3f1"); text: degree.modelData[1] + "°" }
                        }
                    }
                }
            }
            Reading {
                id: loadReading
                objectName: "dockLoad"
                part: "load"
                visible: dock.showsExtra("load")
                tip: Language.text("İşlemci") + " " + (dock.island.metrics?.cpu ?? 0) + "%"
                onClicked: dock.island.toggle("system", true)
                contentItem: Row {
                    spacing: dock.px(5)
                    Item { anchors.verticalCenter: parent.verticalCenter; width: dock.px(18); height: width; ReadingIcon { anchors.centerIn: parent; spot: "load"; name: "cpu" } }
                    ReadingText { anchors.verticalCenter: parent.verticalCenter; width: dock.px(28); text: (dock.island.metrics?.cpu ?? 0) + "%" }
                }
            }
            Reading {
                id: memoryReading
                objectName: "dockMemory"
                spot: "memory"
                visible: dock.showsMemory
                tip: Language.text("Bellek") + " " + dock.island.memoryPercent + "%"
                onClicked: dock.island.showMetrics("dock")
                contentItem: Row {
                    spacing: dock.px(6)
                    Item {
                        anchors.verticalCenter: parent.verticalCenter; width: dock.px(20); height: width
                        ReadingRing {
                            objectName: "smoothMemoryRing"
                            anchors.fill: parent
                            visible: Look.layoutId === "smooth"
                            share: Math.max(0, Math.min(100, dock.island.memoryPercent)) / 100
                            tone: dock.island.memoryPercent > 90 ? "#ff453a" : "#ff9f0a"
                        }
                        readonly property bool useRingGlyph: Look.layoutId === "smooth" && Object.keys(dock.island.iconChoices?.memory ?? {}).length === 0
                        SymbolIcon { anchors.centerIn: parent; width: dock.px(11); height: width; name: "memory"; ink: Look.ink; visible: parent.useRingGlyph }
                        ReadingIcon { anchors.centerIn: parent; width: dock.px(Look.layoutId === "smooth" ? 12 : 17); spot: "memory"; name: "memory"; visible: !parent.useRingGlyph }
                    }
                    ReadingText { anchors.verticalCenter: parent.verticalCenter; text: dock.island.memoryPercent + "%" }
                    Rectangle {
                        visible: Look.layoutId !== "smooth"
                        anchors.verticalCenter: parent.verticalCenter
                        width: dock.px(24); height: dock.px(5); radius: height / 2
                        color: Look.chip
                        Rectangle { width: Math.max(height, parent.width * dock.island.memoryPercent / 100); height: parent.height; radius: height / 2; color: dock.island.memoryPercent > 90 ? "#ff453a" : "#ff9f0a" }
                    }
                }
            }
            Reading {
                id: weatherReading
                objectName: "dockWeather"
                spot: "weather"
                visible: dock.showsWeather
                tip: [dock.weather.city, dock.weather.condition].filter(Boolean).join(" · ")
                onClicked: dock.island.toggle("overview", true)
                contentItem: Row {
                    spacing: dock.px(7)
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        width: dock.px(20); height: width
                        readonly property bool own: Object.keys(dock.island.iconChoices?.weather ?? {}).length > 0 || dock.island.dockIconStyle === "line"
                        WeatherArt { anchors.fill: parent; visible: !parent.own; condition: dock.weather.condition ?? ""; night: dock.island.clock.getHours() < 7 || dock.island.clock.getHours() >= 20 }
                        ReadingIcon { anchors.centerIn: parent; visible: parent.own; spot: "weather"; name: "weather"; ink: "#ffd39a" }
                    }
                    ReadingText { anchors.verticalCenter: parent.verticalCenter; font.pixelSize: dock.type(14); text: Math.round(dock.weather.temperature ?? 0) + "°" }
                    ReadingText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(dock.px(62), implicitWidth)
                        color: (Look.light ? Look.quiet : "#a8a5ad")
                        font.pixelSize: dock.type(10)
                        text: dock.weather.city ?? ""
                    }
                }
            }
            Button {
                id: music
                objectName: "dockMusic"
                transform: Translate {
                    x: statusRow.readingOffsets.music ?? 0
                    Behavior on x { enabled: dock.readingDrag !== "" && !dock.island.motionDisabled; NumberAnimation { duration: Look.time(120); easing.type: Easing.OutCubic } }
                }
                Keys.onPressed: event => dock.readingKey("music", music, event)
                Accessible.description: Language.text("Shift ile sürükle veya Shift ve ok tuşlarıyla sırala")
                ReadingReorder { part: "music" }
                readonly property var media: dock.island.session?.media ?? ({})
                visible: !dock.inPresentation && !dock.hiddenParts.includes("music") && media.available === true && !!media.title
                enabled: media.playing ? media.pausable === true : media.playable === true
                anchors.verticalCenter: parent.verticalCenter
                width: dock.px(Look.layoutId === "smooth" ? 40 : 32); height: dock.px(32)
                padding: 0
                hoverEnabled: true
                focusPolicy: Qt.TabFocus
                background: Item {
                    Loader {
                        active: dock.separateReadings && music.visible
                        anchors.verticalCenter: parent.verticalCenter
                        // The reference's media pair is one pill, with exactly
                        // one inter-pill gap rather than overlapping readings.
                        x: Look.layoutId === "smooth" ? 0 : -dock.px(5)
                        width: Look.layoutId === "smooth" ? music.width + (songSlot.visible ? statusRow.spacing + songSlot.width : 0)
                            : music.width + dock.px(10) + (songSlot.visible ? songSlot.width : 0)
                        sourceComponent: DockSurface {}
                    }
                }
                Accessible.name: (media.playing ? Language.text("Duraklat") : Language.text("Oynat")) + " · " + (media.title ?? "")
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: dock.island.session.mediaCommand("PlayPause")
                MouseArea { anchors.fill: parent; z: 2; acceptedButtons: Qt.RightButton; onPressed: { dock.tipsBlocked = true; Qt.callLater(dock.openReadingMenu, music, "music", "") } }
                contentItem: Item {
                    Image {
                        id: musicCover
                        anchors.fill: parent
                        source: dock.island.cover?.image?.toString() || (music.media.artwork ?? "")
                        sourceSize: Qt.size(96, 96)
                        fillMode: Image.PreserveAspectFit
                        visible: status === Image.Ready
                    }
                    CoverStandIn { anchors.fill: parent; visible: !musicCover.visible; media: music.media }
                    Rectangle {
                        anchors.fill: parent
                        radius: dock.px(6)
                        color: "#a6000000"
                        opacity: music.hovered || music.activeFocus || !music.media.playing ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Look.time(130) } }
                        SymbolIcon { anchors.centerIn: parent; width: dock.px(14); height: dock.px(14); name: music.media.playing ? "pause" : "play"; ink: "#f5f3f1" }
                    }
                }
                PanelToolTip {
                    parent: music
                    floating: dock.floatingMenus
                    text: [music.media.title, music.media.artist].filter(Boolean).join(" · ")
                    visible: music.hovered && !music.down && !dock.tipsBlocked && !readingPopover.visible && dock.readingDrag === ""
                }
            }
            Button {
                id: songSlot
                objectName: "dockSong"
                padding: 0
                hoverEnabled: true
                focusPolicy: Qt.TabFocus
                Accessible.name: Language.text("Müzik") + " · " + (music.media.title ?? "")
                background: Plate { button: songSlot; stain: Look.panes.rose; radius: dock.px(8) }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                onClicked: dock.openDockPage(songSlot, "activity")
                transform: Translate {
                    x: statusRow.readingOffsets.music ?? 0
                    Behavior on x { enabled: dock.readingDrag !== "" && !dock.island.motionDisabled; NumberAnimation { duration: Look.time(120); easing.type: Easing.OutCubic } }
                }
                // Not taken from the text inside: that one is never visible while this is hidden.
                visible: dock.showsSong && music.visible
                anchors.verticalCenter: parent.verticalCenter
                width: dock.px(Look.refractLayout ? 176 : 118); height: dock.px(30)
                RowLayout {
                    visible: Look.refractLayout
                    anchors.fill: parent
                    anchors.leftMargin: dock.px(5)
                    anchors.rightMargin: dock.px(5)
                    spacing: dock.px(4)
                    ReadingText { Layout.fillWidth: true; Layout.minimumWidth: 0; text: music.media.title ?? "" }
                    ReadingText { Layout.fillWidth: true; Layout.minimumWidth: 0; color: Look.light ? Look.quiet : "#a8a5ad"; font.weight: Font.Normal; text: music.media.artist || dock.island.mediaSource }
                    SymbolIcon { Layout.preferredWidth: dock.px(14); Layout.preferredHeight: dock.px(14); name: music.media.playing ? "music" : "pause"; ink: dock.accent }
                }
                Column {
                    visible: !Look.refractLayout
                    id: songText
                    objectName: "dockSong"
                    anchors.verticalCenter: parent.verticalCenter
                    x: dock.px(6)
                    spacing: dock.px(1)
                    ReadingText { width: dock.px(108); text: music.media.title ?? "" }
                    ReadingText { width: dock.px(108); color: (Look.light ? Look.quiet : "#a8a5ad"); font { pixelSize: dock.type(10); weight: Font.Normal } text: music.media.artist || dock.island.mediaSource }
                }
            }
            Reading {
                id: downloadsReading
                objectName: "dockDownloads"
                spot: "downloads"
                visible: !dock.hiddenParts.includes("downloads") && !dock.inPresentation && !!dock.island.downloads
                tip: Language.text("İndirilenler")
                onClicked: dock.openDockPage(downloadsReading, "downloads")
                contentItem: Item {
                    implicitWidth: dock.px(20)
                    ReadingIcon { anchors.centerIn: parent; spot: "downloads"; name: "download" }
                }
            }
            Reading {
                id: notesReading
                objectName: "dockNotes"
                spot: "notes"
                visible: !dock.hiddenParts.includes("notes") && !dock.inPresentation && !!dock.island.notes
                tip: Language.text("Notlar")
                onClicked: dock.openDockPage(notesReading, "notes")
                contentItem: Item {
                    implicitWidth: dock.px(20)
                    ReadingIcon { anchors.centerIn: parent; spot: "notes"; name: "note" }
                }
            }
            Reading {
                id: sound
                objectName: "dockSound"
                spot: "sound"
                readonly property var session: dock.island.session
                visible: dock.showsSystem && !dock.hiddenParts.includes("sound") && session.audioReady === true
                tip: Language.text("Ses") + " " + (session.muted ? Language.text("Kapalı").toLowerCase() : session.volume + "%")
                onClicked: dock.openDockPage(sound, (Look.layoutId === "smooth" || Look.refractLayout) ? "controls" : "mixer")
                WheelHandler {
                    enabled: sound.session.audioReady === true
                    onWheel: event => sound.session.setVolume(Math.max(0, Math.min(100, sound.session.volume + (event.angleDelta.y > 0 ? 4 : -4))))
                }
                contentItem: Item {
                    implicitWidth: dock.px(20)
                    ReadingIcon {
                        anchors.centerIn: parent
                        spot: "sound"
                        name: sound.session.muted ? "muted" : "volume"
                        alert: sound.session.muted ? "#ff453a" : "transparent"
                    }
                }
            }
            Reading {
                id: batteryReading
                objectName: "dockBattery"
                spot: "battery"
                visible: dock.showsSystem && !dock.hiddenParts.includes("battery") && dock.island.batteryPercent >= 0
                tip: Language.text("Pil") + " " + dock.island.batteryPercent + "%"
                onClicked: dock.openDockPage(batteryReading, "battery")
                contentItem: Row {
                    spacing: dock.px(5)
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        width: dock.px(20); height: width
                        ReadingIcon {
                            anchors.centerIn: parent
                            spot: "battery"
                            name: dock.island.charging ? "charging" : "battery"
                            ink: dock.island.charging ? "#a5edc5" : (Look.light ? Look.ink : "#e9e7ec")
                            alert: !dock.island.charging && dock.island.batteryPercent <= 20 ? "#ff453a" : "transparent"
                        }
                    }
                    ReadingText { anchors.verticalCenter: parent.verticalCenter; text: dock.island.batteryPercent + "%" }
                }
            }
            Reading {
                id: desktopReading
                objectName: "dockShowDesktop"
                part: "desktop"
                visible: dock.showsExtra("desktop")
                enabled: prizmaLayouts.showDesktopPending !== true
                opacity: enabled ? 1 : 0.45
                tip: Language.text("Masaüstünü göster / geri getir")
                onClicked: dock.toggleDesktopView()
                contentItem: Item {
                    implicitWidth: dock.px(20)
                    SymbolIcon { anchors.centerIn: parent; width: dock.px(18); height: width; name: "windows"; ink: Look.ink }
                }
            }
            Reading {
                id: screenTimeReading
                objectName: "dockScreenTime"
                part: "screenTime"
                visible: dock.showsExtra("screenTime")
                tip: Language.text("Bugünkü etkin ekran süresi") + (dock.screenTime !== null ? " · " + dock.island.durationText(dock.screenTime) : "")
                onClicked: if (!dock.inPresentation && dock.screenTime !== null) dock.island.toggle("day", true)
                contentItem: Row {
                    spacing: dock.px(5)
                    SymbolIcon { anchors.verticalCenter: parent.verticalCenter; width: dock.px(16); height: width; name: "timer"; ink: Look.ink }
                    ReadingText {
                        objectName: "dockScreenTimeValue"
                        anchors.verticalCenter: parent.verticalCenter
                        text: dock.screenTime !== null ? dock.island.durationText(dock.screenTime) : ""
                    }
                }
            }
            Reading {
                id: diskSpaceReading
                objectName: "dockDiskSpace"
                part: "diskSpace"
                visible: dock.showsExtra("diskSpace")
                readonly property var volume: visible && !dock.inPresentation ? dock.island.homeVolume : null
                readonly property string freeLabel: volume ? Language.locale().formattedDataSize(volume.free, 1) : ""
                readonly property bool low: volume !== null && volume.free / volume.total < 0.05
                tip: volume ? Language.text("Ev dizininin bulunduğu disk") + " · " + Language.text("Diskte %1 kullanılabilir").arg(freeLabel)
                    + " / " + Language.locale().formattedDataSize(volume.total, 1) : ""
                onClicked: if (volume && !dock.inPresentation) {
                    // The read-only system page, not DiskPane (which inventories files on open).
                    dock.island.systemPart = "disk"
                    dock.island.toggle("system", true)
                }
                contentItem: Row {
                    spacing: dock.px(5)
                    SymbolIcon { anchors.verticalCenter: parent.verticalCenter; width: dock.px(16); height: width; name: "folder"; ink: Look.ink }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: dock.px(1)
                        ReadingText { color: Look.light ? Look.quiet : "#a8a5ad"; font.pixelSize: dock.type(10); text: Language.text("Disk alanı") }
                        ReadingText { objectName: "dockDiskFreeValue"; text: diskSpaceReading.freeLabel; color: diskSpaceReading.low ? "#ff8a7a" : Look.ink }
                    }
                }
            }
        }
        Row {
            id: trayStrip
            objectName: "dockTrayStrip"
            transform: Translate { x: dock.customGroups ? (dock.groupTargets.tray ?? trayStrip.x) - trayStrip.x : 0 }
            visible: dock.wantsTray
            height: parent.height
            spacing: parent.spacing
            Repeater {
                model: dock.trayShown
                Reading {
                    required property var modelData
                    required property int index
                    objectName: "dockTrayPin-" + index
                    tip: modelData.name
                    onClicked: dock.activateTray(modelData.id)
                    contentItem: Item {
                        implicitWidth: dock.px(20)
                        Image {
                            anchors.centerIn: parent
                            width: dock.px(20); height: width
                            source: DockTray.icon(modelData)
                            fillMode: Image.PreserveAspectFit
                        }
                    }
                }
            }
            Reading {
                id: trayOverflowButton
                objectName: "dockTrayOverflow"
                tip: Language.text("Bildirim alanı") + " (" + (dock.trayItems.length - dock.trayShown.length) + ")"
                onClicked: trayPopup.visible ? trayPopup.close() : trayPopup.open()
                contentItem: Row {
                    spacing: dock.px(3)
                    SymbolIcon { anchors.verticalCenter: parent.verticalCenter; width: dock.px(16); height: width; name: "apps"; ink: Look.ink }
                    ReadingText { anchors.verticalCenter: parent.verticalCenter; text: Math.max(0, dock.trayItems.length - dock.trayShown.length) }
                }
            }
        }
        Row {
            id: clockBlock
            objectName: "dockClockGroup"
            height: statusRow.height
            spacing: statusRow.spacing
            transform: Translate { x: dock.customGroups ? (dock.groupTargets.clock ?? clockBlock.x) - clockBlock.x : 0 }
            Item {
                id: clockGap
                visible: !dock.customGroups && !dock.separateReadings && dock.islandGap > 0 && clockButton.visible && (music.visible || sound.visible || limits.visible)
                width: dock.islandGap + dock.px(16)
                height: parent.height
            }
            Reading {
                id: clockButton
                objectName: "dockClock"
                part: "clock"
                visible: !dock.hiddenParts.includes("clock")
                Accessible.name: timeText.text + ", " + dateText.text
                readonly property bool inlineDate: (Look.layoutId === "smooth" || Look.cloneLayout) && Look.get("dockDate")
                onClicked: dock.openDockPage(clockButton, (Look.refractLayout || Look.layoutId === "smooth") ? "dashboard" : "calendar")
                contentItem: Item {
                    implicitWidth: clockButton.inlineDate ? timeText.implicitWidth + dateText.implicitWidth + dock.px(7)
                        : Math.max(timeText.implicitWidth, dateText.visible ? dateText.implicitWidth : 0)
                    Item {
                        anchors.centerIn: parent
                        width: parent.implicitWidth
                        height: clockButton.inlineDate || !dateText.visible ? Math.max(timeText.height, dateText.visible ? dateText.height : 0)
                            : timeText.height + dock.px(1) + dateText.height
                        Text {
                            id: timeText
                            anchors.right: parent.right
                            y: clockButton.inlineDate ? (parent.height - height) / 2 : 0
                            text: dock.island.timeText()
                            color: (Look.light ? Look.ink : "#f5f3f1")
                            font { family: Look.family; pixelSize: dock.type(13); weight: Font.DemiBold; features: ({ "tnum": 1 }) }
                        }
                        Text {
                            id: dateText
                            visible: Look.get("dockDate")
                            x: clockButton.inlineDate ? 0 : parent.width - width
                            y: clockButton.inlineDate ? (parent.height - height) / 2 : timeText.height + dock.px(1)
                            text: Language.locale().toString(dock.island.clock, Look.cloneLayout ? "d ddd" : "d MMM ddd")
                            color: (Look.light ? Look.quiet : "#a8a5ad")
                            font { family: Look.family; pixelSize: dock.type(Look.cloneLayout ? 12 : clockButton.inlineDate ? 11 : 10) }
                        }
                    }
                }
            }
        }
    }

    // Keep one native popup rather than moving the island or duplicating its
    // providers. The window is sized once per reading family: switching its
    // tabs cannot move the native Wayland anchor under the pointer.
    Popup {
        id: readingPopover
        objectName: "dockReadingPopover"
        property Item anchorItem: null
        property string page: ""
        property string group: ""
        property bool closing: false
        property bool redacted: false
        property Item pendingAnchor: null
        property string pendingPage: ""
        property Item lastAnchor: null
        property double closedAt: 0
        // A deferred native popup handoff must not outlive its layout or
        // another explicit open/abandon operation.
        property int routeGeneration: 0
        function abandon() {
            routeGeneration++
            pendingAnchor = null
            pendingPage = ""
            redacted = true
            close()
        }
        readonly property var labels: ({
            dashboard: [Language.text("Bugün"), "grid"],
            activity: [Language.text("Müzik"), "music"],
            calendar: [Language.text("Takvim"), "calendar"],
            focus: [Language.text("Odak"), "timer"],
            mixer: [Language.text("Ses"), "volume"],
            controls: [Language.text("Hızlı ayarlar"), "sliders"],
            battery: [Language.text("Pil"), "battery"],
            notes: [Language.text("Notlar"), "note"],
            downloads: [Language.text("İndirilenler"), "download"]
        })
        readonly property var tabs: (["refractTime", "smoothTime"].includes(group) ? ["dashboard", "calendar", "focus"]
            : group === "time" ? ["calendar", "focus"]
            : group === "system" ? ["mixer", "controls", "battery"] : [page])
            .filter(name => permitted(name))
        function permitted(name) {
            return Object.prototype.hasOwnProperty.call(labels, name)
                && (!dock.inPresentation || dock.island.allowedInPresentation(name))
                && (name !== "dashboard" || (Look.refractLayout || Look.layoutId === "smooth") && !dock.island.safeMode)
                && (!(Look.layoutId === "smooth" && ["dashboard", "calendar", "focus"].includes(name))
                    || !dock.island.safeMode && dock.island.tools?.clipboardPrivate !== true && dock.island.tools?.presentationMode !== true)
                && (name !== "activity" || dock.island.session.media?.available === true)
                && (name !== "mixer" || dock.island.session.audioReady === true)
                && (name !== "battery" || dock.island.batteryPercent >= 0)
                && (name !== "notes" || !!dock.island.notes)
                && (name !== "downloads" || !!dock.island.downloads)
        }
        function groupFor(name) {
            return (Look.layoutId === "smooth" && ["dashboard", "calendar", "focus"].includes(name)) ? "smoothTime"
                : (Look.refractLayout && ["dashboard", "calendar", "focus"].includes(name)) ? "refractTime"
                : ["calendar", "focus"].includes(name) ? "time"
                : ["mixer", "battery", "controls"].includes(name) ? "system" : name
        }
        function selectPage(name) {
            if (name === "calendar" && !dock.island.dashboardDay) {
                dock.island.calendarMonth = dock.island.clock.getMonth()
                dock.island.calendarYear = dock.island.clock.getFullYear()
            }
            page = name
        }
        function navigate(name, centered) {
            if (name === page) return
            if (permitted(name)) {
                const reshape = Look.refractLayout && (page === "calendar" || name === "calendar"
                    || group !== groupFor(name))
                group = groupFor(name)
                selectPage(name)
                if (reshape) sizeForGroup()
                return
            }
            close()
            dock.island.toggle(name, centered)
        }
        readonly property bool permittedPage: permitted(page)
        // The Refract dashboard aligns its right edge to the real clock
        // trigger, then uses the same per-screen clamp as the other popovers.
        property bool refractGeometry: false
        property bool smoothSystemGeometry: false
        property bool smoothHomeGeometry: false
        readonly property point anchorOffset: anchorItem ? dock.readingPopupOffset(anchorItem, width, height,
            refractGeometry ? anchorItem.width - width : (anchorItem.width - width) / 2) : Qt.point(0, 0)
        parent: anchorItem ?? launcherButton
        x: anchorOffset.x
        y: anchorOffset.y
        Component.onCompleted: if (dock.floatingMenus) popupType = Popup.Window
        // Snapshot sizing for this open. Changes to focus options or
        // display capabilities scroll the body rather than moving its window.
        function sizeForGroup() {
            const sizes = dock.island.paneSizes
            refractGeometry = Look.refractLayout && (group === "refractTime" || group === "system")
            smoothSystemGeometry = group === "system" && Look.layoutId === "smooth" && dock.island.controlsSmoothLayout
            smoothHomeGeometry = group === "smoothTime"
            const wideCalendar = group === "refractTime" && page === "calendar"
            const targetWidth = smoothHomeGeometry ? 431 : smoothSystemGeometry ? 360 : wideCalendar ? 610 : group === "system" ? (Look.refractLayout ? 354 : Math.max(388, sizes.controls[0]))
                : group === "refractTime" ? 366 : group === "time" ? Math.max(400, sizes.calendar[0]) : (sizes[group]?.[0] ?? 400)
            const targetHeight = smoothHomeGeometry ? 739 : smoothSystemGeometry ? 402 : wideCalendar ? 400 : group === "system" ? (Look.refractLayout ? sizes.controls[1] : Math.min(420, Math.max(340, sizes.controls[1])))
                : group === "refractTime" ? 560 : group === "time" ? Math.max(350, sizes.calendar[1]) : group === "activity" ? 188 : (sizes[group]?.[1] ?? 420)
            width = Math.max(1, Math.min(dock.screen.width - 16, targetWidth + 24))
            height = Math.max(1, Math.min(dock.screen.height - dock.trayHeight - dock.topInset - dock.bottomGap - 32, targetHeight + 56))
        }
        padding: 12
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onAboutToShow: { closing = false; redacted = false }
        onAboutToHide: closing = true
        onClosed: {
            closedAt = Date.now()
            lastAnchor = anchorItem
            dock.menuClosedAt = closedAt
            dock.tipsBlocked = false
            const nextAnchor = pendingAnchor
            const nextPage = pendingPage
            pendingAnchor = null
            pendingPage = ""
            if (nextAnchor && nextPage) dock.openDockPageLater(nextAnchor, nextPage)
        }
        onPermittedPageChanged: if (!permittedPage && visible) abandon()
        Connections {
            target: readingPopover.anchorItem
            function onVisibleChanged() { if (!readingPopover.anchorItem?.visible) readingPopover.abandon() }
            function onEnabledChanged() { if (!readingPopover.anchorItem?.enabled) readingPopover.abandon() }
        }
        Connections {
            target: dock.island
            // A command from another surface can still open the notch.
            function onModeChanged() { if (dock.island.mode !== "") readingPopover.abandon() }
        }
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: dock.island.motionDisabled ? 0 : Look.time(180); easing.type: Easing.OutCubic }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; to: 0; duration: dock.island.motionDisabled ? 0 : Look.time(120); easing.type: Easing.InCubic }
        }
        background: Rectangle {
            color: Look.ground
            radius: Look.outer(18)
            border.color: Look.hairline
            // Qt's Wayland popup hook consumes surface-local coordinates.
            function popupPlace() { return readingPopover.anchorItem?.mapToItem(null, readingPopover.anchorOffset.x, readingPopover.anchorOffset.y) }
        }
        contentItem: ColumnLayout {
            id: readingBody
            spacing: Look.gap
            enabled: !readingPopover.closing
            // SectionHeading can dismiss the nearest enclosing surface rather
            // than hard-coding the island's mode. This is not separate app state.
            function closeDockPane() { readingPopover.close() }
            RowLayout {
                Layout.fillWidth: true
                spacing: Look.gap
                SymbolIcon {
                    visible: readingPopover.tabs.length === 1
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                    name: readingPopover.labels[readingPopover.page]?.[1] ?? ""
                    ink: dock.accent
                }
                Text {
                    visible: readingPopover.tabs.length === 1
                    Layout.fillWidth: true
                    text: readingPopover.labels[readingPopover.page]?.[0] ?? ""
                    color: Look.ink
                    font { family: Look.family; pixelSize: Look.headingSize; weight: Font.DemiBold }
                    elide: Text.ElideRight
                }
                Repeater {
                    model: readingPopover.tabs.length > 1 ? readingPopover.tabs : []
                    PanelButton {
                        required property string modelData
                        objectName: "dockReadingTab-" + modelData
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredHeight: 30
                        text: readingPopover.labels[modelData][0]
                        symbol: readingPopover.labels[modelData][1]
                        selected: readingPopover.page === modelData
                        accent: dock.accent
                        onClicked: readingPopover.navigate(modelData, true)
                    }
                }
                PanelButton {
                    objectName: "dockReadingClose"
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    text: Language.text("Kapat")
                    symbol: "close"; iconOnly: true
                    onClicked: readingPopover.close()
                }
            }
            ScrollView {
                id: readingScroll
                objectName: "dockReadingScroll"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: availableWidth
                contentHeight: readingLoader.height
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                Loader {
                    id: readingLoader
                    width: readingScroll.availableWidth
                    height: Math.max(readingScroll.availableHeight,
                        readingPopover.page === "dashboard" ? Math.max(490, item?.implicitHeight ?? 0) : readingPopover.page === "activity" ? 168
                            : Look.refractLayout && readingPopover.page === "controls" ? Math.max(item?.implicitHeight ?? 0, (dock.island.paneSizes.controls?.[1] ?? 0) - 15)
                            : (dock.island.paneSizes[readingPopover.page]?.[1] ?? 0) - 15)
                    // Normal dismissal fades the actual content; policy
                    // changes immediately remove it and revoke interactive views.
                    active: readingPopover.visible && !readingPopover.redacted && readingPopover.permittedPage
                    sourceComponent: {
                        switch (readingPopover.page) {
                        case "dashboard": return dockDashboard
                        case "activity": return dockPlayer
                        case "calendar": return dockCalendar
                        case "focus": return dockFocus
                        case "mixer": return dockMixer
                        case "battery": return dockBattery
                        case "controls": return dockControls
                        case "notes": return dockNotes
                        case "downloads": return dockDownloads
                        default: return null
                        }
                    }
                    onLoaded: readingScroll.contentItem.contentY = 0
                }
            }
        }
        Component {
            id: dockDashboard
            DashboardPane {
                panel: dock.island
                dockHosted: true
                navigate: (name, centered) => readingPopover.navigate(name, centered)
            }
        }
        Component { id: dockPlayer; ActivityPane { panel: dock.island; compactPlayer: true } }
        Component { id: dockCalendar; CalendarPane { panel: dock.island } }
        Component { id: dockFocus; FocusPane { panel: dock.island } }
        Component { id: dockMixer; MixerPane { panel: dock.island } }
        Component { id: dockBattery; BatteryPane { panel: dock.island } }
        Component {
            id: dockControls
            ControlsPane {
                panel: dock.island
                navigate: (name, centered) => readingPopover.navigate(name, centered)
                dismiss: () => readingPopover.close()
                dockHosted: true
            }
        }
        Component { id: dockNotes; NotesPane { panel: dock.island } }
        Component { id: dockDownloads; DownloadsPane { panel: dock.island; dismiss: () => readingPopover.close() } }
    }

    Popup {
        id: trayPopup
        objectName: "dockTrayPopup"
        parent: trayOverflowButton
        Component.onCompleted: if (dock.floatingMenus) trayPopup.popupType = Popup.Window
        x: parent.width - width
        y: dock.popupY(parent, height, 8)
        width: Math.min(286, dock.availableWidth)
        height: Math.min(360, Math.max(170, 104 + Math.max(1, dock.trayItems.length) * 42 + (dock.trayPins.length ? 36 : 0)))
        padding: 8
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        readonly property var filtered: dock.wantsTray ? DockTray.search(dock.trayItems, traySearch.text) : []
        property string selectedId: ""
        property bool keyboardDismissal: false
        // Never carry a positional selection into a replaced/reordered model.
        onFilteredChanged: selectedId = ""
        function step(direction) {
            if (!filtered.length) { selectedId = ""; return }
            const index = filtered.findIndex(row => row.id === selectedId)
            const next = index < 0 ? (direction > 0 ? 0 : filtered.length - 1)
                : (index + direction + filtered.length) % filtered.length
            const row = filtered[next]
            selectedId = DockTray.current(filtered, row.id) ? row.id : ""
            if (selectedId) trayList.positionViewAtIndex(next, ListView.Contain)
        }
        function activate(id) {
            if (visible && DockTray.current(filtered, id) && dock.activateTray(id)) close()
        }
        onAboutToShow: { traySearch.clear(); selectedId = ""; keyboardDismissal = false; dock.traySource?.refresh() }
        onOpened: { trayList.positionViewAtBeginning(); traySearch.forceActiveFocus() }
        onClosed: {
            selectedId = ""; traySearch.clear(); dock.menuClosedAt = Date.now()
            if (keyboardDismissal && dock.wantsTray) dock.restoreFocus(trayOverflowButton, true)
        }
        background: Rectangle { color: Look.ground; radius: Look.outer(11); border.color: "#40ffffff" }
        contentItem: ColumnLayout {
            spacing: 4
            RowLayout {
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: Language.text("Bildirim alanı"); color: Look.ink; font.pixelSize: Look.bodySize; font.bold: true }
                Text { color: Look.quiet; text: trayPopup.filtered.length + " / " + dock.trayItems.length; font.pixelSize: Look.captionSize }
            }
            PanelTextField {
                id: traySearch
                objectName: "dockTraySearch"
                Layout.fillWidth: true
                placeholderText: Language.text("Arka plan uygulamalarını ara")
                Accessible.name: placeholderText
                maximumLength: 120
                Keys.priority: Keys.BeforeItem
                Keys.onDownPressed: event => { trayPopup.step(1); event.accepted = true }
                Keys.onUpPressed: event => { trayPopup.step(-1); event.accepted = true }
                Keys.onReturnPressed: event => { trayPopup.activate(trayPopup.selectedId); event.accepted = true }
                Keys.onEnterPressed: event => { trayPopup.activate(trayPopup.selectedId); event.accepted = true }
                Keys.onEscapePressed: event => { trayPopup.keyboardDismissal = true; trayPopup.close(); event.accepted = true }
            }
            ListView {
                id: trayList
                objectName: "dockTrayList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: trayPopup.filtered
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Text {
                    anchors.centerIn: parent
                    visible: trayList.count === 0
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: Language.text(dock.trayItems.length === 0 ? "Arka plan uygulaması yok" : "Eşleşen uygulama yok")
                    color: Look.quiet; font.pixelSize: Look.captionSize
                }
                delegate: Row {
                    id: trayLine
                    required property var modelData
                    required property int index
                    readonly property bool canPin: DockTray.pinnable(dock.trayItems, modelData)
                    readonly property string pinState: canPin ? DockTray.visibility(modelData, dock.trayPins, dock.trayShown) : "unknown"
                    width: trayList.width - 8; height: 40
                    spacing: 3
                    PanelButton {
                        objectName: "dockTrayActivate-" + trayLine.index
                        width: parent.width - 39; height: parent.height
                        text: trayLine.modelData.name
                        selected: trayPopup.selectedId === trayLine.modelData.id
                        Accessible.description: trayLine.pinState === "visible" ? Language.text("Alt barda sabit")
                            : trayLine.pinState === "overflow" ? Language.text("Sabit · taşma alanında") : ""
                        soft: true
                        contentItem: Row {
                            spacing: 7
                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 19; height: width
                                source: DockTray.icon(trayLine.modelData)
                                fillMode: Image.PreserveAspectFit
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 30
                                spacing: 1
                                Text {
                                    width: parent.width
                                    text: trayLine.modelData.name
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    color: Look.ink
                                    font { family: Look.family; pixelSize: Look.bodySize }
                                }
                                Text {
                                    objectName: "dockTrayPinState-" + trayLine.index
                                    visible: trayLine.pinState !== "unpinned" && trayLine.pinState !== "unknown"
                                    width: parent.width
                                    text: Language.text(trayLine.pinState === "visible" ? "Alt barda sabit" : "Sabit · taşma alanında")
                                    elide: Text.ElideRight
                                    color: Look.quiet
                                    font { family: Look.family; pixelSize: Look.captionSize }
                                }
                            }
                        }
                        onClicked: trayPopup.activate(trayLine.modelData.id)
                    }
                    PanelButton {
                        objectName: "dockTrayPinToggle-" + trayLine.index
                        width: 36; height: parent.height
                        iconOnly: true; iconSize: 16; symbol: "pin"
                        selected: dock.trayPins.includes(trayLine.modelData.pinKey)
                        enabled: trayLine.canPin
                        text: Language.text(selected ? "Bildirim alanı sabitini kaldır" : "Bildirim alanından sabitle")
                        onClicked: dock.setTrayPin(trayLine.modelData)
                    }
                }
            }
            PanelButton {
                objectName: "dockTrayResetPins"
                visible: dock.trayPins.length > 0
                Layout.fillWidth: true; Layout.preferredHeight: 30
                text: Language.text("Bildirim alanı sabitlerini temizle")
                onClicked: dock.island.customize("dockTrayPins", "")
            }
        }
    }

    // Workspace, Refract and Smooth Start use the same launcher and sources as the
    // notch, but the native popup is owned by the triggering dock on this output.
    Popup {
        id: workspaceStart
        objectName: "dockWorkspaceStart"
        readonly property bool permitted: (Look.workspaceLayout === true || Look.layoutId === "smooth" || Look.refractLayout) && dock.floatingMenus
            && dock.canOpenPopup && !dock.inPresentation && !dock.island.safeMode
            && dock.island.tools?.clipboardPrivate !== true && dock.island.tools?.presentationMode !== true
        property bool mounted: false
        property bool pending: false
        property string openingLayout: ""
        readonly property point anchorOffset: dock.readingPopupOffset(launcherButton, width, height, openingLayout === "workspace" ? -dock.px(26) : 0)
        parent: launcherButton
        x: anchorOffset.x
        y: anchorOffset.y
        width: Math.max(1, Math.min(dock.screen.width - 16, openingLayout === "refract" ? 580 * Look.get("pageSize") / 100 : openingLayout === "smooth" ? 638 * Look.get("pageSize") / 100 : 726 * Look.get("pageSize") / 115))
        height: Math.max(1, Math.min(dock.screen.height - dock.trayHeight - dock.topInset - dock.bottomGap - 32, openingLayout === "refract" ? 335 * Look.get("pageSize") / 100 : openingLayout === "smooth" ? 605 * Look.get("pageSize") / 100 : 538 * Look.get("pageSize") / 115))
        padding: openingLayout === "workspace" ? 0 : Look.inset
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        Component.onCompleted: if (dock.floatingMenus) popupType = Popup.Window
        function begin() {
            if (!permitted || !launcherButton.visible || !launcherButton.enabled) return
            // Avoid concurrent searches on the shared file and voice providers.
            // Exactly one popup may use the shared search providers across
            // multiple dock outputs. Revoke the old owner before acquiring.
            const previous = dock.island.workspaceDockLauncher
            if (previous && previous !== workspaceStart) previous.abandon()
            dock.island.workspaceDockLauncher = workspaceStart
            workspaceStart.openingLayout = Look.layoutId
            workspaceStart.pending = true
            dock.island.mode = ""
            dock.island.statusText = ""
            if (!dock.island.notchLauncherMounted) Qt.callLater(workspaceStart.finishOpen)
        }
        function finishOpen() {
            if (!workspaceStart.pending || dock.island.workspaceDockLauncher !== workspaceStart
                || !permitted || workspaceStart.openingLayout !== Look.layoutId || dock.island.mode !== "" || dock.island.notchLauncherMounted
                || !launcherButton.visible || !launcherButton.enabled) return
            workspaceStart.pending = false
            dock.tipsBlocked = true
            workspaceStart.mounted = true
            workspaceStart.open()
        }
        function abandon() {
            workspaceStart.pending = false
            workspaceStart.mounted = false
            if (dock.island.workspaceDockLauncher === workspaceStart) dock.island.workspaceDockLauncher = null
            workspaceStart.close()
        }
        onOpened: workspaceLoader.item?.focusSearch()
        onAboutToHide: {
            workspaceStart.mounted = false
            if (dock.island.workspaceDockLauncher === workspaceStart) dock.island.workspaceDockLauncher = null
        }
        Component.onDestruction: if (dock.island.workspaceDockLauncher === workspaceStart) dock.island.workspaceDockLauncher = null
        onClosed: {
            dock.menuClosedAt = Date.now()
            dock.tipsBlocked = false
        }
        onPermittedChanged: if (!permitted && (visible || workspaceStart.pending)) abandon()
        Connections {
            target: dock.island
            function onModeChanged() { if (dock.island.mode !== "" && (workspaceStart.visible || workspaceStart.pending)) workspaceStart.abandon() }
            function onNotchLauncherMountedChanged() {
                if (workspaceStart.pending && !dock.island.notchLauncherMounted) Qt.callLater(workspaceStart.finishOpen)
            }
        }
        Connections {
            target: Look
            function onLayoutIdChanged() {
                if (workspaceStart.openingLayout !== Look.layoutId && (workspaceStart.visible || workspaceStart.pending)) workspaceStart.abandon()
            }
        }
        Connections {
            target: launcherButton
            function onVisibleChanged() { if (!launcherButton.visible) workspaceStart.abandon() }
            function onEnabledChanged() { if (!launcherButton.enabled) workspaceStart.abandon() }
        }
        // Workspace has separate floating cards; Smooth has one readable
        // themed sheet. Popup.Window does not request independent backdrop
        // blur, so use the theme's opaque ground even for frosted themes.
        // Keep the Wayland surface-local placement hook for both layouts.
        background: Rectangle {
            readonly property bool smoothSheet: workspaceStart.openingLayout !== "workspace"
            color: smoothSheet ? Look.ground : "transparent"
            radius: smoothSheet ? Look.outer(18) : 0
            border { width: smoothSheet ? 1 : 0; color: Look.hairline }
            function popupPlace() { return launcherButton.mapToItem(null, workspaceStart.anchorOffset.x, workspaceStart.anchorOffset.y) }
        }
        contentItem: Loader {
            id: workspaceLoader
            active: workspaceStart.mounted && workspaceStart.permitted
            sourceComponent: LauncherPane {
                objectName: "dockWorkspaceLauncher"
                panel: dock.island
                dockHosted: true
                hostedActive: workspaceStart.mounted && workspaceStart.permitted
                dismiss: () => workspaceStart.abandon()
            }
        }
    }

    Popup {
        id: quick
        objectName: "dockQuickPopup"
        parent: launcherButton
        Component.onCompleted: if (dock.floatingMenus) quick.popupType = Popup.Window
        // Taller than the card, so the card can rise, grow and shrink without moving its window.
        readonly property int room: Math.min(660, dock.screen.height - dock.trayHeight - 34)
        x: 0
        y: dock.popupY(parent, height, 14)
        width: 306
        height: room
        padding: 0
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        property bool handing: false
        property bool openingMixer: false
        onAboutToShow: { handing = false; openingMixer = false; quickCard.begin(); dock.island.session.refreshDevices?.() }
        onClosed: {
            handover.stop()
            // Outside click / Escape before readiness abandons the handoff,
            // including its pending text.
            if (handing && dock.island.searchHandoffPending) dock.island.mode = ""
            dock.menuClosedAt = Date.now()
            quickCard.rest()
            if (openingMixer) dock.openDockPageLater(launcherButton, "mixer")
            openingMixer = false
        }
        enter: Transition { NumberAnimation { target: quickCard; property: "reveal"; from: 0; to: 1; duration: dock.island.motionDisabled ? 0 : Look.time(380); easing.type: Easing.OutCubic } }
        exit: Transition { NumberAnimation { target: quickCard; property: "reveal"; to: 0; duration: dock.island.motionDisabled || quick.handing ? 0 : Look.time(150); easing.type: Easing.InCubic } }
        background: Item { function popupPlace() { return quick.parent.mapToItem(null, 0, dock.popupY(quick.parent, quick.height, 14)) } }
        contentItem: Item {
            focus: true
            // Typing over the card searches. A space counts only inside a word.
            Keys.onPressed: event => {
                if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier) && !(event.modifiers & Qt.GroupSwitchModifier)
                        || !/^[^\x00-\x1f\x7f]+$/.test(event.text) || !quick.handing && !event.text.trim())
                    return
                event.accepted = true
                quick.handing = true
                dock.island.searchFor(event.text)
                handover.start()
            }
            // The card keeps catching letters until the search has the keyboard, then goes without an animation:
            // Qt still sends it the keys while it fades, and they would be lost.
            Timer {
                id: handover
                interval: dock.island.searchHandoffPending ? 2200 : 400
                onTriggered: quick.close()
            }
            Connections {
                target: dock.island
                enabled: quick.handing
                function closeWhenReady() {
                    if (dock.island.active && !dock.island.searchHandoffPending) quick.close()
                }
                function onActiveChanged() { closeWhenReady() }
                function onSearchHandoffPendingChanged() { closeWhenReady() }
            }
            MouseArea { anchors.fill: parent; onClicked: quick.close() }
            QuickCard {
                id: quickCard
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: Math.min(parent.height, implicitHeight)
                panel: dock.island
                leaving: !quick.opened
                onFinished: quick.close()
                onMixerRequested: {
                    quick.openingMixer = true
                    quick.handing = true
                    quick.close()
                }
            }
        }
    }

    // The programs of a folder, above its icon.
    Popup {
        id: folder
        objectName: "dockFolder"
        property string placeId
        property Item anchor: launcherButton
        property bool renaming: false
        readonly property var place: dock.pins.find(pin => pin.id === placeId) ?? null
        readonly property var apps: Array.from(place?.apps ?? [])
        // Its window keeps one size while it is open, whatever is taken out.
        property int columns: 3
        property int rows: 1
        parent: anchor?.parent ? anchor : launcherButton
        Component.onCompleted: if (dock.floatingMenus) folder.popupType = Popup.Window
        onPlaceChanged: if (!place && visible) close()
        onAboutToShow: {
            columns = Math.max(3, Math.min(4, Math.ceil(Math.sqrt(apps.length))))
            rows = Math.max(1, Math.min(4, Math.ceil(apps.length / columns)))
            folderName.text = place?.name ?? ""
        }
        onOpened: if (renaming) { folderName.forceActiveFocus(); folderName.selectAll() }
        onClosed: { dock.menuClosedAt = Date.now(); keepName(); renaming = false }
        function keepName() {
            const name = folderName.text.trim()
            if (place && name && name !== place.name) dock.editFolder(placeId, { name })
        }
        width: columns * 78 + 2 * padding
        height: 40 + rows * 82 + 2 * padding
        x: Math.round((parent.width - width) / 2)
        y: dock.popupY(parent, height, 10)
        padding: 10
        margins: -1
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        enter: Appear {}
        background: Rectangle {
            function popupPlace() { return folder.parent.mapToItem(null, (folder.parent.width - folder.width) / 2, dock.popupY(folder.parent, folder.height, 10)) }
            radius: Look.outer(20)
            color: Look.ground
            border.color: "#33ffffff"
        }
        contentItem: Item {
            TextInput {
                persistentSelection: true
                EditorMenu {}
                id: folderName
                objectName: "dockFolderName"
                x: 8; width: parent.width - 16; height: 30
                verticalAlignment: Text.AlignVCenter
                color: (Look.light ? Look.ink : "#f5f5f7")
                selectionColor: "#f0efea"
                selectedTextColor: "#141416"
                selectByMouse: true
                clip: true
                maximumLength: 28
                font { family: Look.family; pixelSize: Look.type(14); weight: Font.Bold }
                Accessible.name: Language.text("Klasör adı")
                onAccepted: { folder.keepName(); focus = false }
                HoverHandler { cursorShape: Qt.IBeamCursor }
            }
            GridView {
                id: folderGrid
                anchors { fill: parent; topMargin: 40 }
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                cellWidth: 78; cellHeight: 82
                model: folder.apps
                delegate: Button {
                    id: member
                    required property var modelData
                    readonly property var entry: ({ kind: "pin", item: modelData })
                    readonly property var running: dock.entryWindows(entry)
                    objectName: "dockFolderApp-" + modelData.id
                    width: 78; height: 82
                    padding: 0
                    hoverEnabled: true
                    Accessible.name: modelData.name
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    background: Rectangle { anchors { fill: parent; margins: 2 } radius: Look.corner(14); color: member.down ? Look.raised : member.hovered || member.visualFocus ? Look.card : "transparent" }
                    contentItem: Item {
                        AppIcon { x: (parent.width - width) / 2; y: 11; width: 38; height: 38; icon: dock.chosenIcon(member.modelData); name: member.modelData.name }
                        Text {
                            x: 5; y: 54; width: parent.width - 10
                            horizontalAlignment: Text.AlignHCenter
                            text: member.modelData.name
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: (Look.light ? Look.ink : "#d5d5d9")
                            font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium }
                        }
                        Rectangle { x: (parent.width - width) / 2; y: 72; width: member.running.some(dock.isActive) ? 12 : 4; height: 3; radius: 2; visible: member.running.length > 0; color: "#9cffffff" }
                    }
                    onClicked: { folder.close(); dock.activate(entry) }
                    // On hover a small cross takes the program out of the folder; it stays on the bar.
                    PanelButton {
                        objectName: "dockTakeOut-" + member.modelData.id
                        anchors { right: parent.right; top: parent.top; margins: 4 }
                        width: 20; height: 20
                        visible: member.hovered
                        iconOnly: true; quiet: false; ground: Look.chip
                        iconSize: 9
                        symbol: "close"
                        tipEnabled: false
                        text: Language.text("Klasörden çıkar")
                        onClicked: dock.takeOut(folder.placeId, member.modelData.id)
                    }
                }
            }
        }
    }
    Menu {
        id: folderMenu
        objectName: "dockFolderMenu"
        property var place: null
        property Item anchor
        padding: 5
        enter: Appear {}
        Component.onCompleted: if (dock.floatingMenus) folderMenu.popupType = Popup.Window
        onClosed: { dock.menuClosedAt = Date.now(); dock.tipsBlocked = false }
        background: Rectangle {
            function popupPlace() { return folderMenu.parent.mapToItem(null, 0, dock.popupY(folderMenu.parent, folderMenu.implicitHeight, 8)) }
            implicitWidth: 206; color: Look.ground; radius: Look.outer(11); border.color: "#40ffffff"
        }
        EntryAction { text: Language.text("Adını değiştir"); onTriggered: Qt.callLater(dock.openFolder, folderMenu.place, folderMenu.anchor, true) }
        EntryAction { objectName: "dockDissolve"; text: Language.text("Klasörü dağıt"); onTriggered: dock.dissolve(folderMenu.place.id) }
        EntryAction {
            readonly property var windowIds: folderMenu.place ? dock.entryWindows({ kind: "pin", item: folderMenu.place }).map(win => win.id) : []
            visible: windowIds.length > 0
            text: Language.text("%1 pencereyi kapat").arg(windowIds.length)
            onTriggered: dock.closeEntry(windowIds)
        }
    }

    Popup {
        id: overflow
        objectName: "dockOverflowPopup"
        enter: Appear {}
        parent: overflowButton
        Component.onCompleted: {
            if (dock.floatingMenus) overflow.popupType = Popup.Window
        }
        focus: true
        property bool returnFocus: true
        property bool keyboardDismissal: false
        x: overflowButton.width - width
        y: dock.popupY(parent, height, 8)
        width: Math.min(300, dock.availableWidth)
        height: Math.min(320, entries.contentHeight + topPadding + bottomPadding)
        padding: 6
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        onOpened: {
            returnFocus = true
            keyboardDismissal = false
            entries.positionViewAtBeginning()
            entries.currentIndex = entries.count > 0 ? 0 : -1
            entries.forceActiveFocus()
        }
        onClosed: { dock.menuClosedAt = Date.now(); if (returnFocus) dock.restoreFocus(overflowButton, keyboardDismissal) }
        background: Rectangle {
            function popupPlace() { return overflow.parent.mapToItem(null, overflow.parent.width - overflow.width, dock.popupY(overflow.parent, overflow.height, 8)) }
           
            color: Look.ground
            radius: Look.outer(13)
            border.color: "#40ffffff"
        }
        contentItem: ListView {
            id: entries
            objectName: "dockOverflowItems"
            clip: true
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            model: dock.packed.hidden
            keyNavigationEnabled: true
            keyNavigationWraps: true
            KeyNavigation.tab: entries
            function selectedEntry() { return dock.packed.hidden[currentIndex] }
            Keys.onReturnPressed: if (selectedEntry()) dock.activateOverflow(selectedEntry())
            Keys.onEnterPressed: if (selectedEntry()) dock.activateOverflow(selectedEntry())
            Keys.onEscapePressed: {
                overflow.keyboardDismissal = true
                overflow.close()
            }
            Keys.onPressed: event => {
                if (dock.contextKey(event) && selectedEntry())
                    event.accepted = dock.openEntryMenu(selectedEntry(), overflowButton, true, true)
            }
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: ItemDelegate {
                id: overflowEntry
                required property var modelData
                required property int index
                readonly property var entry: modelData
                width: entries.width
                height: 36
                highlighted: ListView.isCurrentItem
                Accessible.name: text
                Accessible.description: entry.kind === "window"
                    ? (Qt.uiLanguage === "en" ? "Running window" : "Açık pencere")
                    : (Qt.uiLanguage === "en" ? "Pinned application" : "Sabitlenen uygulama")
                HoverHandler { onHoveredChanged: if (hovered) entries.currentIndex = overflowEntry.index }
                text: dock.entryName(entry)
                onClicked: dock.activateOverflow(entry)
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: dock.openEntryMenu(overflowEntry.entry, overflowButton, true)
                }
                padding: 0
                leftPadding: 9
                rightPadding: 5
                background: Rectangle {
                    radius: Look.smallRadius
                    color: overflowEntry.down ? "#38c9d4ff" : overflowEntry.highlighted ? "#24c9d4ff" : "transparent"
                }
                contentItem: Row {
                    spacing: 9
                    Item {
                        width: 20; height: parent.height
                        FolderFace { anchors.fill: parent; visible: overflowEntry.entry.item.folder === true; apps: visible ? overflowEntry.entry.item.apps : [] }
                        Image {
                            id: overflowIcon
                            anchors.centerIn: parent
                            width: 20; height: 20
                            sourceSize: Qt.size(48, 48)
                            readonly property string icon: dock.chosenIcon(dock.entryApp(overflowEntry.entry))
                            source: icon ? "image://desktop-icons/app/" + icon : ""
                        }
                        SymbolIcon {
                            anchors.centerIn: parent
                            width: 16; height: 16
                            visible: overflowIcon.status !== Image.Ready && !overflowEntry.entry.item.folder
                            name: "windows"
                        }
                    }
                    Text {
                        width: parent.width - 20 - parent.spacing - (closeEntry.visible ? closeEntry.width + parent.spacing : 0)
                        height: parent.height
                        text: overflowEntry.text
                        textFormat: Text.PlainText
                        color: (Look.light ? Look.ink : "#f2f0ee")
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                        font { family: Look.family; pixelSize: Look.bodySize }
                    }
                    PanelButton {
                        id: closeEntry
                        anchors.verticalCenter: parent.verticalCenter
                        visible: overflowEntry.highlighted && overflowEntry.entry.kind === "window"
                        width: 24; height: 24
                        focusPolicy: Qt.NoFocus
                        iconOnly: true
                        iconSize: 11
                        symbol: "close"
                        text: Language.text("Pencereyi kapat")
                        onClicked: dock.closeEntry(dock.entryWindows(overflowEntry.entry).map(win => win.id))
                    }
                }
            }
        }
    }
    Menu {
        id: projectChoices
        padding: 5
        enter: Appear {}
        Component.onCompleted: if (dock.floatingMenus) projectChoices.popupType = Popup.Window
        background: Rectangle {
            function popupPlace() { return projectChoices.parent.mapToItem(null, 0, dock.popupY(projectChoices.parent, projectChoices.implicitHeight, 8)) }
            implicitWidth: 206; color: Look.ground; radius: Look.outer(11); border.color: "#40ffffff" }
        onClosed: dock.menuClosedAt = Date.now()
        Instantiator {
            model: dock.projects
            delegate: EntryAction {
                required property var modelData
                text: modelData.name
                onTriggered: dock.island.openProject(modelData.id)
            }
            onObjectAdded: (index, object) => projectChoices.insertItem(index, object)
            onObjectRemoved: (index, object) => projectChoices.removeItem(object)
        }
        EntryAction { text: Language.text("Proje sayfası"); onTriggered: dock.island.toggle("project", true) }
    }

    // Pictures of a program's windows. A tool tip window, because it must never take the pointer or keyboard away.
    ToolTip {
        id: preview
        objectName: "dockPreview"
        property var entry: null
        property Item anchorItem: null
        property int stamp: 0
        property bool moving: false
        readonly property var player: dock.island.session?.media ?? ({})
        function matches(win) {
            if (!player.available || dock.inPresentation || dock.hiddenParts.includes("music")) return false
            const clean = value => String(value ?? "").toLowerCase().replace(/\.(desktop|exe)$/, "").split(/[!./]/).pop()
            const id = clean(player.app || player.player)
            return !!id && [win.app, win.desktopId, dock.windowKey(win)].some(name => clean(name) === id)
        }
        readonly property var shownWindows: entry ? dock.entryWindows(entry).slice(0, Math.max(1, Math.floor((dock.screen.width - 40) / 170))) : []
        parent: anchorItem ?? stripViewport
        // Known before the pictures exist: a popup window cannot be moved once it is on screen.
        readonly property int boxWidth: shownWindows.length * 166 - 6 + 2 * padding
        width: boxWidth
        height: 126 + 2 * padding
        x: Math.round(((parent?.width ?? 0) - boxWidth) / 2)
        y: dock.popupY(parent, height, 10)
        padding: Look.gap
        margins: -1
        delay: 0
        timeout: -1
        enter: null
        exit: null
        closePolicy: Popup.NoAutoClose
        Component.onCompleted: if (dock.floatingMenus) preview.popupType = Popup.Window
        function offer(entry, item) {
            leaving.stop()
            if (visible && anchorItem === item) return
            pending.entry = entry
            pending.item = item
            pending.interval = visible ? 90 : Look.get("previewDelay")
            pending.restart()
        }
        function leave() { pending.stop(); if (!moving) leaving.restart() }
        function dismiss() { pending.stop(); leaving.stop(); visible = false }
        onShownWindowsChanged: if (visible && !shownWindows.length) dismiss()
        Timer {
            id: pending
            property var entry: null
            property Item item: null
            onTriggered: {
                if (!item || projectMenu.visible || overflow.visible || dock.dragFrom >= 0) return
                preview.visible = false
                preview.stamp++
                preview.entry = entry
                preview.anchorItem = item
                preview.visible = preview.shownWindows.length > 0
            }
        }
        Timer { id: leaving; interval: 260; onTriggered: if (!preview.moving && !previewHover.hovered && !frameHover.hovered) preview.visible = false }
        background: Rectangle {
            function popupPlace() { return preview.parent.mapToItem(null, (preview.parent.width - preview.boxWidth) / 2, dock.popupY(preview.parent, preview.height, 10)) }
           
            radius: Look.outer(13)
            color: Look.ground
            border.color: Qt.tint("#36ffffff", Qt.alpha(dock.glowTone, 0.25 * Math.min(1.4, dock.glow)))
            HoverHandler {
                id: frameHover
                onHoveredChanged: if (hovered) leaving.stop(); else leaving.restart()
            }
        }
        contentItem: Item {
            implicitWidth: cards.implicitWidth
            implicitHeight: cards.implicitHeight
            HoverHandler {
                id: previewHover
                onHoveredChanged: if (hovered) leaving.stop(); else leaving.restart()
            }
            Row {
                id: cards
                spacing: 6
                Repeater {
                    model: preview.shownWindows
                    delegate: Button {
                        id: card
                        required property var modelData
                        objectName: "dockPreview-" + modelData.id
                        width: 160
                        height: 126
                        padding: 6
                        hoverEnabled: true
                        focusPolicy: Qt.NoFocus
                        Accessible.name: title.text
                        onClicked: {
                            preview.dismiss()
                            prizmaLayouts.focusWindow(modelData.id, dock.screen.name)
                        }
                        background: PanelCard { radius: Look.corner(9); accent: dock.glowTone; lit: card.modelData.active === true; hovered: card.hovered }
                        contentItem: Item {
                            Text {
                                id: title
                                width: parent.width - 20
                                height: 18
                                elide: Text.ElideRight
                                verticalAlignment: Text.AlignVCenter
                                textFormat: Text.PlainText
                                text: dock.entryName({ kind: "window", item: card.modelData })
                                color: (Look.light ? Look.ink : "#f2f0ee")
                                font { family: Look.family; pixelSize: Look.captionSize; weight: Font.Medium }
                            }
                            PanelButton {
                                anchors.right: parent.right
                                width: 18; height: 18
                                iconOnly: true
                                iconSize: 9
                                symbol: "close"
                                text: Language.text("Pencereyi kapat")
                                tipEnabled: false
                                focusPolicy: Qt.NoFocus
                                onClicked: dock.closeEntry([card.modelData.id])
                            }
                            Rectangle {
                                anchors { left: parent.left; right: parent.right; top: title.bottom; bottom: parent.bottom; topMargin: 4 }
                                radius: 6
                                color: "#26000000"
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton
                                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                    property point origin
                                    onPressed: mouse => {
                                        origin = mapToGlobal(mouse.x, mouse.y)
                                        preview.moving = true
                                        leaving.stop()
                                    }
                                    onCanceled: { preview.moving = false; preview.dismiss() }
                                    onReleased: mouse => {
                                        const end = mapToGlobal(mouse.x, mouse.y)
                                        const id = card.modelData.id
                                        preview.moving = false
                                        preview.dismiss()
                                        if (Math.hypot(end.x - origin.x, end.y - origin.y) < 8)
                                            prizmaLayouts.focusWindow(id, dock.screen.name)
                                        else if (typeof prizmaLayouts.moveWindow === "function")
                                            prizmaLayouts.moveWindow(id, "point", Math.round(end.x) + "," + Math.round(end.y))
                                    }
                                }
                                Image {
                                    id: picture
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    cache: false
                                    asynchronous: true
                                    fillMode: Image.PreserveAspectFit
                                    sourceSize: Qt.size(256, 160)
                                    source: dock.inPresentation || dock.island.nativeShell ? "" : "image://window-previews/" + card.modelData.id + "?" + preview.stamp
                                    visible: status === Image.Ready && implicitWidth > 1
                                }
                                Image {
                                    anchors.centerIn: parent
                                    width: 32; height: 32
                                    sourceSize: Qt.size(48, 48)
                                    visible: !picture.visible
                                    source: "image://desktop-icons/app/" + (dock.entryApp({ kind: "window", item: card.modelData }).icon ?? "application-x-executable")
                                }
                                Row {
                                    visible: preview.matches(card.modelData)
                                    anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 3 }
                                    spacing: Look.unit
                                    Repeater {
                                        model: [["Previous", "previous", preview.player.previous, Language.text("Önceki parça")],
                                            ["PlayPause", preview.player.playing ? "pause" : "play", preview.player.playing ? preview.player.pausable : preview.player.playable, preview.player.playing ? Language.text("Duraklat") : Language.text("Oynat")],
                                            ["Next", "next", preview.player.next, Language.text("Sonraki parça")]]
                                        PanelButton {
                                            required property var modelData
                                            width: 32; height: 26
                                            iconOnly: true; quiet: false; iconSize: 14
                                            ground: Look.ground
                                            symbol: modelData[1]
                                            text: modelData[3]
                                            enabled: !!modelData[2]
                                            onClicked: dock.island.session.mediaCommand(modelData[0])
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

    component EntryAction: MenuItem {
        id: action
        implicitWidth: 196
        implicitHeight: visible ? 32 : 0
        leftPadding: 11
        Keys.onEscapePressed: {
            projectMenu.keyboardDismissal = true
            projectMenu.close()
        }
        contentItem: Text {
            text: action.text
            color: (Look.light ? Look.ink : "#f2f0ee")
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
            font { family: Look.family; pixelSize: Look.bodySize }
        }
        background: Rectangle {
            radius: Look.corner(7)
            color: action.down ? "#38c9d4ff" : action.highlighted || action.activeFocus ? "#24c9d4ff" : "transparent"
        }
    }
    component Appear: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: dock.island.motionDisabled ? 0 : Look.time(130); easing.type: Easing.OutCubic } }
    Menu {
        id: keyboardMenu
        objectName: "dockKeyboardMenu"
        property var rows: []
        property string revision: ""
        property int active: -1
        width: dock.px(220)
        height: Math.min(implicitHeight, dock.screen.height)
        padding: 5
        Component.onCompleted: if (dock.floatingMenus) keyboardMenu.popupType = Popup.Window
        onClosed: { dock.menuClosedAt = Date.now(); dock.tipsBlocked = false }
        background: Rectangle { color: Look.ground; radius: Look.outer(11); border.color: "#40ffffff" }
        Instantiator {
            model: keyboardMenu.rows
            delegate: EntryAction {
                required property var modelData
                objectName: "dockKeyboardChoice-" + modelData.index
                text: modelData.code + " · " + modelData.name
                checkable: true
                checked: modelData.index === keyboardMenu.active
                onTriggered: {
                    if (modelData.index !== keyboardMenu.active && dock.canOpenPopup && dock.showsKeyboard
                            && keyboardMenu.revision === dock.keyboardState.revision
                            && dock.keyboardSource?.select(keyboardMenu.revision, modelData.index) !== true)
                        dock.island.flash("close", Qt.uiLanguage === "en" ? "Keyboard layout could not be changed" : "Klavye düzeni değiştirilemedi", -1, "#ffad9d", 3500)
                }
            }
            onObjectAdded: (index, object) => keyboardMenu.insertItem(index, object)
            onObjectRemoved: (index, object) => keyboardMenu.removeItem(object)
        }
        EntryAction {
            visible: dock.keyboardSource !== null && typeof desktop.systemSettingsCommands === "function"
                && Array.from(desktop.systemSettingsCommands()).some(row => row.id === "system:keyboard" || row.id === "keyboard")
            text: Qt.uiLanguage === "en" ? "Keyboard settings" : "Klavye ayarları"
            onTriggered: desktop.openSystemSettings("keyboard")
        }
    }
    onKeyboardStateChanged: if (keyboardMenu.visible && keyboardMenu.revision !== keyboardState.revision) keyboardMenu.close()
    Connections {
        target: dock.keyboardSource
        ignoreUnknownSignals: true
        function onActionFailed() {
            if (dock.showsKeyboard)
                dock.island.flash("close", Qt.uiLanguage === "en" ? "Keyboard layout could not be changed" : "Klavye düzeni değiştirilemedi", -1, "#ffad9d", 3500)
        }
    }
    // For the readings on the right: take one away, or change how it looks.
    Menu {
        id: readingMenu
        objectName: "dockReadingMenu"
        height: Math.min(implicitHeight, dock.screen.height)
        property string part
        property string spot
        property Item anchor
        readonly property point anchorOffset: anchor ? dock.readingPopupOffset(anchor, width, height, 0) : Qt.point(0, 0)
        // Detached Popup.Window menus do not close when their anchor is hidden.
        // Release the dock's occupied state rather than leaving an orphan menu.
        Connections {
            target: readingMenu.anchor
            function onVisibleChanged() {
                if (!readingMenu.anchor?.visible) readingMenu.close()
            }
        }
        padding: 5
        enter: Appear {}
        Component.onCompleted: if (dock.floatingMenus) readingMenu.popupType = Popup.Window
        onClosed: { dock.menuClosedAt = Date.now(); dock.tipsBlocked = false }
        background: Rectangle {
            function popupPlace() { return readingMenu.anchor?.mapToItem(null, readingMenu.anchorOffset.x, readingMenu.anchorOffset.y) }
            implicitWidth: 206; color: Look.ground; radius: Look.outer(11); border.color: "#40ffffff"
        }
        EntryAction {
            objectName: "dockOpenMediaPopover"
            visible: readingMenu.part === "music"
            text: Language.text("Müzik")
            onTriggered: Qt.callLater(dock.openDockPage, readingMenu.anchor, "activity")
        }
        EntryAction {
            objectName: "dockRemoveReading"
            text: Language.text("Alt bardan kaldır")
            onTriggered: {
                dock.island.setDockPart(readingMenu.part, false)
                dock.island.flash("check", Language.text("Kaldırıldı. Geri getirmek için Ayarlar → Alt bar"), -1, "#a5edc5", 4000)
            }
        }
        EntryAction { visible: readingMenu.spot !== ""; text: Language.text("İkonu değiştir"); onTriggered: dock.island.openIcons(readingMenu.spot) }
        EntryAction {
            objectName: "dockReadingLeft"
            visible: DockReadings.defaultOrder.includes(readingMenu.part)
            enabled: dock.readingNeighbour(readingMenu.part, -1) !== ""
            text: Language.text("Bir sola taşı") + " · Shift+←"
            onTriggered: { dock.moveReading(readingMenu.part, dock.readingNeighbour(readingMenu.part, -1)); readingMenu.anchor?.forceActiveFocus() }
        }
        EntryAction {
            objectName: "dockReadingRight"
            visible: DockReadings.defaultOrder.includes(readingMenu.part)
            enabled: dock.readingNeighbour(readingMenu.part, 1) !== ""
            text: Language.text("Bir sağa taşı") + " · Shift+→"
            onTriggered: { dock.moveReading(readingMenu.part, dock.readingNeighbour(readingMenu.part, 1)); readingMenu.anchor?.forceActiveFocus() }
        }
        EntryAction {
            objectName: "dockResetReadingOrder"
            visible: Look.get("dockReadingOrder") !== ""
            text: Language.text("Widget sırasını sıfırla")
            onTriggered: dock.island.customize("dockReadingOrder", "")
        }
        EntryAction {
            objectName: "dockSwapReadingSide"
            visible: dock.showsStatus && !dock.visualProfile.localGroupOrder
            text: Language.text(dock.readingsFirst ? "Bilgileri sağa taşı" : "Bilgileri sola taşı")
            onTriggered: dock.island.customize("dockReadingSide", dock.readingsFirst ? "right" : "left")
        }
        EntryAction { objectName: "dockAddReading"; text: Language.text("Widget ekle"); onTriggered: Qt.callLater(dock.openPartMenu, readingMenu.anchor) }
        EntryAction { text: Language.text("Widget’ları düzenle"); onTriggered: dock.island.openSettings(2) }
    }
    // Everything the right side can show; the ticked ones are there.
    Menu {
        id: partMenu
        objectName: "dockPartMenu"
        height: Math.min(implicitHeight, dock.screen.height)
        property Item anchor
        property real triggerX: 0
        readonly property point anchorOffset: anchor ? dock.readingPopupOffset(anchor, width, height, triggerX) : Qt.point(0, 0)
        Connections {
            target: partMenu.anchor
            function onVisibleChanged() {
                if (!partMenu.anchor?.visible) partMenu.close()
            }
        }
        padding: 5
        enter: Appear {}
        Component.onCompleted: if (dock.floatingMenus) partMenu.popupType = Popup.Window
        onClosed: { dock.menuClosedAt = Date.now(); dock.tipsBlocked = false }
        background: Rectangle {
            function popupPlace() { return partMenu.anchor?.mapToItem(null, partMenu.anchorOffset.x, partMenu.anchorOffset.y) }
            implicitWidth: 206; color: Look.ground; radius: Look.outer(11); border.color: "#40ffffff"
        }
        EntryAction {
            objectName: "dockSwapReadingSideFromGround"
            visible: dock.showsStatus && !dock.visualProfile.localGroupOrder
            text: Language.text(dock.readingsFirst ? "Bilgileri sağa taşı" : "Bilgileri sola taşı")
            onTriggered: dock.island.customize("dockReadingSide", dock.readingsFirst ? "right" : "left")
        }
        Instantiator {
            model: dock.island.dockCatalog ?? []
            delegate: EntryAction {
                id: part
                required property var modelData
                readonly property bool shown: !dock.hiddenParts.includes(modelData[0])
                objectName: "dockTogglePart-" + modelData[0]
                implicitHeight: 28
                text: modelData[1]
                Accessible.checkable: true
                Accessible.checked: shown
                SymbolIcon { anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } width: 13; height: 13; name: "check"; ink: "#a5edc5"; visible: part.shown }
                onTriggered: dock.island.setDockPart(modelData[0], !shown)
            }
            onObjectAdded: (index, object) => partMenu.insertItem(index, object)
            onObjectRemoved: (index, object) => partMenu.removeItem(object)
        }
    }
    Menu {
        id: projectMenu
        enter: Appear {}
        objectName: "dockProjectPinMenu"
        Component.onCompleted: {
            if (dock.floatingMenus) projectMenu.popupType = Popup.Window
        }
        property string appId
        property var windowIds: []
        // Of several windows, the one in front or else the first.
        readonly property var targetWindow: dock.openWindows.find(win => windowIds.includes(win.id) && dock.isActive(win))
            ?? dock.openWindows.find(win => windowIds.includes(win.id)) ?? null
        readonly property string windowId: targetWindow?.id ?? ""
        readonly property string windowOutput: targetWindow?.output ?? ""
        readonly property bool pinned: Array.from(desktop.launcherPins ?? []).some(app => app.id === appId)
        padding: 5
        background: Rectangle {
            function popupPlace() { return projectMenu.parent.mapToItem(null, 0, dock.popupY(projectMenu.parent, projectMenu.implicitHeight, 8)) }
           
            implicitWidth: 206
            color: Look.ground
            radius: Look.outer(11)
            border.color: "#40ffffff"
        }
        property string path
        property Item anchor
        property bool keyboardOpening: false
        property bool keyboardDismissal: false
        onOpened: if (keyboardOpening) [pinAction, globalPinAction, closeAction].find(item => item.visible)?.forceActiveFocus()
        onClosed: { dock.menuClosedAt = Date.now(); dock.restoreFocus(anchor, keyboardDismissal) }
        // Where the window goes, as three small pictures.
        Item {
            implicitWidth: 196
            implicitHeight: visible ? 40 : 0
            visible: projectMenu.windowIds.length > 0 && projectMenu.targetWindow?.canMove !== false
            Row {
                anchors.centerIn: parent
                spacing: 6
                Repeater {
                    model: [["half", "left", "snap-left", Language.text("Sola yasla")], ["full", "full", "maximize", Language.text("Büyüt")],
                        ["half", "right", "snap-right", Language.text("Sağa yasla")]]
                    PanelButton {
                        required property var modelData
                        objectName: "dockPlace-" + modelData[2]
                        width: 58; height: 32
                        quiet: false
                        iconOnly: true
                        iconSize: 18
                        tipEnabled: false
                        focusPolicy: Qt.NoFocus
                        symbol: modelData[2]
                        text: modelData[3]
                        accent: dock.accent
                        onClicked: {
                            const id = projectMenu.windowId
                            projectMenu.close()
                            prizmaLayouts.moveWindow(id, modelData[0], modelData[1])
                        }
                    }
                }
            }
        }
        EntryAction {
            id: pinAction
            visible: projectMenu.path !== ""
            text: (dock.island.dockProjectPins[projectMenu.path] ?? []).includes(projectMenu.appId)
                ? Language.text("Bu projeden kaldır") : Language.text("Bu projeye sabitle")
            onTriggered: dock.toggleProjectPin(projectMenu.path, projectMenu.appId)
        }
        EntryAction {
            visible: projectMenu.appId !== "" && projectMenu.windowIds.length > 0
            text: Language.text("Yeni pencere aç")
            onTriggered: dock.island.launch(projectMenu.appId)
        }
        EntryAction {
            id: globalPinAction
            objectName: "dockPinAction"
            visible: projectMenu.appId !== ""
            text: projectMenu.pinned ? Language.text("Alt bardan kaldır") : Language.text("Alt bara sabitle")
            onTriggered: desktop.setLauncherPinned(projectMenu.appId, !projectMenu.pinned)
        }
        EntryAction {
            objectName: "dockIconAction"
            visible: projectMenu.appId !== ""
            text: Language.text("İkonu değiştir")
            onTriggered: {
                const app = desktop.windowApp(projectMenu.appId, "")
                dock.island.openIcons("app:" + dock.plainId(projectMenu.appId), app.name ?? "", app.icon ?? "")
            }
        }
        Instantiator {
            model: projectMenu.windowIds.length > 0 && projectMenu.targetWindow?.canMove !== false ? Array.from(desktop.panelOutputs ?? []).filter(name => name !== projectMenu.windowOutput) : []
            delegate: EntryAction {
                required property string modelData
                objectName: "dockMove-" + modelData
                text: Language.text("Şuraya taşı: %1").arg(desktop.outputLabel?.(modelData) ?? modelData)
                onTriggered: prizmaLayouts.moveWindow(projectMenu.windowId, "output", modelData)
            }
            onObjectAdded: (index, object) => projectMenu.insertItem(projectMenu.count - 1, object)
            onObjectRemoved: (index, object) => projectMenu.removeItem(object)
        }
        EntryAction {
            id: closeAction
            objectName: "dockCloseAction"
            visible: projectMenu.windowIds.length > 0 && projectMenu.windowIds.every(id => dock.openWindows.find(win => win.id === id)?.canClose !== false)
            text: projectMenu.windowIds.length > 1 ? Language.text("%1 pencereyi kapat").arg(projectMenu.windowIds.length)
                : Language.text("Pencereyi kapat")
            onTriggered: dock.closeEntry(projectMenu.windowIds)
        }
    }
    onInPresentationChanged: if (inPresentation) { keyboardMenu.close(); projectMenu.close(); quick.close(); folder.close(); readingPopover.abandon() }
    // Native popup windows cannot follow the dock to the opposite edge.
    // Close only this dock's surfaces; the next opening gets the new anchor.
    function closeDockPopups() {
        workspaceStart?.abandon()
        keyboardMenu?.close()
        trayPopup?.close()
        readingPopover?.abandon()
        readingMenu?.close()
        partMenu?.close()
        overflow?.close()
        if (quick) quick.openingMixer = false
        quick?.close()
        folder?.close()
        folderMenu?.close()
        projectChoices?.close()
        projectMenu?.close()
        preview?.dismiss()
    }
    Connections {
        target: Look
        // A structural change invalidates popup routes even if explicit
        // preferences leave the exact native dock geometry unchanged.
        function onLayoutIdChanged() { dock.closeDockPopups() }
    }
    onAtTopChanged: closeDockPopups()
    onScreenChanged: { if (workspaceStart?.visible || workspaceStart?.pending) workspaceStart.abandon(); if (keyboardMenu?.visible) keyboardMenu.close(); if (readingPopover?.visible) readingPopover.abandon() }
    onWidthChanged: { if (workspaceStart?.visible || workspaceStart?.pending) workspaceStart.abandon(); if (keyboardMenu?.visible) keyboardMenu.close(); if (readingPopover?.visible) readingPopover.abandon() }
    onXChanged: { if (workspaceStart?.visible || workspaceStart?.pending) workspaceStart.abandon(); if (keyboardMenu?.visible) keyboardMenu.close(); if (readingPopover?.visible) readingPopover.abandon() }
    onYChanged: { if (workspaceStart?.visible || workspaceStart?.pending) workspaceStart.abandon(); if (keyboardMenu?.visible) keyboardMenu.close(); if (readingPopover?.visible) readingPopover.abandon() }
    onReadingOrderChanged: { if (workspaceStart?.visible || workspaceStart?.pending) workspaceStart.abandon(); if (keyboardMenu?.visible) keyboardMenu.close(); if (readingPopover?.visible) readingPopover.abandon() }
    onEffectiveGroupOrderChanged: { if (workspaceStart?.visible || workspaceStart?.pending) workspaceStart.abandon(); if (keyboardMenu?.visible) keyboardMenu.close(); if (readingPopover?.visible) readingPopover.abandon() }
    onOutputHiddenChanged: if (outputHidden) closeDockPopups()
    onOverflowingChanged: if (!overflowing) overflow.close()
    onCanOpenPopupChanged: if (!canOpenPopup) { workspaceStart?.abandon(); keyboardMenu?.close(); readingPopover?.abandon() }
    onFullscreenHiddenChanged: if (fullscreenHidden) {
        keyboardMenu?.close()
        overflow.close()
        quick.close()
        folder.close()
        projectMenu.close()
    }
    Timer {
        // The source itself asks at most every fifteen minutes, and only once a city was chosen.
        interval: 16 * 60000; repeat: true
        running: dock.showsStatus && !!dock.weather.city
        triggeredOnStart: true
        onTriggered: dock.island.overview.refreshWeather()
    }
    Timer {
        interval: 3200; repeat: true
        running: !dock.island.nativeShell && dock.screen.name === dock.island.screen.name && prizmaLayouts.available
            && (dock.fullscreenHidden || dock.island.mode === "" || dock.island.dockOnAllOutputs)
        triggeredOnStart: true
        onTriggered: if (!prizmaLayouts.busy) prizmaLayouts.refreshWindows(dock.screen.name)
    }
}
