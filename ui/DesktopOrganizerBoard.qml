pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "DesktopOrganizer.js" as Organizer
import "DesktopBoardLayout.js" as Board
import "TodayData.js" as Today

// An ordinary, independently usable Prizma window, never a desktop shell or
// native overlay. Opening/closing it has no effect on actual desktop icons.
Window {
    id: board
    objectName: "desktopOrganizerBoard"
    required property var panel
    title: Language.text("Masa grupları") + " · Prisma"
    visible: false
    flags: Qt.Window
    modality: Qt.NonModal
    transientParent: null
    width: Math.min(900, Math.max(520, Screen.desktopAvailableWidth * 0.88))
    height: Math.min(640, Math.max(360, Screen.desktopAvailableHeight * 0.82))
    minimumWidth: 360; minimumHeight: 300
    color: Look.ground
    readonly property color accent: panel.accent
    readonly property color glowTone: accent
    readonly property real glow: 0
    readonly property bool allowed: panel.organizerAvailable
    readonly property var modelState: allowed && visible ? Organizer.parse(panel.organizerStore) : null
    readonly property var groups: modelState?.groups ?? []
    readonly property var groupIds: groups.map(group => group.id)
    readonly property var layoutState: allowed && visible ? Board.parse(panel.organizerLayout) : null
    readonly property var arrangement: layoutState ?? Board.empty()
    // Hidden slots keep their geometry and index in the complete group list.
    readonly property var hiddenGroupIds: Board.hiddenIds(layoutState, groupIds)
    readonly property bool visibilityAvailable: allowed && visible && !!modelState && !!layoutState
        && panel.mirror !== true && panel.safeMode !== true && panel.presentationMode !== true
        && panel.tools?.clipboardPrivate !== true && panel.tools?.presentationMode !== true
        && !draggingId && !referenceDrag && !moveDraft
    function isGroupVisible(id) { return groupIds.includes(id) && !hiddenGroupIds.includes(id) }
    function visibilitySnapshot() { return {groups: panel.organizerStore, layout: panel.organizerLayout} }
    function visibilityFresh(snapshot) {
        return visibilityAvailable && !!snapshot && snapshot.groups === panel.organizerStore
            && snapshot.layout === panel.organizerLayout
    }
    function setGroupHidden(id, hidden, snapshot) {
        if (!visibilityFresh(snapshot)) return false
        if (!store(Board.setHidden(layoutState, groupIds, id, hidden))) return false
        if (hidden && frontId === id) frontId = ""
        if (!hidden) frontId = id
        return true
    }
    function restoreHiddenGroups(snapshot) {
        return visibilityFresh(snapshot) && store(Board.restoreAll(layoutState, groupIds))
    }
    readonly property var metrics: Board.canvasMetrics(groups.length, view.width, view.height)
    property string frontId: ""
    property string draggingId: ""
    property string feedback: ""
    property var referenceDrag: null
    property string referenceDropTarget: ""
    property var moveDraft: null
    readonly property bool referenceMoveAvailable: allowed && visible && !!modelState
        && panel.organizerPreviewOnly === false && panel.mirror !== true
    readonly property bool moveFresh: referenceMoveAvailable && !!moveDraft
        && panel.organizerStore === moveDraft.raw && isGroupVisible(moveDraft.plan.source)
        && isGroupVisible(moveDraft.plan.target)
    function clearReferenceDrag() {
        referenceDrag = null
        referenceDropTarget = ""
    }
    function cancelReferenceMove() { moveDraft = null; clearReferenceDrag() }
    function beginReferenceDrag(groupId, kind, ref, raw) {
        clearReferenceDrag()
        if (!referenceMoveAvailable || moveDraft || !isGroupVisible(groupId) || panel.organizerStore !== raw) return false
        const targets = Organizer.moveTargets(modelState, groupId, kind, ref).map(row => row.id).filter(id => isGroupVisible(id))
        if (!targets.length) return false
        referenceDrag = { source:groupId, kind, ref, raw, targets }
        return true
    }
    function updateReferenceDrag(point) {
        referenceDropTarget = ""
        if (!referenceMoveAvailable || !referenceDrag || moveDraft || panel.organizerStore !== referenceDrag.raw) {
            clearReferenceDrag()
            return
        }
        if (point.x < 0 || point.x >= view.width || point.y < 0 || point.y >= view.height) return
        // Only the topmost visible card under the pointer can be selected. An
        // ineligible overlapping card must not reveal a hidden target beneath.
        let top = null
        for (let i = 0; i < groupRepeater.count; ++i) {
            const candidate = groupRepeater.itemAt(i)
            if (!candidate || !candidate.visible) continue
            const at = candidate.mapFromItem(view, point.x, point.y)
            if (at.x >= 0 && at.x < candidate.width && at.y >= 0 && at.y < candidate.height
                    && (!top || candidate.z >= top.z)) top = candidate
        }
        if (top && referenceDrag.targets.includes(top.groupId)) referenceDropTarget = top.groupId
    }
    function finishReferenceDrag(point) {
        updateReferenceDrag(point)
        const drag = referenceDrag, target = referenceDropTarget
        clearReferenceDrag()
        if (!drag || !target || !referenceMoveAvailable || panel.organizerStore !== drag.raw) return false
        const state = Organizer.parse(drag.raw)
        const plan = Organizer.previewMove(state, drag.source, target, drag.kind, drag.ref)
        if (!plan) return false
        const source = state.groups.find(group => group.id === drag.source)
        const destination = state.groups.find(group => group.id === target)
        const item = source?.items.find(row => row.kind === drag.kind && row.ref === drag.ref)
        if (!item || !destination) return false
        moveDraft = { raw:drag.raw, plan, label:item.label, sourceName:source.name, targetName:destination.name }
        feedback = ""
        reviewCancel.forceActiveFocus(Qt.TabFocusReason)
        return true
    }
    function applyReferenceMove() {
        if (!moveFresh) { cancelReferenceMove(); return false }
        const plan = moveDraft.plan, raw = moveDraft.raw
        const next = Organizer.applyMove(Organizer.parse(panel.organizerStore), plan)
        const encoded = next ? Organizer.encode(next) : null
        cancelReferenceMove()
        if (encoded === null || !referenceMoveAvailable || panel.organizerStore !== raw) {
            feedback = Language.text("Düzen değişti; yeniden önizle.")
            return false
        }
        panel.organizerStore = encoded
        frontId = plan.target
        feedback = Language.text("Başvuru taşındı; dosyalar aynı yerde.")
        return true
    }
    Connections {
        target: board.panel
        ignoreUnknownSignals: true
        function onOrganizerStoreChanged() {
            restoreMenu.close()
            if (board.referenceDrag || board.moveDraft) {
                board.cancelReferenceMove()
                board.feedback = Language.text("Düzen değişti; yeniden önizle.")
            }
        }
    }
    onVisibilityAvailableChanged: if (!visibilityAvailable) restoreMenu.close()
    onWidthChanged: clearReferenceDrag()
    onHeightChanged: clearReferenceDrag()
    onLayoutStateChanged: {
        clearReferenceDrag()
        if (moveDraft && (!isGroupVisible(moveDraft.plan.source) || !isGroupVisible(moveDraft.plan.target))) cancelReferenceMove()
        if (!isGroupVisible(draggingId)) draggingId = ""
        if (!isGroupVisible(frontId)) frontId = ""
        restoreMenu.close()
    }
    onTodaySideChanged: clearReferenceDrag()
    Shortcut {
        sequence: "Escape"
        enabled: !!board.referenceDrag || !!board.moveDraft
        context: Qt.WindowShortcut
        onActivated: board.cancelReferenceMove()
    }
    readonly property string todaySide: ["off", "left", "right"].includes(panel.organizerTodaySide) ? panel.organizerTodaySide : "off"
    readonly property bool todayVisible: allowed && visible && todaySide !== "off" && width >= 640
    readonly property bool todayFocusControlAvailable: allowed && todayVisible
        && panel.organizerPreviewOnly === false && panel.mirror !== true
        && panel.safeMode !== true && panel.presentationMode !== true
        && typeof panel.toggleTimer === "function"
    function applyFocusAction(action) {
        if (!todayFocusControlAvailable || !action) return false
        const pane = todaySide === "left" ? leftToday.item : rightToday.item
        // Check the current visible rail and countdown again at the mutation
        // boundary; a stale pause must not accidentally start the timer.
        if (!pane || !pane.visible || pane.editingCards || pane.focusControlAction !== action
                || Today.focusAction(panel) !== action) return false
        panel.toggleTimer()
        return true
    }
    function openTodayShortcut(mode) {
        if (!allowed || !todayVisible || !visible || panel.presentationMode
                || typeof panel.toggle !== "function" || panel.mode === mode) return false
        const pane = todaySide === "left" ? leftToday.item : rightToday.item
        if (!pane || !pane.visible || pane.editingCards
                || !Today.shortcut(mode, pane.restricted, pane.quickRoutes)
                || (mode === "battery" && !pane.batteryRouteAvailable)) return false
        panel.toggle(mode, true)
        return true
    }
    function cycleToday() {
        if (!allowed || !visible) return
        panel.organizerTodaySide = todaySide === "off" ? "right" : todaySide === "right" ? "left" : "off"
    }
    Component {
        id: todayRail
        DesktopTodayPane {
            panel: board.panel
            privacyMode: !board.allowed
            focusControlAvailable: board.todayFocusControlAvailable
            onFocusActionRequested: action => board.applyFocusAction(action)
            configurable: typeof board.panel.organizerTodayCards === "string"
            cardSettings: board.panel.organizerTodayCards ?? ""
            orderConfigurable: typeof board.panel.organizerTodayOrder === "string"
            orderSettings: board.panel.organizerTodayOrder ?? ""
            densityConfigurable: typeof board.panel.organizerTodayDensity === "string"
            densitySettings: board.panel.organizerTodayDensity ?? ""
            onDensityRequested: (desired, snapshot) => {
                if (!board.allowed || !board.todayVisible || !visible || restricted || !editingCards
                        || !densityConfigurable || board.panel.organizerTodayDensity !== snapshot) return
                const next = Today.changeDensity(snapshot, desired)
                if (next !== null) board.panel.organizerTodayDensity = next
            }
            onOrderSettingsRequested: encoded => {
                if (board.allowed && board.todayVisible && orderConfigurable && Today.readOrder(encoded) !== null)
                    board.panel.organizerTodayOrder = encoded
            }
            onCardSettingsRequested: encoded => {
                if (board.allowed && board.todayVisible && Today.readHidden(encoded) !== null)
                    board.panel.organizerTodayCards = encoded
            }
            onShortcutRequested: mode => board.openTodayShortcut(mode)
        }
    }
    onAllowedChanged: if (!allowed) { restoreMenu.close(); cancelReferenceMove(); if (visible) close() }
    onVisibleChanged: if (!visible) { restoreMenu.close(); frontId = ""; draggingId = ""; feedback = ""; cancelReferenceMove() }
    onGroupsChanged: {
        if (!groupIds.includes(frontId)) frontId = ""
        if (!groupIds.includes(draggingId)) draggingId = ""
    }

    function store(next) {
        if (!allowed || !visible || !modelState || !layoutState) return false
        const encoded = Board.encode(next)
        if (encoded === null) return false
        panel.organizerLayout = encoded
        feedback = ""
        return true
    }
    function place(id, x, y) { return isGroupVisible(id) && store(Board.move(layoutState, groupIds, id, metrics, x, y)) }
    function nudge(id, dx, dy) {
        if (!isGroupVisible(id)) return false
        const card = Board.cardGeometry(arrangement, groupIds, id, metrics)
        if (!card) return false
        frontId = id
        return place(id, card.x + dx, card.y + dy)
    }
    function cycleSize(id, size) {
        if (!isGroupVisible(id)) return false
        const next = Board.sizeNames[(Board.sizeNames.indexOf(size) + 1) % Board.sizeNames.length]
        frontId = id
        return store(Board.setSize(layoutState, groupIds, id, next))
    }
    function collapse(id, collapsed) {
        if (!isGroupVisible(id)) return false
        frontId = id
        return store(Board.setCollapsed(layoutState, groupIds, id, collapsed))
    }
    function toggleGroupView(id, current) {
        if (!isGroupVisible(id)) return false
        frontId = id
        return store(Board.setView(layoutState, groupIds, id, current === "grid" ? "list" : "grid"))
    }
    function resetGroup(id) { return isGroupVisible(id) && store(Board.resetGroup(layoutState, groupIds, id)) }
    function resetAll() {
        // Explicit reset is the only way to replace unreadable geometry. Group
        // contents, references and the real desktop are never changed.
        if (allowed && visible && modelState) {
            panel.organizerLayout = Board.encode(Board.resetLayout(layoutState, groupIds))
            frontId = ""
            feedback = Language.text("Pano düzeni sıfırlandı")
        }
    }
    function openItem(groupId, kind, ref) {
        if (!allowed || !visible || moveDraft || !isGroupVisible(groupId)) return
        if (panel.organizerPreviewOnly === true) {
            feedback = Language.text("Bu denemede gerçek dosyalar veya uygulamalar açılmaz.")
            return
        }
        if (panel.openOrganizerReference(groupId, kind, ref)) feedback = ""
        else feedback = Language.text("Başvuru artık erişilemiyor")
    }
    function sizeLabel(size) {
        return Language.text(size === "compact" ? "Küçük" : size === "large" ? "Geniş" : "Orta")
    }

    component HeaderButton: PanelButton {
        iconOnly: true
        iconSize: 14
        Layout.minimumWidth: 26; Layout.preferredWidth: 26; Layout.maximumWidth: 26
        Layout.minimumHeight: 28; Layout.preferredHeight: 28; Layout.maximumHeight: 28
        accent: board.accent
        quiet: true
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Look.inset
        spacing: Look.gap
        RowLayout {
            Layout.fillWidth: true
            spacing: Look.gap
            SymbolIcon {
                name: "grid"; ink: board.accent
                Layout.preferredWidth: 26; Layout.preferredHeight: 26
            }
            ColumnLayout {
                Layout.fillWidth: true; Layout.minimumWidth: 0
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text: Language.text("Masa grupları")
                    color: Look.ink
                    elide: Text.ElideRight
                    font { family: Look.family; pixelSize: Look.headingSize + 2; weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    text: board.groups.length + " · " + Language.text("Grup başlığını sürükle veya ok tuşlarıyla taşı")
                    color: Look.quiet
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    font { family: Look.family; pixelSize: Look.captionSize }
                }
            }
            PanelButton {
                objectName: "boardToday"
                text: Language.text("Bugün") + (board.todaySide === "right" ? " →" : board.todaySide === "left" ? " ←" : "")
                symbol: "calendar"; iconSize: 15
                selected: board.todaySide !== "off"
                enabled: board.allowed
                Accessible.name: Language.text("Bugün paneli: kapalı, sağ veya sol")
                onClicked: board.cycleToday()
            }
            PanelButton {
                objectName: "boardResetAll"
                text: Language.text("Düzeni sıfırla")
                Accessible.description: Language.text("Konum, boyut ve görünümü sıfırla; gizli gruplar değişmez.")
                tipText: Accessible.description
                symbol: "undo"; iconSize: 15
                enabled: board.allowed && !!board.modelState
                onClicked: board.resetAll()
            }
            HeaderButton {
                objectName: "boardClose"
                symbol: "close"; text: Language.text("Kapat")
                onClicked: board.close()
            }
        }
        RowLayout {
            Layout.fillWidth: true; Layout.fillHeight: true; spacing: Look.gap
            Loader {
                id: leftToday
                objectName: "boardTodayRailLeft"
                active: board.todayVisible && board.todaySide === "left"
                visible: active
                Layout.preferredWidth: active ? Math.min(264, board.width * .36) : 0
                Layout.fillHeight: true
                sourceComponent: todayRail
            }
            Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 80
            Layout.minimumHeight: 80
            radius: Look.cardRadius
            color: Qt.tint(Look.ground, Qt.alpha(Look.ink, 0.035))
            border.width: 1
            border.color: Look.hairline
            Flickable {
                id: view
                objectName: "boardViewport"
                anchors.fill: parent
                anchors.margins: 2
                contentWidth: board.metrics.width
                contentHeight: board.metrics.height
                interactive: board.draggingId === "" && !board.referenceDrag
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                Item {
                    width: view.contentWidth
                    height: view.contentHeight
                    Repeater {
                        id: groupRepeater
                        model: board.groups
                        delegate: Rectangle {
                            id: card
                            required property var modelData
                            readonly property string groupId: modelData.id
                            readonly property var geometry: Board.cardGeometry(board.arrangement, board.groupIds, groupId, board.metrics)
                            property real dragStartX: 0
                            property real dragStartY: 0
                            property real previewX: 0
                            property real previewY: 0
                            objectName: "boardGroup-" + groupId
                            visible: board.isGroupVisible(groupId)
                            x: mover.active ? previewX : geometry?.x ?? 12
                            y: mover.active ? previewY : geometry?.y ?? 12
                            width: geometry?.width ?? 240
                            height: geometry?.height ?? 176
                            z: board.frontId === groupId ? 2 : 1
                            radius: Look.cardRadius
                            color: Qt.tint(Look.ground, Look.slab)
                            border.width: board.frontId === groupId || board.referenceDropTarget === groupId ? 2 : 1
                            border.color: board.frontId === groupId || board.referenceDropTarget === groupId ? board.accent : Look.hairline
                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                color: Qt.alpha(board.accent, 0.10)
                                visible: board.referenceDropTarget === card.groupId
                            }
                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: Look.unit
                                spacing: Look.unit
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: false
                                    Layout.minimumHeight: 30
                                    Layout.preferredHeight: 30
                                    Layout.maximumHeight: 30
                                    spacing: 2
                                    Button {
                                        id: handle
                                        objectName: "boardMove-" + card.groupId
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Layout.minimumWidth: 0
                                        text: card.modelData.name
                                        padding: 4
                                        hoverEnabled: true
                                        focusPolicy: Qt.StrongFocus
                                        Accessible.name: Language.text("Grubu taşı") + ": " + text
                                        Accessible.description: Language.text("Ok tuşlarıyla taşı")
                                        onActiveFocusChanged: if (activeFocus) board.frontId = card.groupId
                                        onClicked: board.frontId = card.groupId
                                        HoverHandler { cursorShape: Qt.SizeAllCursor }
                                        background: Rectangle {
                                            radius: Look.smallRadius
                                            color: handle.hovered ? Look.raised : "transparent"
                                            border.width: handle.visualFocus ? 1 : 0
                                            border.color: board.accent
                                        }
                                        contentItem: RowLayout {
                                            spacing: Look.unit
                                            SymbolIcon {
                                                visible: card.geometry?.size !== "compact"
                                                name: "dots"; ink: Look.quiet
                                                Layout.preferredWidth: 12; Layout.preferredHeight: 12
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                Layout.minimumWidth: 0
                                                text: handle.text
                                                textFormat: Text.PlainText
                                                elide: Text.ElideRight
                                                color: Look.ink
                                                font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
                                            }
                                            Text {
                                                visible: card.geometry?.size !== "compact"
                                                text: card.modelData.items.length
                                                color: Look.quiet
                                                font { family: Look.family; pixelSize: Look.captionSize }
                                            }
                                        }
                                        Keys.onPressed: event => {
                                            const step = event.modifiers & Qt.ShiftModifier ? 48 : 16
                                            const dx = event.key === Qt.Key_Left ? -step : event.key === Qt.Key_Right ? step : 0
                                            const dy = event.key === Qt.Key_Up ? -step : event.key === Qt.Key_Down ? step : 0
                                            if (dx || dy) { board.nudge(card.groupId, dx, dy); event.accepted = true }
                                        }
                                        DragHandler {
                                            id: mover
                                            target: null
                                            enabled: card.visible && board.allowed && !!board.layoutState && !board.referenceDrag && !board.moveDraft
                                            onActiveChanged: {
                                                if (active) {
                                                    board.frontId = card.groupId
                                                    board.draggingId = card.groupId
                                                    card.dragStartX = card.geometry.x
                                                    card.dragStartY = card.geometry.y
                                                    card.previewX = card.dragStartX
                                                    card.previewY = card.dragStartY
                                                } else if (board.draggingId === card.groupId) {
                                                    board.draggingId = ""
                                                    board.place(card.groupId, card.previewX, card.previewY)
                                                }
                                            }
                                            onActiveTranslationChanged: if (active) {
                                                card.previewX = Math.max(12, Math.min(board.metrics.width - card.width - 12, card.dragStartX + activeTranslation.x))
                                                card.previewY = Math.max(12, Math.min(board.metrics.height - card.height - 12, card.dragStartY + activeTranslation.y))
                                            }
                                        }
                                    }
                                    HeaderButton {
                                        objectName: "boardView-" + card.groupId
                                        visible: !(card.geometry?.collapsed ?? false)
                                        symbol: card.geometry?.view === "grid" ? "list" : "grid"
                                        text: Language.text(card.geometry?.view === "grid" ? "Liste görünümüne geç" : "Simge görünümüne geç")
                                        Accessible.checkable: true
                                        Accessible.checked: card.geometry?.view === "grid"
                                        enabled: !!board.layoutState
                                        onClicked: board.toggleGroupView(card.groupId, card.geometry.view)
                                    }
                                    HeaderButton {
                                        objectName: "boardSize-" + card.groupId
                                        symbol: "sliders"
                                        text: Language.text("Boyut") + ": " + board.sizeLabel(card.geometry?.size ?? "regular")
                                        enabled: !!board.layoutState
                                        onClicked: board.cycleSize(card.groupId, card.geometry.size)
                                    }
                                    HeaderButton {
                                        objectName: "boardCollapse-" + card.groupId
                                        symbol: card.geometry?.collapsed ? "forward" : "down"
                                        text: Language.text(card.geometry?.collapsed ? "Grubu genişlet" : "Grubu daralt")
                                        Accessible.checkable: true
                                        Accessible.checked: card.geometry?.collapsed ?? false
                                        enabled: !!board.layoutState
                                        onClicked: board.collapse(card.groupId, !card.geometry.collapsed)
                                    }
                                    HeaderButton {
                                        id: hideButton
                                        objectName: "boardHide-" + card.groupId
                                        symbol: "minus"
                                        text: Language.text("Grubu panodan gizle")
                                        Accessible.name: text + ": " + card.modelData.name
                                        enabled: board.visibilityAvailable && card.visible
                                        property var snapshot: null
                                        onPressed: snapshot = board.visibilitySnapshot()
                                        onClicked: {
                                            if (board.setGroupHidden(card.groupId, true, snapshot)) restoreButton.forceActiveFocus(Qt.TabFocusReason)
                                            snapshot = null
                                        }
                                    }
                                    HeaderButton {
                                        objectName: "boardReset-" + card.groupId
                                        symbol: "undo"; text: Language.text("Grup düzenini sıfırla")
                                        enabled: !!board.layoutState
                                        onClicked: board.resetGroup(card.groupId)
                                    }
                                }
                                GridView {
                                    id: contents
                                    objectName: "boardContents-" + card.groupId
                                    readonly property bool gridMode: card.geometry?.view === "grid"
                                    readonly property int columnCount: gridMode ? Math.max(2, Math.floor(width / 84)) : 1
                                    visible: card.visible && !(card.geometry?.collapsed ?? false)
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Layout.minimumHeight: 0
                                    model: visible ? card.modelData.items : []
                                    clip: true
                                    cellWidth: Math.max(1, Math.floor(width / columnCount))
                                    cellHeight: gridMode ? Math.max(66, Look.type(56)) : 36
                                    boundsBehavior: Flickable.StopAtBounds
                                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                                    delegate: Button {
                                        id: reference
                                        required property var modelData
                                        required property int index
                                        objectName: "boardOpen-" + card.groupId + "-" + index
                                        width: Math.max(1, contents.cellWidth - 4)
                                        height: contents.cellHeight - 2
                                        padding: Look.unit
                                        text: modelData.label
                                        enabled: !board.moveDraft
                                        hoverEnabled: true
                                        focusPolicy: Qt.StrongFocus
                                        Accessible.name: Language.text("Aç") + ": " + text
                                        Accessible.description: Language.text(modelData.kind === "app" ? "Uygulama" : modelData.kind === "folder" ? "Klasör" : "Dosya")
                                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                                        onActiveFocusChanged: if (activeFocus) {
                                            board.frontId = card.groupId
                                            contents.positionViewAtIndex(index, GridView.Contain)
                                        }
                                        onClicked: board.openItem(card.groupId, modelData.kind, modelData.ref)
                                        background: Rectangle {
                                            radius: Look.smallRadius
                                            color: reference.hovered || tilePointer.containsMouse ? Look.raised : Qt.alpha(Look.ink, 0.045)
                                            border.width: reference.visualFocus ? 1 : 0
                                            border.color: board.accent
                                        }
                                        contentItem: GridLayout {
                                            columns: contents.gridMode ? 1 : 3
                                            rows: contents.gridMode ? 2 : 1
                                            columnSpacing: Look.gap
                                            rowSpacing: 2
                                            Item {
                                                Layout.row: 0; Layout.column: 0
                                                Layout.alignment: contents.gridMode ? Qt.AlignHCenter : Qt.AlignVCenter
                                                Layout.preferredWidth: contents.gridMode ? 30 : 23
                                                Layout.preferredHeight: contents.gridMode ? 30 : 23
                                                AppIcon {
                                                    visible: reference.modelData.kind === "app"
                                                    anchors.fill: parent
                                                    name: reference.text
                                                }
                                                SymbolIcon {
                                                    visible: reference.modelData.kind !== "app"
                                                    anchors.centerIn: parent
                                                    width: contents.gridMode ? 24 : 17; height: width
                                                    name: reference.modelData.kind === "folder" ? "folder" : "note"
                                                    ink: board.accent
                                                }
                                            }
                                            Text {
                                                Layout.row: contents.gridMode ? 1 : 0
                                                Layout.column: contents.gridMode ? 0 : 1
                                                Layout.fillWidth: true
                                                Layout.minimumWidth: 0
                                                text: reference.text
                                                textFormat: Text.PlainText
                                                elide: contents.gridMode ? Text.ElideMiddle : Text.ElideRight
                                                horizontalAlignment: contents.gridMode ? Text.AlignHCenter : Text.AlignLeft
                                                color: Look.ink
                                                font { family: Look.family; pixelSize: contents.gridMode ? Look.captionSize : Look.bodySize }
                                            }
                                            SymbolIcon {
                                                visible: !contents.gridMode
                                                Layout.row: 0; Layout.column: 2
                                                name: "forward"; ink: Look.quiet
                                                Layout.preferredWidth: 12; Layout.preferredHeight: 12
                                            }
                                        }
                                        // A captured pointer distinguishes a click from a drag.
                                        // The Button itself remains the keyboard/accessibility action.
                                        MouseArea {
                                            id: tilePointer
                                            anchors.fill: parent
                                            z: 2
                                            acceptedButtons: Qt.LeftButton
                                            preventStealing: true
                                            scrollGestureEnabled: false
                                            hoverEnabled: true
                                            property point startPoint: Qt.point(0, 0)
                                            property string pressRaw: ""
                                            property bool moved: false
                                            readonly property int threshold: Math.max(6, Qt.styleHints?.startDragDistance ?? 10)
                                            cursorShape: pressed && moved ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                            function track(point) {
                                                if (!moved && (Math.abs(point.x - startPoint.x) + Math.abs(point.y - startPoint.y) >= threshold)) {
                                                    moved = true
                                                    board.beginReferenceDrag(card.groupId, reference.modelData.kind, reference.modelData.ref, pressRaw)
                                                }
                                                if (moved) board.updateReferenceDrag(point)
                                            }
                                            onPressed: mouse => {
                                                moved = false
                                                pressRaw = board.panel.organizerStore
                                                startPoint = mapToItem(view, mouse.x, mouse.y)
                                                board.frontId = card.groupId
                                            }
                                            onPositionChanged: mouse => { if (pressed) track(mapToItem(view, mouse.x, mouse.y)) }
                                            onReleased: mouse => {
                                                const point = mapToItem(view, mouse.x, mouse.y)
                                                track(point)
                                                if (moved) board.finishReferenceDrag(point)
                                                else if (mouse.x >= 0 && mouse.x < width && mouse.y >= 0 && mouse.y < height
                                                        && pressRaw === board.panel.organizerStore) {
                                                    const groupId = card.groupId, kind = reference.modelData.kind, ref = reference.modelData.ref
                                                    reference.forceActiveFocus(Qt.MouseFocusReason)
                                                    board.openItem(groupId, kind, ref)
                                                }
                                                pressRaw = ""
                                            }
                                            onCanceled: { moved = true; pressRaw = ""; board.clearReferenceDrag() }
                                        }
                                        PanelToolTip { parent: reference; text: reference.text; visible: (reference.hovered || tilePointer.containsMouse) && !tilePointer.pressed && !board.referenceDrag && !board.moveDraft }
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: contents.count === 0
                                        text: Language.text("Bu grup boş.")
                                        color: Look.quiet
                                        font.pixelSize: Look.captionSize
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Text {
                anchors.centerIn: parent
                width: Math.max(0, parent.width - 24)
                visible: board.groups.length === 0 || board.hiddenGroupIds.length === board.groups.length
                horizontalAlignment: Text.AlignHCenter
                text: Language.text(board.groups.length === 0 ? "İlk grubunu oluştur." : "Tüm gruplar gizli. Aşağıdan geri getir.")
                wrapMode: Text.WordWrap
                color: Look.quiet
                font { family: Look.family; pixelSize: Look.bodySize }
            }
            }
            Loader {
                id: rightToday
                objectName: "boardTodayRailRight"
                active: board.todayVisible && board.todaySide === "right"
                visible: active
                Layout.preferredWidth: active ? Math.min(264, board.width * .36) : 0
                Layout.fillHeight: true
                sourceComponent: todayRail
            }
        }
        PanelCard {
            objectName: "boardMoveReview"
            Layout.fillWidth: true
            visible: board.moveFresh
            implicitHeight: reviewBody.implicitHeight + 2 * Look.inset
            ColumnLayout {
                id: reviewBody
                anchors.fill: parent
                anchors.margins: Look.inset
                spacing: Look.unit
                Text {
                    Layout.fillWidth: true
                    text: Language.text("Başvuru taşıma önizlemesi")
                    color: Look.ink
                    font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
                }
                Text {
                    objectName: "boardMoveReviewLabel"
                    Layout.fillWidth: true
                    text: board.moveFresh ? board.moveDraft.label + " · " + board.moveDraft.sourceName + " → " + board.moveDraft.targetName : ""
                    textFormat: Text.PlainText; wrapMode: Text.Wrap
                    color: Look.ink
                    font { family: Look.family; pixelSize: Look.bodySize }
                }
                Text {
                    Layout.fillWidth: true
                    text: Language.text("Yalnızca grup başvurusu değişir; dosyalar taşınmaz.")
                    textFormat: Text.PlainText; wrapMode: Text.WordWrap
                    color: Look.quiet
                    font { family: Look.family; pixelSize: Look.captionSize }
                }
                RowLayout {
                    Layout.fillWidth: true
                    PanelButton {
                        id: reviewCancel
                        objectName: "boardMoveCancel"
                        text: Language.text("Vazgeç"); symbol: "back"
                        Layout.preferredHeight: Look.controlHeight
                        onClicked: board.cancelReferenceMove()
                    }
                    Item { Layout.fillWidth: true }
                    PanelButton {
                        objectName: "boardMoveApply"
                        text: Language.text("Başvuruyu taşı"); symbol: "forward"
                        Layout.preferredHeight: Look.controlHeight
                        enabled: board.moveFresh; selected: enabled
                        onClicked: board.applyReferenceMove()
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: 28
            spacing: Look.gap
            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: board.feedback || (board.todaySide !== "off" && !board.todayVisible ? Language.text("Bugün paneli için pencereyi genişlet.") : Language.text(board.layoutState ? board.referenceMoveAvailable ? "Başvuruyu gruplar arasında sürükle · dosyalar taşınmaz" : "Yalnızca başvurular · dosyalar taşınmaz"
                    : "Düzen okunamadı; varsayılan görünüm gösteriliyor"))
                color: Look.quiet
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font { family: Look.family; pixelSize: Look.captionSize }
            }
            PanelButton {
                id: restoreButton
                objectName: "boardRestoreHidden"
                text: Language.text("Gizli gruplar (%1)").arg(board.hiddenGroupIds.length)
                symbol: "grid"; iconSize: 14
                visible: board.hiddenGroupIds.length > 0
                enabled: board.visibilityAvailable
                Layout.preferredHeight: 28
                onClicked: {
                    restoreMenu.snapshot = board.visibilitySnapshot()
                    restoreMenu.popup(restoreButton, restoreButton.width - restoreMenu.width, -restoreMenu.height)
                }
                PanelMenu {
                    id: restoreMenu
                    objectName: "boardHiddenMenu"
                    width: 230
                    height: Math.min(implicitHeight, Math.max(100, board.height - 48))
                    property var snapshot: null
                    onClosed: snapshot = null
                    Instantiator {
                        model: board.groups.filter(group => board.hiddenGroupIds.includes(group.id))
                        delegate: PanelMenuItem {
                            required property var modelData
                            objectName: "boardRestore-" + modelData.id
                            text: modelData.name
                            Accessible.name: Language.text("Grubu göster") + ": " + text
                            enabled: board.visibilityFresh(restoreMenu.snapshot)
                            onTriggered: board.setGroupHidden(modelData.id, false, restoreMenu.snapshot)
                        }
                        onObjectAdded: (index, object) => restoreMenu.insertItem(index, object)
                        onObjectRemoved: (index, object) => restoreMenu.removeItem(object)
                    }
                    PanelMenuItem {
                        objectName: "boardRestoreAll"
                        text: Language.text("Tüm grupları göster")
                        enabled: board.visibilityFresh(restoreMenu.snapshot)
                        onTriggered: board.restoreHiddenGroups(restoreMenu.snapshot)
                    }
                }
            }
        }
    }
}
