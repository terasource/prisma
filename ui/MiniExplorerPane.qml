pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "DesktopOrganizer.js" as Organizer
import "MiniExplorer.js" as Explorer

ColumnLayout {
    id: pane
    objectName: "miniExplorerPane"
    required property var panel
    readonly property var listing: panel.organizerFolderListing
    readonly property bool available: panel.miniExplorerAvailable
    property string requestToken: ""
    property string reviewToken: ""
    property string navigationRoot: ""
    property string currentFolder: ""
    property string pendingRoot: ""
    property string pendingFolder: ""
    property var history: []
    property var forwardHistory: []
    property var pendingHistory: []
    property var pendingForward: []
    property var rows: []
    readonly property var visibleRows: available ? Explorer.visible(rows, query.text, sortMode) : []
    readonly property var displayedRows: Explorer.reviewRows(visibleRows, reviewToken)
    property string viewMode: "list"
    readonly property bool gridMode: viewMode === "grid"
    readonly property var breadcrumbRows: available && !!reviewToken && !!currentFolder
        && Explorer.validRoute(navigationRoot, history, currentFolder, forwardHistory)
        ? history.map((ref, index) => ({ref, index, token: reviewToken, label: Explorer.folderLabel(ref)})) : []
    property string sortMode: "nameAsc"
    property string feedback: ""
    property int skipped: 0
    property bool truncated: false
    spacing: Look.gap

    function reset() {
        const shouldCancel = !!requestToken || !!reviewToken
        requestToken = ""; reviewToken = ""
        navigationRoot = ""; pendingRoot = ""
        currentFolder = ""; pendingFolder = ""
        history = []; forwardHistory = []; pendingHistory = []; pendingForward = []; rows = []
        viewMode = "list"
        skipped = 0; truncated = false; feedback = ""
        query?.clear()
        if (shouldCancel) listing?.cancel()
    }
    Component.onDestruction: if (requestToken || reviewToken) listing?.cancel()
    onAvailableChanged: if (!available) { folderPicker.close(); reset() }

    function begin(url, nextHistory, nextForward, root) {
        if (!available || requestToken || !listing || !Explorer.validRoute(root, nextHistory, url, nextForward)) return false
        const token = listing.request(url)
        if (!token) {
            feedback = Language.text("Klasör okunamadı veya önceki istek sürüyor.")
            return false
        }
        if (!available) { listing.cancel(); return false }
        requestToken = token
        reviewToken = ""
        pendingRoot = root
        pendingFolder = url
        pendingHistory = nextHistory.slice()
        pendingForward = nextForward.slice()
        navigationRoot = ""; currentFolder = ""
        history = []; forwardHistory = []
        rows = []; skipped = 0; truncated = false
        feedback = ""; query.clear()
        return true
    }
    function scanFolder(url) {
        const selected = Organizer.localReference("folder", String(url))
        return selected ? begin(selected.ref, [], [], selected.ref) : false
    }
    function refreshFolder() {
        return currentFolder ? begin(currentFolder, history, forwardHistory, navigationRoot) : false
    }
    function setSort(value) {
        if (!["nameAsc", "nameDesc", "sizeAsc", "sizeDesc"].includes(value)) return false
        sortMode = value
        return true
    }
    function setView(value) {
        if (!available || requestToken || !reviewToken || !currentFolder || !["list", "grid"].includes(value)) return false
        if (viewMode !== value) {
            viewMode = value
            list.positionViewAtBeginning()
        }
        return true
    }
    function activateVisible(action, ref, token) {
        if (!available || requestToken || !Explorer.visibleReference(displayedRows, reviewToken, token, ref)) return false
        if (action === "enter") return enterFolder(ref)
        if (action === "open") return openFile(ref)
        if (action === "copy") return copyReference(ref)
        return false
    }
    function verified(ref, kind = "") {
        if (!available || requestToken || !reviewToken) return null
        const row = rows.find(item => item.ref === ref && (!kind || item.kind === kind))
        if (!row || !Explorer.directChild(currentFolder, row.ref, row.kind)
            || !listing.verify(reviewToken, [{kind: row.kind, ref: row.ref}])) {
            feedback = Language.text("Öğe değişti; klasörü yeniden oku.")
            return null
        }
        return available ? row : null
    }
    function enterFolder(ref) {
        if (history.length >= Explorer.maxDepth) {
            feedback = Language.text("12 klasör sınırı doldu; yeni bir klasör seç.")
            return false
        }
        const row = verified(ref, "folder")
        return row && currentFolder ? begin(row.ref, history.concat([currentFolder]), [], navigationRoot) : false
    }
    function backFolder() {
        if (!available || requestToken || !history.length) return false
        // Only a successful visit is a valid Forward destination. If a read
        // failed, Back still returns to the visited parent without saving it.
        const nextForward = currentFolder ? [currentFolder].concat(forwardHistory) : []
        return begin(history[history.length - 1], history.slice(0, -1), nextForward, navigationRoot)
    }
    function jumpAncestor(index, ref, token) {
        if (!available || requestToken || !reviewToken || token !== reviewToken || !currentFolder) return false
        const route = Explorer.ancestorRoute(navigationRoot, history, currentFolder, forwardHistory, index, ref)
        return route ? begin(route.folder, route.history, route.forward, navigationRoot) : false
    }
    function forwardFolder() {
        if (!available || requestToken || !reviewToken || !currentFolder || !forwardHistory.length) return false
        // A historical URL is not an authorization: the exact child must
        // appear in the current review and still pass backend revalidation.
        const row = verified(forwardHistory[0], "folder")
        return row ? begin(row.ref, history.concat([currentFolder]), forwardHistory.slice(1), navigationRoot) : false
    }
    readonly property bool canOpen: available && typeof listing?.verifyOpen === "function"
        && typeof panel.tools?.openLocalFile === "function"
    function openFile(ref) {
        if (!canOpen || requestToken || !reviewToken) return false
        const row = rows.find(item => item.ref === ref && item.kind === "file" && item.openable)
        if (!row || !Explorer.directChild(currentFolder, row.ref, row.kind)) return false
        // The backend revalidates the exact reviewed regular file, immediately before dispatch.
        if (!listing.verifyOpen(reviewToken, row.ref)) {
            feedback = Language.text("Öğe değişti; klasörü yeniden oku.")
            return false
        }
        if (!canOpen) return false
        if (!panel.tools.openLocalFile(row.ref)) {
            feedback = Language.text("Dosya açılamadı.")
            return false
        }
        feedback = ""
        return true
    }
    function copyReference(ref) {
        if (typeof panel.clips?.copy !== "function" || panel.clips.available === false) return false
        const row = verified(ref)
        if (!row || !available) return false
        // This is a reference string only, never a file-content clipboard operation.
        panel.clips.copy(row.ref)
        feedback = Language.text("Başvuru panoya gönderildi.")
        return true
    }
    Connections {
        target: pane.listing
        ignoreUnknownSignals: true
        function onCompleted(token, result) {
            if (!pane.available || !pane.requestToken || token !== pane.requestToken) return
            pane.requestToken = ""
            const root = pane.pendingRoot, folder = pane.pendingFolder
            const visited = pane.pendingHistory, forward = pane.pendingForward
            pane.pendingRoot = ""; pane.pendingFolder = ""
            pane.pendingHistory = []; pane.pendingForward = []
            if (result.status !== "ok") {
                pane.listing.cancel()
                // A failed child read never exposes stale rows, but the
                // explicitly visited parent remains available for Back.
                pane.navigationRoot = visited.length ? root : ""
                pane.history = visited
                pane.feedback = Language.text(result.status === "folder-limit"
                    ? "Klasörde 512 öğeden fazla var; daha küçük bir klasör seç."
                    : "Klasör okunamadı veya artık erişilemiyor.")
                return
            }
            pane.navigationRoot = root
            pane.currentFolder = folder
            pane.history = visited
            pane.forwardHistory = forward
            pane.reviewToken = token
            pane.rows = Explorer.normalized(result.items).filter(row => Explorer.directChild(folder, row.ref, row.kind))
            pane.skipped = result.skipped ?? 0
            pane.truncated = result.truncated === true
        }
    }
    FolderDialog {
        id: folderPicker
        title: Language.text("Klasör seç")
        onAccepted: pane.scanFolder(selectedFolder)
    }

    component Words: Text {
        color: Look.ink
        textFormat: Text.PlainText
        font { family: Look.family; pixelSize: Look.bodySize }
        elide: Text.ElideRight
    }
    component Hint: Words { color: Look.quiet; font.pixelSize: Look.captionSize }
    component Action: PanelButton {
        Layout.preferredWidth: Look.controlHeight; Layout.preferredHeight: Look.controlHeight
        iconOnly: true; iconSize: 15
        accent: pane.panel.accent
    }
    RowLayout {
        Layout.fillWidth: true
        SymbolIcon { name: "search"; ink: pane.panel.accent; Layout.preferredWidth: 22; Layout.preferredHeight: 22 }
        ColumnLayout {
            Layout.fillWidth: true; spacing: 1
            Words { Layout.fillWidth: true; text: Language.text("Mini dosya gezgini"); font.pixelSize: Look.headingSize; font.weight: Font.DemiBold }
            Hint { Layout.fillWidth: true; text: Language.text("Yalnızca seçili klasör · salt okunur") }
        }
        Action { symbol: "back"; text: Language.text("Dosya rafı"); onClicked: pane.panel.toggle("tools", true) }
    }
    RowLayout {
        Layout.fillWidth: true
        Action {
            objectName: "miniExplorerBack"
            symbol: "back"; text: Language.text("Önceki klasör")
            enabled: pane.available && !pane.requestToken && pane.history.length > 0
            onClicked: pane.backFolder()
        }
        Action {
            objectName: "miniExplorerForward"
            symbol: "forward"; text: Language.text("Sonraki klasör")
            enabled: pane.available && !pane.requestToken && !!pane.reviewToken && pane.forwardHistory.length > 0
            onClicked: pane.forwardFolder()
        }
        Action {
            objectName: "miniExplorerRefresh"
            symbol: "refresh"; text: Language.text("Klasörü yeniden oku")
            enabled: pane.available && !pane.requestToken && !!pane.currentFolder
            onClicked: pane.refreshFolder()
        }
        PanelButton {
            objectName: "miniExplorerChooseFolder"
            Layout.fillWidth: true; Layout.preferredHeight: Look.controlHeight
            symbol: "folder"; text: Language.text("Klasör seç")
            enabled: pane.available && !pane.requestToken
            onClicked: folderPicker.open()
        }
    }
    Flickable {
        id: breadcrumb
        objectName: "miniExplorerBreadcrumb"
        Layout.fillWidth: true; Layout.minimumWidth: 0
        Layout.preferredHeight: crumbRow.height + (contentWidth > width ? 6 : 0)
        visible: pane.available && !!pane.currentFolder && !!pane.reviewToken
        clip: true
        contentWidth: crumbRow.implicitWidth
        contentHeight: crumbRow.height
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.HorizontalFlick
        function showCurrent() { contentX = Math.max(0, contentWidth - width) }
        function showFocused(item) {
            const left = item.mapToItem(crumbRow, 0, 0).x
            if (left < contentX) contentX = Math.max(0, left)
            else if (left + item.width > contentX + width)
                contentX = Math.min(Math.max(0, contentWidth - width), left + item.width - width)
        }
        // The current location remains visible as the path grows; keyboard
        // focus scrolls earlier segments into view without a new directory read.
        onContentWidthChanged: Qt.callLater(showCurrent)
        onWidthChanged: Qt.callLater(showCurrent)
        ScrollBar.horizontal: ScrollBar {
            policy: breadcrumb.contentWidth > breadcrumb.width ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
            height: 6
            contentItem: Rectangle { implicitHeight: 4; radius: 2; color: Look.quiet; opacity: 0.8 }
            background: Rectangle { radius: 3; color: Look.card }
        }
        Row {
            id: crumbRow
            height: Look.controlHeight
            spacing: Look.unit
            Repeater {
                model: pane.breadcrumbRows
                delegate: Row {
                    id: segment
                    required property var modelData
                    spacing: Look.unit
                    Button {
                        id: crumb
                        objectName: "miniExplorerCrumb-" + segment.modelData.index
                        text: segment.modelData.label
                        width: Math.min(140, Math.max(32, crumbLabel.implicitWidth + 2 * Look.unit))
                        height: Look.controlHeight
                        padding: Look.unit
                        hoverEnabled: true
                        Accessible.name: Language.text("Klasöre dön: %1 · %2. düzey").arg(text).arg(segment.modelData.index + 1)
                        onActiveFocusChanged: if (activeFocus) breadcrumb.showFocused(crumb)
                        onClicked: pane.jumpAncestor(segment.modelData.index, segment.modelData.ref, segment.modelData.token)
                        contentItem: Text {
                            id: crumbLabel
                            text: crumb.text
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                            horizontalAlignment: Text.AlignHCenter
                            color: Look.ink
                            font { family: Look.family; pixelSize: Look.captionSize }
                        }
                        background: Rectangle {
                            radius: Look.smallRadius
                            color: crumb.down ? Look.pressed : crumb.hovered ? Look.raised : Look.card
                            border.width: crumb.visualFocus ? 2 : 0
                            border.color: pane.panel.accent
                        }
                        PanelToolTip {
                            parent: crumb
                            text: crumb.text
                            visible: crumbLabel.truncated && crumb.hovered && !crumb.down
                        }
                    }
                    SymbolIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "forward"; ink: Look.quiet
                        width: 10; height: 10
                    }
                }
            }
            Words {
                id: currentCrumb
                objectName: "miniExplorerCurrentCrumb"
                text: Explorer.folderLabel(pane.currentFolder)
                width: Math.min(140, implicitWidth + Look.unit)
                height: Look.controlHeight
                verticalAlignment: Text.AlignVCenter
                font.pixelSize: Look.captionSize; font.weight: Font.DemiBold
                HoverHandler { id: currentPointer }
                PanelToolTip {
                    parent: currentCrumb
                    text: currentCrumb.text
                    visible: currentCrumb.truncated && currentPointer.hovered
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        PanelTextField {
            id: query
            objectName: "miniExplorerQuery"
            Layout.fillWidth: true; Layout.minimumWidth: 0
            placeholderText: Language.text("Öğeleri ara")
            Accessible.name: placeholderText
            maximumLength: 120
        }
        PanelComboBox {
            id: sorter
            objectName: "miniExplorerSort"
            Layout.preferredWidth: 145
            model: [{id:"nameAsc", label:Language.text("Ad A–Z")}, {id:"nameDesc", label:Language.text("Ad Z–A")},
                {id:"sizeDesc", label:Language.text("Boyut ↓"), description:Language.text("Boyut büyükten küçüğe")},
                {id:"sizeAsc", label:Language.text("Boyut ↑"), description:Language.text("Boyut küçükten büyüğe")}]
            textRole: "label"; valueRole: "id"
            currentIndex: model.findIndex(option => option.id === pane.sortMode)
            Accessible.name: Language.text("Sıralama")
            Accessible.description: model[currentIndex]?.description ?? currentText
            onActivated: index => pane.setSort(model[index].id)
        }
    }
    ColumnLayout {
        objectName: "miniExplorerScanning"
        visible: !!pane.requestToken
        Layout.fillWidth: true; Layout.fillHeight: true
        Hint {
            Layout.fillWidth: true; text: Language.text("Klasör okunuyor · yalnızca doğrudan öğeler")
            horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; elide: Text.ElideNone
        }
        BusyIndicator {
            objectName: "miniExplorerBusyIndicator"
            Layout.alignment: Qt.AlignHCenter
            running: !!pane.requestToken
            palette.dark: Look.ink
            palette.text: Look.ink
            palette.highlight: Look.ink
            Accessible.name: Language.text("Klasör okunuyor · yalnızca doğrudan öğeler")
        }
        PanelButton { Layout.alignment: Qt.AlignHCenter; text: Language.text("Vazgeç"); symbol: "close"; onClicked: pane.reset() }
    }
    GridView {
        id: list
        objectName: "miniExplorerRows"
        visible: !pane.requestToken
        Layout.fillWidth: true; Layout.fillHeight: true
        clip: true
        model: pane.displayedRows
        cellWidth: width / Explorer.viewColumns(pane.viewMode, width)
        cellHeight: (pane.gridMode ? Math.max(120, Look.controlHeight + 90) : 45) + Look.unit
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false // Only the explicit item buttons activate a reference.
        currentIndex: -1
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: PanelCard {
            id: row
            required property var modelData
            required property int index
            objectName: "miniExplorerCard-" + index
            width: Math.max(1, list.cellWidth - Look.unit)
            height: list.cellHeight - Look.unit
            GridLayout {
                anchors.fill: parent; anchors.margins: 6
                columns: pane.gridMode ? 1 : 3
                rowSpacing: Look.unit; columnSpacing: Look.unit
                SymbolIcon {
                    Layout.row: 0; Layout.column: 0
                    Layout.alignment: pane.gridMode ? Qt.AlignHCenter : Qt.AlignVCenter
                    name: row.modelData.kind === "folder" ? "folder" : "note"
                    ink: row.modelData.kind === "folder" ? pane.panel.accent : Look.quiet
                    Layout.preferredWidth: pane.gridMode ? 30 : 20
                    Layout.preferredHeight: Layout.preferredWidth
                }
                ColumnLayout {
                    Layout.row: pane.gridMode ? 1 : 0
                    Layout.column: pane.gridMode ? 0 : 1
                    Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 1
                    Words {
                        id: nameLabel
                        objectName: "miniExplorerName-" + row.index
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: row.modelData.name
                        horizontalAlignment: pane.gridMode ? Text.AlignHCenter : Text.AlignLeft
                        HoverHandler { id: namePointer }
                        PanelToolTip {
                            parent: nameLabel
                            text: nameLabel.text
                            visible: nameLabel.truncated && namePointer.hovered
                        }
                    }
                    Hint {
                        objectName: "miniExplorerSize-" + row.index
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        horizontalAlignment: pane.gridMode ? Text.AlignHCenter : Text.AlignLeft
                        text: row.modelData.kind === "folder" ? Language.text("Klasör")
                            : (row.modelData.name.includes(".") ? row.modelData.name.split(".").slice(-1)[0].toUpperCase() : Language.text("Dosya"))
                              + " · " + (row.modelData.size >= 0 ? Language.locale().formattedDataSize(row.modelData.size, 1) : "—")
                    }
                }
                RowLayout {
                    Layout.row: pane.gridMode ? 2 : 0
                    Layout.column: pane.gridMode ? 0 : 2
                    Layout.alignment: pane.gridMode ? Qt.AlignHCenter : Qt.AlignVCenter
                    spacing: Look.unit
                    Action {
                        objectName: "miniExplorerEnter-" + row.index
                        visible: row.modelData.kind === "folder"
                        symbol: "forward"; text: Language.text("Klasöre gir")
                        Accessible.name: text + " · " + row.modelData.name
                        onActiveFocusChanged: if (activeFocus) list.positionViewAtIndex(row.index, GridView.Contain)
                        onClicked: pane.activateVisible("enter", row.modelData.ref, row.modelData.review)
                    }
                    Action {
                        objectName: "miniExplorerOpen-" + row.index
                        visible: pane.canOpen && row.modelData.openable
                        symbol: "forward"; text: Language.text("Dosyayı aç")
                        Accessible.name: text + " · " + row.modelData.name
                        onActiveFocusChanged: if (activeFocus) list.positionViewAtIndex(row.index, GridView.Contain)
                        onClicked: pane.activateVisible("open", row.modelData.ref, row.modelData.review)
                    }
                    Action {
                        objectName: "miniExplorerCopy-" + row.index
                        visible: typeof pane.panel.clips?.copy === "function" && pane.panel.clips.available !== false
                        symbol: "clipboard"; text: Language.text("Başvuruyu kopyala")
                        Accessible.name: text + " · " + row.modelData.name
                        onActiveFocusChanged: if (activeFocus) list.positionViewAtIndex(row.index, GridView.Contain)
                        onClicked: pane.activateVisible("copy", row.modelData.ref, row.modelData.review)
                    }
                }
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: "folder"
            title: Language.text(!pane.currentFolder ? "Okumak için yerel klasör seç." : pane.rows.length ? "Eşleşen öğe yok." : "Klasörde uygun öğe yok.")
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !!pane.currentFolder
        Hint {
            Layout.fillWidth: true; Layout.minimumWidth: 0
            wrapMode: Text.WordWrap; elide: Text.ElideNone
            text: Language.text("%1 / %2 öğe").arg(pane.visibleRows.length).arg(pane.rows.length)
                + (pane.skipped ? " · " + Language.text("%1 uygun olmayan öğe atlandı").arg(pane.skipped) : "")
                + (pane.truncated ? " · " + Language.text("İlk 120 öğe gösteriliyor") : "")
        }
        Action {
            objectName: "miniExplorerViewMode"
            symbol: pane.gridMode ? "list" : "grid"
            text: Language.text(pane.gridMode ? "Liste görünümüne geç" : "Simge görünümüne geç")
            enabled: pane.available && !pane.requestToken && !!pane.reviewToken
            onClicked: pane.setView(pane.gridMode ? "list" : "grid")
        }
    }
    Hint {
        Layout.fillWidth: true
        visible: pane.feedback !== ""
        text: pane.feedback
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
    }
}
