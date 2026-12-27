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
    onClosing: sampleBoard.close()
    readonly property bool turkish: Qt.locale().name.startsWith("tr")
    title: "Prizma · " + label("Güvenli önizleme", "Safe preview")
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
        statusText = ""; mode = "controls"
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
            artist: "Prizma Preview", duration: 180000, position: view.demoPosition,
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

    ScrollView {
        id: scroll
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
                    Text { Layout.fillWidth: true; text: view.label("Prizma · Güvenli deneme", "Prizma · Safe trial"); color: Look.ink; font { family: Look.family; pixelSize: Look.type(22); weight: Font.DemiBold }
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
                    visible: !view.islandOnly
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 }
                    width: Math.min(parent.width - 2 * Look.inset, dockRow.implicitWidth + 2 * Look.inset)
                    height: 44; radius: Look.outer(16); slim: true; shade: Look.ground; tint: view.accent; material: view.material
                    RowLayout {
                        id: dockRow
                        anchors.centerIn: parent
                        spacing: Look.gap
                        PanelButton { iconOnly: true; symbol: "search"; text: view.label("Örnek başlat", "Sample start"); onClicked: view.explanation() }
                        PanelButton { iconOnly: true; symbol: "folder"; text: view.label("Örnek dosyalar", "Sample files"); onClicked: view.explanation() }
                        PanelButton { iconOnly: true; symbol: "music"; text: view.label("Örnek medya", "Sample media"); onClicked: view.toggle("activity") }
                        PanelButton { iconOnly: true; symbol: "sliders"; text: view.label("Hızlı ayarlar", "Quick settings"); onClicked: view.toggle("controls") }
                        Text { color: Look.ink; text: "12:30"; font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold } }
                    }
                }
            }
            Text { Layout.fillWidth: true; text: view.label("Temalar, medya ve denetimler yalnızca bu pencerede çalışır. Ses üretilmez, ekran parlaklığı değiştirilmez, ayarlar kaydedilmez.", "Themes, media and controls stay inside this window. No audio plays, screen brightness does not change, and settings are not saved."); color: Look.quiet; font { family: Look.family; pixelSize: Look.bodySize }
                        wrapMode: Text.WordWrap }
        }
    }
}
