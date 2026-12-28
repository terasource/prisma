pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."
import "Themes.js" as Themes
import "Language.js" as Language

// A regular, closable window. No external URL, platform service, Settings,
// clipboard, filesystem, device or application API is exposed to this mode.
ApplicationWindow {
    id: view
    objectName: "prizmaTryWindow"
    required property bool islandOnly
    readonly property bool nativeShell: true
    readonly property bool safeMode: false
    readonly property bool organizerAvailable: true
    readonly property bool organizerPreviewOnly: true
    readonly property string organizerStore: JSON.stringify({version:1,nextId:4,groups:[
        {id:"g1",name:view.label("İş","Work"),items:[{kind:"file",ref:"file:///prizma-demo/Report.pdf",label:"Report.pdf"},{kind:"file",ref:"file:///prizma-demo/Ideas.md",label:"Ideas.md"}]},
        {id:"g2",name:view.label("Uygulamalar","Apps"),items:[{kind:"app",ref:"demo.editor",label:view.label("Örnek editör","Sample editor")},{kind:"app",ref:"demo.browser",label:view.label("Örnek tarayıcı","Sample browser")}]},
        {id:"g3",name:view.label("Projeler","Projects"),items:[{kind:"folder",ref:"file:///prizma-demo/Studio",label:"Studio"}]}
    ]})
    property string organizerLayout: ""
    property string organizerTodaySide: "right"
    property string organizerTodayCards: ""
    property string organizerTodayOrder: ""
    property string organizerTodayDensity: ""
    readonly property bool timerRunning: false
    readonly property var planner: ({ tasks:[{title:view.label("Örnek görev","Sample task"),completed:false}], events:[] })
    readonly property var plannerEvents: [{title:view.label("Örnek plan","Sample plan"),date:Qt.formatDate(new Date(),"yyyy-MM-dd"),allDay:true}]
    readonly property var overview: ({weather:{temperature:18,condition:view.label("Örnek hava","Sample weather"),city:view.label("Örnek konum","Sample city"),high:21,low:12}})
    DesktopOrganizerBoard { id: sampleBoard; panel: view }
    function openSampleBoard() { sampleBoard.show(); sampleBoard.raise(); sampleBoard.requestActivate() }
    function closeSampleBoard() { sampleBoard.close() }
    function openOrganizerReference(groupId, kind, ref) { explanation(); return false }
    onClosing: { tryDockPopup.close(); sampleBoard.close() }
    readonly property bool turkish: Qt.locale().name.startsWith("tr")
    title: "Prisma · " + label("Güvenli önizleme", "Safe preview")
    visible: true
    width: Math.min(Screen.desktopAvailableWidth, 760)
    height: Math.min(Screen.desktopAvailableHeight, 810)
    minimumWidth: 360
    minimumHeight: 380
    color: Look.ground
    property string themeId: "hale"
    property bool motionDisabled: false
    property string mode: "controls"
    property string statusText: ""
    property bool showPanelTabs: true
    property bool coverBackdrop: true
    property bool lyricsShown: false
    readonly property bool song: true
    readonly property var lyrics: null
    readonly property var lyricLines: []
    readonly property bool lyricsTimed: false
    readonly property int lyricIndex: -1
    readonly property var cover: null
    readonly property var clock: new Date()
    readonly property string mediaSource: label("Örnek medya", "Sample media")
    readonly property string typeface: Look.family
    readonly property color accent: Look.bright || Look.ink
    readonly property color glowTone: accent
    readonly property real glow: motionDisabled ? 0 : Look.theme.glass.glowStrength / 65
    readonly property var material: ({ transparency: Look.theme.glass.glassTransparency / 100,
        shadow: Look.theme.glass.shadowStrength / 65, rimWidth: Look.theme.glass.rimThickness * .018,
        rimOpacity: 1 - Look.theme.glass.rimTransparency / 100, rimColor: Look.ink,
        glow: glow, glowTone: accent })

    readonly property bool presentationMode: false
    readonly property bool gameMode: false
    readonly property var game: null
    readonly property var tools: null
    readonly property var tokens: null
    readonly property bool hasMetrics: false
    readonly property int batteryPercent: 76
    readonly property bool charging: false
    readonly property var metrics: ({ full: false, cpu:24, memory:51, battery:76 })
    readonly property alias session: fixture
    property int demoVolume: 62
    property int demoBrightness: 78
    property bool demoWifi: true
    property bool demoBluetooth: false
    property bool demoMicMuted: false
    property bool demoMuted: false
    property bool demoPlaying: true
    property real demoPosition: 44000

    function label(tr, en) { return turkish ? tr : en }
    function allowedInPresentation(_) { return true }
    function explanation() { statusText = label("Bu önizlemede gerçek uygulama ve aygıtlar açılmaz.", "This preview does not open real applications or devices.") }
    function toggle(page, _) {
        if (page === "activity" || page === "controls") { mode = page; statusText = "" }
        else explanation()
    }
    function launch(_) { explanation(); return false }
    function showMetrics(_) { explanation() }
    function openSettings(_) { themePicker.forceActiveFocus() }
    function resetDemo() {
        demoVolume = 62; demoBrightness = 78; demoWifi = true; demoBluetooth = false
        demoMicMuted = false; demoMuted = false; demoPlaying = true; demoPosition = 44000
        tryDockPopup.close(); statusText = ""; mode = "controls"
        organizerLayout = ""; organizerTodaySide = "right"; organizerTodayCards = ""; organizerTodayOrder = ""; organizerTodayDensity = ""
    }

    Binding { target: Qt; property: "uiLanguage"; value: view.turkish ? "tr" : "en" }
    Binding { target: Look; property: "values"; value: ({ theme: view.themeId }) }
    Binding { target: Look; property: "page"; value: view.mode }
    Binding { target: Look; property: "roundness"; value: Look.theme.glass.cornerRoundness }
    Binding { target: Look; property: "clearness"; value: Look.theme.glass.glassTransparency / 100 }
    Binding { target: Look; property: "motionOff"; value: view.motionDisabled }

    QtObject {
        id: fixture
        readonly property int volume: view.demoVolume
        readonly property bool muted: view.demoMuted
        readonly property bool audioReady: true
        readonly property var devices: ({ wifiReady: true, wifiOn: view.demoWifi, bluetoothReady: true,
            bluetoothOn: view.demoBluetooth, micReady: true, micMuted: view.demoMicMuted,
            brightnessDisplays: [{ id: "demo-screen", label: view.label("Örnek ekran", "Sample display"), value: view.demoBrightness }] })
        readonly property var media: ({ available: true, title: view.label("Örnek parça", "Sample track"),
            artist: "Prisma Preview", duration: 180000, position: view.demoPosition,
            playing: view.demoPlaying, pausable: true, playable: true, previous: true, next: true, canSeek: true })
        function refreshDevices() {}
        function setVolume(value) { view.demoVolume = Math.max(0, Math.min(100, Math.round(value))) }
        function setBrightness(value, _) { view.demoBrightness = Math.max(1, Math.min(100, Math.round(value))) }
        function toggleMute() { view.demoMuted = !view.demoMuted }
        function toggleDevice(id) {
            if (id === "wifi") view.demoWifi = !view.demoWifi
            else if (id === "bluetooth") view.demoBluetooth = !view.demoBluetooth
            else if (id === "microphone") view.demoMicMuted = !view.demoMicMuted
        }
        function mediaCommand(command) {
            if (command === "PlayPause") view.demoPlaying = !view.demoPlaying
            else if (command === "Previous" || command === "Next") view.demoPosition = 0
        }
        function seekMedia(value) { view.demoPosition = Math.max(0, Math.min(180000, value)) }
    }

    // A single local popup serves all dock triggers. It belongs to the ordinary
    // visual trial window, never an OS panel/layer or desktop service.
    component TrialDockButton: PanelButton {
        id: trigger
        required property string page
        iconOnly: true
        selected: tryDockPopup.visible && tryDockPopup.anchorButton === trigger
        onClicked: tryDockPopup.showAt(trigger, trigger.page)
    }

    Popup {
        id: tryDockPopup
        objectName: "tryDockPopup"
        popupType: Popup.Item
        property Item anchorButton: null
        property string page: ""
        property bool above: true
        property real popupX: 0
        property real popupY: 0
        readonly property int motionDuration: Look.time(160)
        readonly property int margin: Math.max(8, Look.gap)
        readonly property int bodyHeight: page === "activity" ? 192 : page === "controls" ? 170 : page === "notifications" ? 130 : 100
        parent: anchorButton ?? view.contentItem
        x: popupX
        y: popupY
        padding: Look.inset
        margins: margin
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        transformOrigin: above ? Popup.Bottom : Popup.Top
        function showAt(trigger, requestedPage) {
            if (view.islandOnly || !trigger.visible || !["start", "files", "activity", "controls", "notifications"].includes(requestedPage)) return
            if (opened && anchorButton === trigger && page === requestedPage) { close(); return }
            const overlay = Overlay.overlay
            if (!overlay) return
            const point = trigger.mapToItem(overlay, 0, 0)
            if (point.x < 0 || point.y < 0 || point.x + trigger.width > overlay.width || point.y + trigger.height > overlay.height) return
            anchorButton = trigger
            page = requestedPage
            view.statusText = ""
            const spaceAbove = point.y - 2 * margin
            const spaceBelow = overlay.height - point.y - trigger.height - 2 * margin
            above = spaceAbove >= spaceBelow
            const room = Math.floor(Math.max(spaceAbove, spaceBelow))
            if (room < 100) { close(); return }
            width = Math.min(overlay.width - 2 * margin, page === "activity" ? 390 : page === "controls" ? 340 : 290)
            height = Math.min(room, bodyHeight + 2 * padding + popupHeader.implicitHeight + Look.gap)
            const left = Math.max(margin, Math.min(overlay.width - width - margin,
                point.x + trigger.width / 2 - width / 2))
            popupX = left - point.x
            popupY = above ? -height - margin : trigger.height + margin
            open()
        }
        // Scrolling/resizing may move the trigger without changing its own x/y.
        // Dismiss instead of retaining stale desktop-looking coordinates.
        Connections { target: scroll.contentItem; function onContentYChanged() { tryDockPopup.close() } }
        Connections { target: view; function onWidthChanged() { tryDockPopup.close() } function onHeightChanged() { tryDockPopup.close() } function onIslandOnlyChanged() { tryDockPopup.close() } }
        onClosed: { page = ""; view.statusText = "" }
        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: tryDockPopup.motionDuration; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: view.motionDisabled ? 1 : 0.96; to: 1; duration: tryDockPopup.motionDuration; easing.type: Easing.OutCubic }
            }
        }
        exit: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; to: 0; duration: Look.time(110); easing.type: Easing.InCubic }
                NumberAnimation { property: "scale"; to: view.motionDisabled ? 1 : 0.96; duration: Look.time(110); easing.type: Easing.InCubic }
            }
        }
        background: GlassSurface { shade: Look.ground; tint: view.accent; deep: true; polished: true; material: view.material; radius: Look.outer(18) }
        contentItem: ColumnLayout {
            spacing: Look.gap
            RowLayout {
                id: popupHeader
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text { Layout.fillWidth: true; text: ({start: view.label("Başlat", "Start"), files: view.label("Dosyalar", "Files"), activity: view.label("Medya", "Media"), controls: view.label("Hızlı ayarlar", "Quick settings"), notifications: view.label("Bildirimler", "Notifications")})[tryDockPopup.page] ?? ""; color: Look.ink; elide: Text.ElideRight; font { family: Look.family; pixelSize: Look.type(16); weight: Font.DemiBold } }
                    Text { Layout.fillWidth: true; text: view.label("Örnek veriler · Güvenli deneme", "Sample data · Safe trial"); color: Look.quiet; elide: Text.ElideRight; font { family: Look.family; pixelSize: Look.bodySize } }
                }
                PanelButton { iconOnly: true; symbol: "close"; text: view.label("Kapat", "Close"); onClicked: tryDockPopup.close() }
            }
            ScrollView {
                id: popupScroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: availableWidth
                contentHeight: body.implicitHeight
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                Loader {
                    id: body
                    objectName: "tryDockBody"
                    width: popupScroll.availableWidth
                    active: tryDockPopup.visible && tryDockPopup.page !== ""
                    sourceComponent: tryDockPopup.page === "activity" ? mediaPage : tryDockPopup.page === "controls" ? controlsPage
                        : tryDockPopup.page === "notifications" ? noticesPage : sampleListPage
                }
            }
        }
    }

    Component {
        id: mediaPage
        ActivityPane { panel: view; implicitHeight: 192; height: implicitHeight }
    }
    Component {
        id: controlsPage
        ColumnLayout {
            spacing: Look.gap
            Text { text: view.label("Ses", "Volume") + " · " + view.demoVolume + "%"; color: Look.ink; font { family: Look.family; pixelSize: Look.bodySize } }
            PanelSlider { objectName: "tryDockVolume"; Layout.fillWidth: true; from: 0; to: 100; follows: view.demoVolume; onChosen: value => fixture.setVolume(value) }
            Text { text: view.label("Ekran parlaklığı", "Display brightness") + " · " + view.demoBrightness + "%"; color: Look.ink; font { family: Look.family; pixelSize: Look.bodySize } }
            PanelSlider { objectName: "tryDockBrightness"; Layout.fillWidth: true; from: 1; to: 100; follows: view.demoBrightness; onChosen: value => fixture.setBrightness(value, "demo-screen") }
            RowLayout {
                Layout.fillWidth: true
                PanelButton { Layout.fillWidth: true; text: "Wi-Fi"; selected: view.demoWifi; onClicked: fixture.toggleDevice("wifi") }
                PanelButton { Layout.fillWidth: true; text: "Bluetooth"; selected: view.demoBluetooth; onClicked: fixture.toggleDevice("bluetooth") }
            }
        }
    }
    Component {
        id: noticesPage
        ColumnLayout {
            spacing: Look.gap
            Repeater {
                model: [{ title: view.label("Örnek görev tamamlandı", "Sample task completed"), detail: view.label("Örnek görevler", "Sample tasks") },
                    { title: view.label("Örnek toplantı yaklaşıyor", "Sample meeting soon"), detail: view.label("Örnek takvim", "Sample calendar") }]
                PanelCard {
                    id: noticeCard
                    required property var modelData
                    objectName: "trySampleNotification"
                    Layout.fillWidth: true
                    implicitHeight: 54
                    RowLayout {
                        anchors.fill: parent; anchors.margins: Look.gap
                        SymbolIcon { Layout.preferredWidth: 18; Layout.preferredHeight: 18; name: "bell"; ink: view.accent }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 2
                            Text { Layout.fillWidth: true; text: noticeCard.modelData.title; color: Look.ink; elide: Text.ElideRight; font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold } }
                            Text { Layout.fillWidth: true; text: noticeCard.modelData.detail; color: Look.quiet; elide: Text.ElideRight; font { family: Look.family; pixelSize: Look.bodySize } }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: sampleListPage
        ColumnLayout {
            spacing: Look.gap
            Repeater {
                model: tryDockPopup.page === "files" ? ["Report.pdf", "Ideas.md"] : [view.label("Örnek editör", "Sample editor"), view.label("Örnek tarayıcı", "Sample browser")]
                PanelButton {
                    required property string modelData
                    Layout.fillWidth: true
                    text: modelData
                    symbol: tryDockPopup.page === "files" ? "folder" : "search"
                    onClicked: view.explanation()
                }
            }
            Text { Layout.fillWidth: true; visible: view.statusText !== ""; text: view.statusText; color: Look.quiet; wrapMode: Text.WordWrap; font { family: Look.family; pixelSize: Look.bodySize } }
        }
    }

    ScrollView {
        id: scroll
        objectName: "tryScroll"
        anchors.fill: parent
        padding: 2 * Look.inset
        contentWidth: availableWidth
        contentHeight: contents.implicitHeight
        clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ColumnLayout {
            id: contents
            width: scroll.availableWidth
            spacing: 2 * Look.gap

            RowLayout {
                Layout.fillWidth: true
                spacing: Look.gap
                PrismMark { Layout.preferredWidth: 34; Layout.preferredHeight: 34; tint: view.accent }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: Look.unit
                    Text { Layout.fillWidth: true; text: view.label("Prisma · Güvenli deneme", "Prisma · Safe trial"); color: Look.ink; font { family: Look.family; pixelSize: Look.type(22); weight: Font.DemiBold }
                        elide: Text.ElideRight }
                    Text { Layout.fillWidth: true; text: view.label("Yalnızca örnek veriler. Gerçek masaüstüne dokunulmaz.", "Sample data only. The real desktop is untouched."); color: Look.quiet; font { family: Look.family; pixelSize: Look.bodySize }
                        wrapMode: Text.WordWrap }
                }
                PanelButton { text: view.label("Kapat", "Close"); symbol: "close"; iconOnly: true; onClicked: view.close() }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Look.gap
                PanelComboBox {
                    id: themePicker
                    objectName: "tryThemePicker"
                    Layout.fillWidth: true
                    Accessible.name: view.label("Önizleme teması", "Preview theme")
                    model: Themes.list.map(theme => Language.text(theme.name))
                    displayText: Language.text(Themes.find(view.themeId).name)
                    function syncThemeIndex() { currentIndex = Themes.list.findIndex(theme => theme.id === view.themeId) }
                    onModelChanged: Qt.callLater(syncThemeIndex)
                    Component.onCompleted: syncThemeIndex()
                    Connections { target: view; function onThemeIdChanged() { themePicker.syncThemeIndex() } }
                    onActivated: index => view.themeId = Themes.list[index].id
                }
                PanelButton { text: view.label("Sıfırla", "Reset"); symbol: "refresh"; onClicked: view.resetDemo() }
            }
            CompactCheckBox { ink: Look.ink; text: view.label("Hareketi azalt", "Reduce motion"); checked: view.motionDisabled; onToggled: view.motionDisabled = checked }
            RowLayout {
                Layout.fillWidth: true
                spacing: Look.gap
                PanelButton { Layout.fillWidth: true; text: view.label("Hızlı ayarlar", "Quick settings"); symbol: "sliders"; selected: view.mode !== "activity"; onClicked: view.toggle("controls") }
                PanelButton { Layout.fillWidth: true; text: view.label("Medya", "Media"); symbol: "music"; selected: view.mode === "activity"; onClicked: view.toggle("activity") }
                PanelButton { objectName:"tryBoard"; Layout.fillWidth:true; text:view.label("Masa grupları", "Desktop groups"); symbol:"grid"; onClicked:view.openSampleBoard() }
            }

            Rectangle {
                id: arena
                Layout.fillWidth: true
                Layout.preferredHeight: demoSurface.height + (view.islandOnly ? 48 : 108)
                radius: Look.outer(24)
                gradient: Gradient {
                    GradientStop { position: 0; color: "#112236" }
                    GradientStop { position: 0.58; color: "#293b55" }
                    GradientStop { position: 1; color: "#101a27" }
                }
                GlassSurface {
                    id: demoSurface
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 24 }
                    width: Math.min(540, parent.width - 2 * Look.inset)
                    height: view.mode === "activity" ? 225 : Look.smoothPanels ? 552 : Look.dialLevels ? 386 : 300
                    shade: Look.ground; tint: view.accent; deep: true; polished: true; material: view.material; radius: Look.outer(28)
                    Behavior on height { NumberAnimation { duration: Look.time(220); easing.type: Easing.OutCubic } }
                    ControlsPane {
                        anchors { fill: parent; margins: 2 * Look.inset }
                        visible: view.mode !== "activity"
                        panel: view
                    }
                    // The media transport is rendered on its usual dark surface.
                    Rectangle {
                        anchors.fill: parent; anchors.margins: Look.inset
                        visible: view.mode === "activity"
                        radius: Look.cardRadius; color: "#151823"
                        ActivityPane { anchors.fill: parent; anchors.margins: 2 * Look.inset; panel: view }
                    }
                }
                GlassSurface {
                    id: trialDock
                    objectName: "tryDock"
                    visible: !view.islandOnly
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 }
                    width: Math.min(parent.width - 2 * Look.inset, dockRow.implicitWidth + 2 * Look.inset)
                    height: 44; radius: Look.outer(16); slim: true; shade: Look.ground; tint: view.accent; material: view.material
                    RowLayout {
                        id: dockRow
                        anchors.centerIn: parent
                        spacing: Look.gap
                        TrialDockButton { objectName: "tryDockStart"; page: "start"; symbol: "search"; text: view.label("Örnek başlat", "Sample start") }
                        TrialDockButton { objectName: "tryDockFiles"; page: "files"; symbol: "folder"; text: view.label("Örnek dosyalar", "Sample files") }
                        TrialDockButton { objectName: "tryDockMedia"; page: "activity"; symbol: "music"; text: view.label("Örnek medya", "Sample media") }
                        TrialDockButton { objectName: "tryDockControls"; page: "controls"; symbol: "sliders"; text: view.label("Hızlı ayarlar", "Quick settings") }
                        Text { color: Look.ink; text: "12:30"; font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold } }
                        TrialDockButton { objectName: "tryDockNotifications"; page: "notifications"; symbol: "bell"; text: view.label("Örnek bildirimler", "Sample notifications") }
                    }
                }
            }
            Text { Layout.fillWidth: true; text: view.label("Temalar, medya ve denetimler yalnızca bu pencerede çalışır. Ses üretilmez, ekran parlaklığı değiştirilmez, ayarlar kaydedilmez.", "Themes, media and controls stay inside this window. No audio plays, screen brightness does not change, and settings are not saved."); color: Look.quiet; font { family: Look.family; pixelSize: Look.bodySize }
                        wrapMode: Text.WordWrap }
        }
    }
}
