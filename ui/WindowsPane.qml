import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: pane
    required property var panel
    readonly property var api: panel.layouts
    readonly property var menu: api.windowMenu
    readonly property var desktops: menu.desktops ?? []
    readonly property var outputs: menu.outputs ?? []
    readonly property var groupIds: panel.transientWindowGroup ?? []
    // The list can be reordered by the backend's periodic refresh. Keep a
    // unique live ID, never a positional index, as the actionable selection.
    readonly property var liveWindowIndex: {
        const map = new Map()
        for (const window of menu.windows ?? []) {
            const id = window?.id
            if (typeof id !== "string" || !id) continue
            map.set(id, map.has(id) ? null : window)
        }
        return map
    }
    readonly property var liveGroup: groupIds.filter(id => !!liveWindow(id))
    readonly property bool tilePresetOnly: api.tilePresetPreviewOnly === true && typeof api.previewTilePreset === "function"
    readonly property bool tileSupported: !tilePresetOnly && typeof api.previewTile === "function"
    readonly property string tileOutput: tilePresetOnly ? panel.outputName : (outputs.find(output => output.current)?.id ?? "")
    readonly property var tileCandidates: tileOutput ? (menu.windows ?? []).filter(window =>
        window.output === tileOutput && window.tileable === true && window.isCurrent === true && !window.minimized && !window.fullscreen) : []
    onTileCandidatesChanged: {
        if (tileSupported && tileDialog.visible && tileDialog.ids.some(id => !tileCandidates.some(window => window.id === id)))
            tileDialog.choose(tileDialog.ids.filter(id => tileCandidates.some(window => window.id === id)))
    }
    property string selectedWindowId: ""
    property bool selectionLost: false
    property bool queryResetPending: false
    property bool showFilterHelp: false
    property string actionWindowId: ""
    property string actionFingerprint: ""
    readonly property var actionWindow: liveWindow(actionWindowId)
    readonly property var results: filterWindows(menu.windows ?? [], search.text, lookupApp)
    readonly property int selectedIndex: resultIndex(selectedWindowId)
    onResultsChanged: reconcileSelection()
    onSelectedIndexChanged: Qt.callLater(syncGrid)
    onMenuChanged: if (windowActions && windowActions.visible && currentActionFingerprint() !== actionFingerprint) windowActions.close()
    onActionWindowChanged: if (windowActions && windowActions.visible && !actionWindow) windowActions.close()
    spacing: 9

    function tilePresets(count) {
        if (count === 2) return [{id:"halves", label:Language.text("Yan yana")}, {id:"stacked", label:Language.text("Alt alta")}, {id:"wide", label:Language.text("Geniş + dar")}]
        if (count === 3) return [{id:"thirds", label:Language.text("Üç sütun")}, {id:"main", label:Language.text("Ana pencere + iki") }]
        if (count === 4) return [{id:"grid", label:Language.text("Dört bölme")}]
        return []
    }

    function normalized(value) {
        return String(value ?? "").toLowerCase().replace(/ı/g, "i")
            .normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    }

    function lookupApp(window) {
        return typeof desktop.windowApp === "function"
            ? desktop.windowApp(window.desktopId ?? "", window.app ?? "") : ({})
    }

    function filterWindows(windows, query, appForWindow) {
        const terms = []
        const pattern = /(?:(app|uygulama|desktop|masaustu|title|baslik|output|ekran):)?(?:"([^"]*)"|([^\s"]+))/g
        const normalizedQuery = normalized(query)
        let match
        while ((match = pattern.exec(normalizedQuery)) !== null) {
            const value = match[2] ?? match[3]
            if (value)
                terms.push({ field: match[1], value })
        }
        if (!terms.length)
            return windows
        return windows.filter(window => {
            const app = appForWindow(window) ?? {}
            const fields = {
                app: normalized([app.name, window.app, window.desktopId].join(" ")),
                desktop: normalized(window.desktop),
                title: normalized(window.title),
                output: normalized(window.output)
            }
            return terms.every(term => {
                switch (term.field) {
                case "app": case "uygulama": return fields.app.includes(term.value)
                case "desktop": case "masaustu": return fields.desktop.includes(term.value)
                case "title": case "baslik": return fields.title.includes(term.value)
                case "output": case "ekran": return fields.output.includes(term.value)
                default: return Object.values(fields).some(text => text.includes(term.value))
                }
            })
        })
    }

    function caption(english, turkish) {
        return Qt.uiLanguage === "en" ? english : turkish
    }

    function groupToggle(ids, id) {
        return ids.includes(id) ? ids.filter(entry => entry !== id)
            : ids.length < 8 ? ids.concat(id) : ids
    }

    function moveTargets(window, outputs, desktops) {
        return [...outputs.filter(output => output.id !== window.output && output.name !== window.output)
                    .map(output => ({ kind: "output", id: output.id, label: output.name })),
                ...desktops.map(desktop => ({ kind: "desktop", id: desktop.id, label: desktop.name })),
                { kind: "half", id: "left", label: "" },
                { kind: "half", id: "right", label: "" }]
    }

    function liveWindow(id) {
        return typeof id === "string" && id ? liveWindowIndex.get(id) ?? null : null
    }
    function resultIndex(id) {
        return liveWindow(id) ? results.findIndex(window => window.id === id) : -1
    }
    function syncGrid() {
        if (!windows) return
        const at = selectedIndex
        if (at >= windows.count) return
        if (windows.currentIndex !== at) {
            windows.currentIndex = at
            if (at >= 0) windows.positionViewAtIndex(at, GridView.Contain)
        }
    }
    function selectIndex(index) {
        const row = index >= 0 && index < results.length ? results[index] : null
        if (!row || !liveWindow(row.id)) return false
        selectedWindowId = row.id
        selectionLost = false
        if (windows && index < windows.count) {
            windows.currentIndex = index
            windows.positionViewAtIndex(index, GridView.Contain)
        }
        Qt.callLater(syncGrid)
        return true
    }
    function firstSelection(reverse = false) {
        selectionLost = false
        const start = reverse ? results.length - 1 : 0
        for (let step = 0; step < results.length; step++)
            if (selectIndex(start + (reverse ? -step : step))) return
        selectedWindowId = ""
        Qt.callLater(syncGrid)
    }
    function finishQuerySelection() {
        if (!queryResetPending) return
        queryResetPending = false
        firstSelection()
    }
    function reconcileSelection() {
        if (queryResetPending) finishQuerySelection()
        else if (selectedWindowId && resultIndex(selectedWindowId) < 0) {
            // Do not silently select the neighbor after a close or ambiguous
            // update. The next deliberate navigation/search chooses again.
            selectedWindowId = ""
            selectionLost = true
        } else if (!selectedWindowId && !selectionLost) firstSelection()
        Qt.callLater(syncGrid)
    }
    function currentActionFingerprint() {
        const window = liveWindow(actionWindowId)
        return window ? JSON.stringify([window.id, window.output ?? "",
            (menu.outputs ?? []).map(output => [output.id, output.name]),
            (menu.desktops ?? []).map(desktop => [desktop.id, desktop.name])]) : ""
    }
    function openWindowActions(window) {
        const at = window ? resultIndex(window.id) : -1
        if (!api.available || api.busy || at < 0 || (window.canMove === false && typeof api.focusWindowGroup !== "function")) return
        selectIndex(at)
        actionWindowId = window.id
        actionFingerprint = currentActionFingerprint()
        windowActions.open()
    }
    function focusSearch() { search.forceActiveFocus() }
    function jump(event) {
        const index = event.key - Qt.Key_1
        if (event.modifiers !== Qt.AltModifier || index < 0 || index > 8 || index >= results.length) return false
        event.accepted = true
        if (!event.isAutoRepeat) activateIndex(index)
        return true
    }
    function activateWindow(id) {
        if (api.available && !api.busy && resultIndex(id) >= 0 && liveWindow(id)?.canFocus !== false) api.focusWindow(id, panel.outputName)
    }
    function activateIndex(index) {
        if (selectIndex(index)) activateWindow(selectedWindowId)
    }
    function activateSelected() {
        finishQuerySelection()
        if (!selectedWindowId && !selectionLost) firstSelection()
        activateWindow(selectedWindowId)
    }
    function navigate(key) {
        const at = selectedIndex
        if (key === Qt.Key_Home || key === Qt.Key_End) { firstSelection(key === Qt.Key_End); return }
        if (key === Qt.Key_Up && at < windows.columnCount) { focusSearch(); return }
        if (at < 0) { firstSelection(); return }
        const delta = key === Qt.Key_Right ? 1 : key === Qt.Key_Left ? -1
            : key === Qt.Key_Down ? windows.columnCount : -windows.columnCount
        for (let next = at + delta; next >= 0 && next < results.length; next += delta)
            if (selectIndex(next)) return
    }

    Component.onCompleted: { firstSelection(); api.refreshWindows(panel.outputName) }
    Timer {
        interval: 1800
        repeat: true
        running: pane.api.available && pane.visible
        onTriggered: pane.api.refreshWindows(pane.panel.outputName)
    }
    Connections {
        target: pane.api
        function onWindowNavigationCompleted(action, success) {
            if (success && action === "apply-tile" && tileDialog.visible) tileDialog.close()
            if (success && (action === "focus-window" || action === "focus-window-group") && pane.panel.mode === "windows")
                pane.panel.mode = ""
        }
    }

    SectionHeading {
        panel: pane.panel
        title: Language.text("Pencereler")
        Layout.fillWidth: true
        PanelButton {
            objectName: "tileOpen"
            visible: (pane.tileSupported || pane.tilePresetOnly) && !pane.panel.safeMode && !pane.panel.presentationMode
            enabled: pane.api.available && !pane.api.busy && (pane.tilePresetOnly || pane.tileCandidates.length >= 2 || pane.api.canUndoTile === true)
            Layout.preferredHeight: 28
            iconOnly: pane.width < 500 || pane.groupIds.length > 0
            symbol: "layouts"
            iconSize: 15
            hasIndicator: pane.api.canUndoTile === true
            text: Language.text(pane.tilePresetOnly ? "Döşeme örnekleri" : "Pencereleri döşe")
            onClicked: tileDialog.open()
        }
        PanelButton {
            Layout.preferredHeight: 28
            visible: typeof pane.api.focusWindowGroup === "function"
            enabled: pane.api.available && !pane.api.busy && pane.liveGroup.length >= 2
            text: pane.caption("Raise group", "Grubu öne getir") + " (" + pane.liveGroup.length + ")"
            onClicked: pane.api.focusWindowGroup(pane.liveGroup, pane.panel.outputName)
        }
        PanelButton {
            Layout.preferredHeight: 28
            visible: pane.groupIds.length > 0
            text: pane.caption("Clear group", "Grubu temizle")
            onClicked: pane.panel.transientWindowGroup = []
        }
    }

    Connections {
        target: pane.panel
        function onPresentationModeChanged() { if (pane.panel.presentationMode) tileDialog.close() }
    }
    Component.onDestruction: if (tileDialog.visible && pane.tileSupported) pane.api.cancelTilePreview?.()

    Dialog {
        id: tileDialog
        anchors.centerIn: Overlay.overlay
        width: Math.min(432, pane.width)
        height: Math.min(410, Math.max(320, pane.height))
        modal: true
        padding: Look.inset
        title: Language.text(pane.tilePresetOnly ? "Döşeme örnekleri" : "Pencere döşeme planı")
        header: Item {
            implicitHeight: 36
            Text {
                anchors { fill: parent; leftMargin: Look.inset; rightMargin: Look.inset }
                verticalAlignment: Text.AlignVCenter
                text: tileDialog.title; textFormat: Text.PlainText; elide: Text.ElideRight
                color: Look.ink
                font { family: Look.family; pixelSize: Look.headingSize; weight: Font.DemiBold }
            }
        }
        background: PanelCard { radius: Look.outer(12); border.color: Qt.alpha(Look.ink, .16); border.width: 1 }
        property var ids: []
        property string preset: "halves"
        property var example: ({})
        readonly property var preview: pane.tileSupported ? (pane.api.tilePreview ?? ({})) : example
        readonly property bool planned: pane.tileSupported && !!preview.token
        readonly property var presets: pane.tilePresetOnly ? [...pane.tilePresets(2), ...pane.tilePresets(3), ...pane.tilePresets(4)] : pane.tilePresets(ids.length)
        function choose(selection) {
            if (pane.tileSupported) pane.api.cancelTilePreview?.()
            ids = selection
            const options = pane.tilePresetOnly ? presets : pane.tilePresets(selection.length)
            if (!options.some(option => option.id === preset)) preset = options[0]?.id ?? ""
        }
        function toggle(id) {
            choose(ids.includes(id) ? ids.filter(entry => entry !== id) : ids.length < 4 ? ids.concat(id) : ids)
        }
        function updateExample() {
            if (pane.tilePresetOnly)
                example = pane.api.previewTilePreset(preset, pane.tileOutput, Look.get("snapGap")) ?? ({})
        }
        onOpened: { choose([]); updateExample() }
        onClosed: { choose([]); example = ({}) }
        onPresetChanged: if (visible) updateExample()
        Connections {
            target: pane
            function onTileOutputChanged() { if (tileDialog.visible) tileDialog.updateExample() }
        }
        Connections {
            target: pane.tilePresetOnly ? pane.api : null
            ignoreUnknownSignals: true
            function onPanelOutputsChanged() { if (tileDialog.visible) tileDialog.updateExample() }
        }
        contentItem: ColumnLayout {
            spacing: Look.gap
            Label {
                Layout.fillWidth: true
                visible: !tileDialog.planned
                text: pane.tilePresetOnly ? Language.text("Yalnız önizleme · Bu platformda güvenli toplu yerleştirme ve geri alma henüz desteklenmiyor.")
                    : Language.text("Bu ekran: %1 · 2–4 görünür, serbest pencereyi sırayla seç.").arg(pane.tileOutput || "—")
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                color: Look.quiet
                font.pixelSize: Look.captionSize
            }
            ListView {
                objectName: "tileCandidates"
                id: tileList
                visible: !pane.tilePresetOnly && !tileDialog.planned
                Layout.fillHeight: true
                Layout.fillWidth: true
                Layout.minimumHeight: 64
                clip: true
                spacing: Look.unit
                model: pane.tileCandidates
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: CheckBox {
                    id: candidate
                    required property var modelData
                    required property int index
                    readonly property int rank: tileDialog.ids.indexOf(modelData.id)
                    objectName: "tileWindow" + index
                    width: tileList.width - 8
                    height: 30
                    checked: rank >= 0
                    enabled: !pane.api.busy && (checked || tileDialog.ids.length < 4)
                    text: modelData.title || modelData.app
                    Accessible.name: text
                    Accessible.description: checked ? Language.text("Sıra %1").arg(rank + 1) : ""
                    onClicked: tileDialog.toggle(modelData.id)
                    background: PanelCard { lit: candidate.checked; hovered: candidate.hovered; focused: candidate.activeFocus }
                    indicator: Rectangle {
                        x: Look.gap; anchors.verticalCenter: parent.verticalCenter
                        width: 20; height: width; radius: Look.smallRadius
                        color: candidate.checked ? pane.panel.accent : Look.raised
                        Text { objectName: "tileRank" + candidate.index; anchors.centerIn: parent; text: candidate.checked ? String(candidate.rank + 1) : "＋"; color: candidate.checked ? Look.foregroundFor(pane.panel.accent) : Look.quiet; font.pixelSize: Look.captionSize }
                    }
                    contentItem: Text {
                        leftPadding: 34; rightPadding: Look.gap
                        text: candidate.text; textFormat: Text.PlainText; elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter; color: Look.ink
                        font { family: Look.family; pixelSize: Look.bodySize }
                    }
                }
            }
            PanelComboBox {
                objectName: "tilePreset"
                visible: !tileDialog.planned && tileDialog.presets.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Look.controlHeight
                model: tileDialog.presets
                textRole: "label"
                currentIndex: tileDialog.presets.findIndex(option => option.id === tileDialog.preset)
                Accessible.name: Language.text("Pencere düzeni")
                enabled: !pane.api.busy
                onActivated: {
                    if (pane.tileSupported) pane.api.cancelTilePreview?.()
                    tileDialog.preset = tileDialog.presets[currentIndex]?.id ?? ""
                }
            }
            Label {
                Layout.fillWidth: true
                visible: tileDialog.planned || pane.tilePresetOnly
                text: Language.text(pane.tilePresetOnly ? "Örnek düzen · %1" : "Seçili pencereler · %1").arg(tileDialog.preview.output || pane.tileOutput || "—")
                textFormat: Text.PlainText; elide: Text.ElideRight
                color: Look.ink
                font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
            }
            PanelCard {
                objectName: "tilePlanVisual"
                id: tileVisual
                visible: tileDialog.planned || pane.tilePresetOnly
                Layout.fillHeight: true
                Layout.fillWidth: true
                Layout.minimumHeight: 96
                Item {
                    id: drawing
                    anchors.centerIn: parent
                    readonly property real aspect: Math.max(.5, Math.min(5, tileDialog.preview.aspect || 1.8))
                    width: Math.max(1, Math.min(parent.width - 2 * Look.gap, (parent.height - 2 * Look.gap) * aspect))
                    height: width / aspect
                    Rectangle { anchors.fill: parent; color: Look.ground; border.color: Qt.alpha(Look.ink, .18); radius: Look.smallRadius }
                    Repeater {
                        model: tileDialog.preview.rows ?? []
                        delegate: Rectangle {
                            id: zone
                            required property var modelData
                            x: drawing.width * modelData.x + 1
                            y: drawing.height * modelData.y + 1
                            width: Math.max(0, drawing.width * modelData.width - 2)
                            height: Math.max(0, drawing.height * modelData.height - 2)
                            radius: Math.min(Look.smallRadius, width / 4, height / 4)
                            color: Qt.alpha(pane.panel.accent, .18)
                            border.color: Qt.alpha(pane.panel.accent, .72)
                            ColumnLayout {
                                anchors { fill: parent; margins: Math.min(Look.gap, parent.width / 8) }
                                spacing: 1
                                Item { Layout.fillHeight: true }
                                Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: String(zone.modelData.index); color: Look.ink; font.pixelSize: Look.bodySize; font.weight: Font.Bold }
                                Text { Layout.fillWidth: true; visible: zone.height >= 38 && zone.width >= 44; horizontalAlignment: Text.AlignHCenter; text: zone.modelData.title || ""; textFormat: Text.PlainText; elide: Text.ElideRight; color: Look.ink; font.pixelSize: Look.type(10) }
                                Item { Layout.fillHeight: true }
                            }
                            Accessible.name: Language.text("Sıra %1").arg(modelData.index) + (modelData.title ? " · " + modelData.title : "")
                        }
                    }
                }
            }
            Label {
                Layout.fillWidth: true
                visible: tileDialog.planned || pane.tilePresetOnly
                text: pane.tilePresetOnly
                    ? Language.text(tileDialog.preview.previewOnly ? "Bu örnek hiçbir pencereyi değiştirmez." : "Bu ekran için örnek düzen hesaplanamadı.")
                    : Language.text("Yalnız seçilen pencerelerin boyutu ve konumu değişir; diğerleri ve masaüstleri korunur.")
                wrapMode: Text.WordWrap; color: Look.quiet; font.pixelSize: Look.captionSize
            }
            Label {
                Layout.fillWidth: true
                visible: !!pane.api.windowStatus
                text: pane.api.windowStatus || ""
                textFormat: Text.PlainText; wrapMode: Text.WordWrap; color: Look.quiet; font.pixelSize: Look.captionSize
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Look.gap
                PanelButton {
                    objectName: "tileUndoButton"
                    visible: pane.tileSupported && pane.api.canUndoTile === true && !tileDialog.planned
                    enabled: !pane.api.busy
                    iconOnly: true; symbol: "refresh"; iconSize: 14
                    text: Language.text("Son döşemeyi geri al")
                    Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
                    onClicked: pane.api.undoLastTile()
                }
                PanelButton {
                    text: Language.text("Kapat")
                    Layout.preferredHeight: Look.controlHeight
                    onClicked: tileDialog.close()
                }
                PanelButton {
                    objectName: "tilePreviewButton"
                    visible: pane.tileSupported
                    Layout.fillWidth: true
                    Layout.preferredHeight: Look.controlHeight
                    enabled: !pane.api.busy && (tileDialog.planned || tileDialog.presets.length > 0)
                    text: tileDialog.planned ? Language.text("Seçimi değiştir") : Language.text("Önizle")
                    selected: !tileDialog.planned
                    onClicked: tileDialog.planned ? pane.api.cancelTilePreview() :
                        pane.api.previewTile(tileDialog.ids, tileDialog.preset, pane.tileOutput, Look.get("snapGap"))
                }
                PanelButton {
                    objectName: "tileApplyButton"
                    visible: tileDialog.planned
                    enabled: !pane.api.busy && !pane.panel.presentationMode
                    Layout.preferredHeight: Look.controlHeight
                    selected: true; text: Language.text("Uygula")
                    onClicked: pane.api.applyPreviewedTile(tileDialog.preview.token)
                }
            }
        }
    }

    ListView {
        id: desktopList
        Layout.fillWidth: true
        Layout.preferredHeight: 34
        visible: count > 0
        orientation: ListView.Horizontal
        clip: true
        spacing: 5
        model: pane.desktops
        boundsBehavior: Flickable.StopAtBounds
        delegate: Button {
            id: selector
            required property var modelData
            required property int index
            objectName: "virtualDesktop" + index
            height: 30
            width: Math.min(134, caption.implicitWidth + 20)
            text: modelData.name || String(index + 1)
            padding: 0
            leftPadding: 10
            rightPadding: 10
            hoverEnabled: true
            enabled: pane.api.available && !pane.api.busy
            Accessible.name: text
            Accessible.description: modelData.current ? Language.text("Etkin masaüstü") : ""
            onClicked: pane.api.switchDesktop(modelData.id, pane.panel.outputName)
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            background: PanelCard { radius: Look.smallRadius; lit: selector.modelData.current === true; hovered: selector.hovered; focused: selector.activeFocus }
            contentItem: Text {
                id: caption
                text: selector.text
                textFormat: Text.PlainText
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: selector.modelData.current ? pane.panel.ink : pane.panel.muted
                font { family: pane.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Look.unit
        PanelTextField {
            id: search
            objectName: "windowSearch"
            Layout.fillWidth: true
            Layout.preferredHeight: 35
            leftPadding: 32
            placeholderText: Language.text("Açık pencerelerde ara")
            Accessible.name: placeholderText
            Accessible.description: Qt.uiLanguage === "en"
                ? 'Filters: app:kate desktop:"Work Space" output:DP-1'
                : 'Filtreler: uygulama:kate masaüstü:"Çalışma Alanı" ekran:DP-1'
            ToolTip.visible: hovered && !activeFocus
            ToolTip.text: Accessible.description
            placeholderTextColor: pane.panel.muted
            color: pane.panel.ink
            selectByMouse: true
            enabled: pane.api.available
            font { family: pane.panel.typeface; pixelSize: Look.bodySize }
            onTextChanged: {
                pane.queryResetPending = true
                pane.selectedWindowId = ""
                pane.selectionLost = false
                Qt.callLater(pane.finishQuerySelection)
            }
            Keys.onPressed: event => { pane.jump(event) }
            onAccepted: pane.activateSelected()
            Keys.onDownPressed: event => {
                if (windows.count > 0) {
                    pane.finishQuerySelection()
                    if (pane.selectedIndex < 0) pane.firstSelection()
                    windows.forceActiveFocus()
                } else event.accepted = false
            }
            Keys.onEscapePressed: event => {
                if (text) clear()
                else event.accepted = false
            }
            SymbolIcon {
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 14; height: 14
                name: "search"
            }
        }
        PanelButton {
            objectName: "windowSearchClear"
            visible: search.text !== ""
            Layout.preferredWidth: Look.controlHeight
            Layout.preferredHeight: 35
            iconOnly: true; symbol: "close"; text: Language.text("Aramayı temizle")
            enabled: pane.api.available
            onClicked: { search.clear(); pane.focusSearch() }
        }
        PanelButton {
            objectName: "windowFilterHelpButton"
            Layout.preferredWidth: Look.controlHeight
            Layout.preferredHeight: 35
            iconOnly: true; symbol: "sliders"; text: Language.text("Filtre örnekleri")
            selected: pane.showFilterHelp
            Accessible.checkable: true
            Accessible.checked: selected
            onClicked: pane.showFilterHelp = !pane.showFilterHelp
        }
    }
    Text {
        objectName: "windowFilterHint"
        Layout.fillWidth: true
        visible: pane.showFilterHelp
        text: search.Accessible.description
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: Look.quiet
        font { family: pane.panel.typeface; pixelSize: Look.captionSize }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Look.unit
        Text {
            objectName: "windowResultCount"
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: pane.selectionLost ? Language.text("Seçim artık geçerli değil · yeniden seç")
                : Language.text("%1 / %2 pencere").arg(pane.results.length).arg((pane.menu.windows ?? []).length)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: pane.selectionLost ? Look.ink : Look.quiet
            font { family: pane.panel.typeface; pixelSize: Look.captionSize }
        }
        Text {
            visible: pane.width >= 350
            text: "↑↓←→ · Enter · Alt+1–9"
            color: Look.quiet
            font { family: pane.panel.typeface; pixelSize: Look.type(10) }
        }
    }

    GridView {
        id: windows
        objectName: "windowSearchResults"
        Layout.fillWidth: true
        Layout.fillHeight: true
        model: pane.results
        readonly property int columnCount: Math.max(1, Math.floor(width / 165))
        cellWidth: width / columnCount
        cellHeight: 123
        clip: true
        keyNavigationEnabled: false
        currentIndex: -1
        onCountChanged: Qt.callLater(pane.syncGrid)
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        Keys.onReturnPressed: pane.activateSelected()
        Keys.onEnterPressed: pane.activateSelected()
        Keys.onPressed: event => {
            if (pane.jump(event)) return
            if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Home, Qt.Key_End].includes(event.key)) {
                pane.navigate(event.key)
                event.accepted = true
                return
            }
            const selected = pane.liveWindow(pane.selectedWindowId)
            if (!selected || pane.selectedIndex < 0) return
            if (event.key === Qt.Key_Delete && !event.modifiers && typeof pane.api.closeWindow === "function") {
                event.accepted = true
                if (!event.isAutoRepeat && pane.api.available && !pane.api.busy && selected.canClose !== false)
                    pane.api.closeWindow(selected.id, pane.panel.outputName)
                return
            }
            if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
                pane.openWindowActions(selected)
                event.accepted = true
            }
        }

        Popup {
            id: windowActions
            parent: windows
            width: Math.min(340, windows.width)
            height: Math.min(windows.height, actionList.contentHeight + topPadding + bottomPadding)
            x: Math.max(0, (windows.width - width) / 2)
            y: Math.max(0, (windows.height - height) / 2)
            focus: true
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            onOpened: {
                actionList.positionViewAtBeginning()
                actionList.currentIndex = actionList.count ? 0 : -1
                actionList.forceActiveFocus()
            }
            onClosed: {
                pane.actionWindowId = ""
                pane.actionFingerprint = ""
                if (pane.visible && pane.panel.mode === "windows") windows.forceActiveFocus()
            }
            contentItem: ListView {
                id: actionList
                objectName: "windowActionList"
                clip: true
                spacing: 3
                keyNavigationEnabled: true
                keyNavigationWraps: true
                Keys.onReturnPressed: currentItem?.click()
                Keys.onEnterPressed: currentItem?.click()
                Keys.onEscapePressed: windowActions.close()
                model: pane.actionWindow ? [
                    ...(typeof pane.api.focusWindowGroup === "function"
                        ? [{ kind: "group", id: pane.actionWindow.id, label: "" }] : []),
                    ...(typeof pane.api.moveWindow === "function" && pane.actionWindow.canMove !== false
                        ? pane.moveTargets(pane.actionWindow, pane.outputs, pane.desktops) : [])
                ] : []
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: ItemDelegate {
                    required property var modelData
                    width: actionList.width
                    highlighted: ListView.isCurrentItem
                    enabled: pane.api.available && !pane.api.busy
                        && (modelData.kind !== "group" || pane.liveGroup.length < 8
                            || pane.liveGroup.includes(modelData.id))
                    text: {
                        switch (modelData.kind) {
                        case "group": return pane.liveGroup.includes(modelData.id)
                            ? pane.caption("Remove from group", "Gruptan çıkar")
                            : pane.caption("Add to group", "Gruba ekle")
                        case "output": return pane.caption("Move to screen: ", "Ekrana taşı: ") + modelData.label
                        case "desktop": return pane.caption("Move to desktop: ", "Masaüstüne taşı: ") + modelData.label
                        default: return modelData.id === "left"
                            ? pane.caption("Snap to left half", "Sol yarıya yerleştir")
                            : pane.caption("Snap to right half", "Sağ yarıya yerleştir")
                        }
                    }
                    onClicked: {
                        if (!pane.api.available || pane.api.busy || !pane.actionWindow
                            || pane.currentActionFingerprint() !== pane.actionFingerprint) {
                            windowActions.close()
                            return
                        }
                        if (modelData.kind === "group")
                            pane.panel.transientWindowGroup = pane.groupToggle(pane.liveGroup, modelData.id)
                        else
                            pane.api.moveWindow(pane.actionWindow.id, modelData.kind, modelData.id)
                        windowActions.close()
                    }
                }
            }
        }

        delegate: ItemDelegate {
            id: row
            required property var modelData
            required property int index
            readonly property var appEntry: pane.lookupApp(modelData)
            width: GridView.view.cellWidth - 5
            height: 118
            text: modelData.title || appEntry.name || modelData.app
            enabled: pane.api.available && !pane.api.busy && !!pane.liveWindow(modelData.id)
            hoverEnabled: true
            highlighted: row.modelData.id === pane.selectedWindowId
            Accessible.name: text
            Accessible.description: [modelData.desktop, modelData.output,
                                     pane.caption("Shift+F10 for window actions", "Pencere işlemleri için Shift+F10"),
                                     modelData.minimized ? Language.text("Küçültülmüş") : "",
                                     previewFrame.hasPreview ? "" : Language.text("Önizleme yok")].filter(Boolean).join(" · ")
            onClicked: {
                const at = pane.resultIndex(modelData.id)
                if (at >= 0) pane.activateIndex(at)
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: pane.openWindowActions(row.modelData)
            }
            background: PanelCard { radius: Look.corner(10); hovered: row.hovered; lit: row.highlighted; pressed: row.down; focused: row.highlighted && windows.activeFocus }
            contentItem: ColumnLayout {
                spacing: Look.gap
                Rectangle {
                    id: previewFrame
                    Layout.fillWidth: true
                    Layout.preferredHeight: 60
                    radius: 6
                    color: "#18eeeae5"
                    Rectangle {
                        visible: row.index < 9 && row.enabled
                        anchors { top: parent.top; right: parent.right; margins: 3 }
                        z: 1
                        color: Look.ground
                        radius: 5
                        width: keyHint.implicitWidth + 10
                        height: keyHint.implicitHeight + 4
                        Text {
                            id: keyHint
                            anchors.centerIn: parent
                            text: "Alt+" + (row.index + 1)
                            color: pane.panel.ink
                            font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                        }
                    }
                    readonly property bool hasPreview: thumbnail.status === Image.Ready
                        && (thumbnail.sourceSize.width > 1 || thumbnail.sourceSize.height > 1)
                    Image {
                        id: thumbnail
                        anchors.fill: parent
                        anchors.margins: 2
                        fillMode: Image.PreserveAspectFit
                        cache: false
                        visible: parent.hasPreview
                        source: !pane.panel.nativeShell && pane.visible && pane.api.available && row.modelData.id
                            ? "image://window-previews/" + row.modelData.id : ""
                    }
                    Image {
                        id: fallbackIcon
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top; anchors.topMargin: 8
                        visible: !previewFrame.hasPreview && status === Image.Ready
                        width: 24; height: 24
                        sourceSize: Qt.size(48, 48)
                        source: !previewFrame.hasPreview && row.appEntry.icon ? "image://desktop-icons/app/" + row.appEntry.icon : ""
                    }
                    SymbolIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top; anchors.topMargin: 10
                        visible: !previewFrame.hasPreview && fallbackIcon.status !== Image.Ready
                        width: 20; height: 20
                        name: "windows"; ink: Look.quiet
                    }
                    Text {
                        objectName: "windowPreviewUnavailable-" + row.modelData.id
                        visible: !previewFrame.hasPreview
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 4 }
                        text: Language.text(thumbnail.status === Image.Loading ? "Önizleme yükleniyor…" : "Önizleme yok")
                        horizontalAlignment: Text.AlignHCenter
                        color: Look.soft
                        elide: Text.ElideRight
                        font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        Layout.fillWidth: true
                        text: row.text
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: pane.panel.ink
                        font { family: pane.panel.typeface; pixelSize: Look.captionSize; weight: Font.DemiBold }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: [pane.liveGroup.includes(row.modelData.id) ? pane.caption("Grouped", "Gruplu") : "",
                               row.appEntry.name || row.modelData.app, row.modelData.desktop, row.modelData.output,
                               row.modelData.minimized ? Language.text("Küçültülmüş") : ""].filter(Boolean).join(" · ")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: pane.panel.muted
                        font { family: pane.panel.typeface; pixelSize: Look.type(10) }
                    }
                }
            }
        }

        Text {
            anchors.centerIn: parent
            visible: windows.count === 0 && pane.api.windowStatus === ""
            text: !pane.api.available ? Language.text("Pencere listesi kullanılamıyor.")
                : pane.menu.windows === undefined ? Language.text("Açık pencereler okunuyor…")
                : search.text.trim() ? Language.text("Eşleşen pencere yok.") : Language.text("Açık pencere yok.")
            color: pane.panel.muted
            font { family: pane.panel.typeface; pixelSize: Look.bodySize }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: text !== ""
        text: pane.api.windowStatus
        wrapMode: Text.WordWrap
        color: pane.panel.muted
        font { family: pane.panel.typeface; pixelSize: Look.captionSize }
    }
}
