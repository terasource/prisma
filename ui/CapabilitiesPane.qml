pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "CapabilityStatus.js" as Status

// Read existing capability signals only. Opening this view does not probe the
// network, ask permission, enumerate files, or alter the desktop/session.
ColumnLayout {
    id: capabilities
    required property var panel
    property bool wanted: true
    property bool expanded: false
    readonly property var layouts: panel.layouts
    readonly property var tools: panel.tools
    readonly property var hub: panel.nativeHub
    readonly property var limit: panel.limitSource
    readonly property string host: Status.hostName(panel.nativeShell, Qt.platform.os)
    readonly property var agents: panel.promptNotifications
    readonly property bool privateTools: panel.presentationMode || tools?.clipboardPrivate === true
    readonly property bool localPrivate: privateTools || tools?.presentationMode === true
    readonly property var planner: panel.planner
    readonly property var catalog: typeof prizmaRemoteThemeCatalog === "undefined" ? null : prizmaRemoteThemeCatalog
    readonly property bool canImportCalendar: typeof planner?.previewIcs === "function"
        && typeof planner?.confirmIcs === "function" && typeof planner?.cancelIcs === "function"
    readonly property bool canLabelCalendar: canImportCalendar && typeof planner?.previewLabeledIcs === "function"
    readonly property bool canEditCalendar: typeof planner?.reviewLocalEvent === "function"
        && typeof planner?.updateLocalEvent === "function" && typeof planner?.cancelLocalEventEdit === "function"
    readonly property bool canManageWidgetPacks: typeof panel.installWidgetPack === "function"
        && typeof panel.removeWidgetPack === "function" && typeof panel.exportWidgetPack === "function"
    readonly property bool canManageDockProfiles: typeof panel.dockVisualForOutput === "function"
        && typeof panel.setDockOutputPreference === "function" && typeof panel.resetDockOutputProfiles === "function"
    readonly property string dockProfile: Status.dockProfileState(panel.islandOnly, canManageDockProfiles, localPrivate,
        panel.safeMode, !!panel.dockOutputProfileState, panel.dockOutputTargets?.length,
        panel.nativeShell && Qt.platform.os !== "windows" && Qt.platform.os !== "osx")
    readonly property string remoteCatalog: Status.remoteCatalogState(catalog?.state, localPrivate, panel.safeMode)
    readonly property string tile: Status.tileState(panel.islandOnly, layouts?.available, layouts?.tilePresetPreviewOnly === true, typeof layouts?.previewTilePreset === "function", typeof layouts?.previewTile === "function")
    readonly property var rows: [
        {id:"dock",title:Language.text("Alt bar"),state:panel.islandOnly ? "unsupported" : "ready",hint:panel.islandOnly ? Language.text("Sistemin Dock'u korunuyor.") : Language.text("Prizma'nın kendi barı; sistem kabuğu değiştirilmez.")},
        {id:"dockProfiles",title:Language.text("Ekrana özel alt bar görünümü"),state:capabilities.dockProfile,hint:Language.text(capabilities.dockProfile === "unsupported" ? "Bu kabukta ayrı alt bar görünümü yok." : capabilities.dockProfile === "unavailable" ? "Geçerli yerel ayar veya eşleşen ekran bağlantısı yok." : "Yalnız eşleşen ekran bağlantısı ve Prizma görünümü; işletim sistemi değiştirilmez.")},
        {id:"resume",title:Language.text("Çalışma alanına dön"),state: panel.nativeShell || layouts?.resumeEnabled === undefined ? "unsupported" : layouts.available === false ? "unavailable" : layouts.resumeEnabled ? "ready" : "off",hint:Language.text("Yalnız doğrulanmış canlı pencereler; açık önizleme gerekir.")},
        {id:"tile",title:Language.text("Seçili pencereleri döşe"),state:capabilities.tile,hint:Language.text(capabilities.tile === "preview" ? "Yerleşim örneği; pencereleri değiştirmez." : "Seçim, önizleme ve geri alma.")},
        {id:"desktop",title:Language.text("Masaüstünü göster"),state:layouts?.showDesktopSupported === true ? "ready" : panel.islandOnly ? "unsupported" : "unavailable",hint:Language.text("Yalnız işletim sisteminin kendi komutuyla.")},
        {id:"wallpaper",title:Language.text("Duvar kâğıdını izle"),state:!Look.wallpaperAvailable ? "unavailable" : Look.get("wallpaperAccent") ? "ready" : "off",hint:Language.text("Kaynak yoksa seçili tema kullanılır.")},
        {id:"audio",title:Language.text("Ses denetimleri"),state:panel.session?.audioReady === true ? "ready" : "unavailable",hint:Language.text("Ses aygıtı hazır olduğunda denetimler açılır.")},
        {id:"notifications",title:Language.text("Bildirim geçmişi"),state:Status.noticeState(panel.nativeShell, panel.presentationMode, hub?.canListen, hub?.listening, !!panel.alertFeed),hint:Language.text("İzin ve bağlantı durumu aracıya bağlıdır.")},
        {id:"clipboard",title:Language.text("Pano geçmişi"),state:panel.presentationMode || tools?.clipboardPrivate === true ? "private" : tools?.clipboardEnabled === true || (!panel.nativeShell && panel.clips?.available === true) ? "ready" : "off",hint:Language.text("Özel ve sunum modları geçmişi gizler.")},
        {id:"capture",title:Language.text("Ekran görüntüsü"),state:Status.captureState(panel.nativeShell, Qt.platform.os, capabilities.privateTools || panel.shots?.blocked === true, panel.nativeShell ? panel.shots?.nativeCaptureAvailable === true : tools?.captureAvailable === true),hint:Language.text(panel.nativeShell && Qt.platform.os === "osx" ? "Ekran izni yalnız yakalama isteğinde kontrol edilir." : "Yerel yakalama aracı yoksa işlem yapılmaz.")},
        {id:"calendar",title:Language.text("Yerel ICS takvim"),state:Status.localCalendarState(capabilities.canImportCalendar, capabilities.localPrivate, panel.safeMode),hint:Language.text(capabilities.canLabelCalendar ? "Dosya, isteğe bağlı takvim etiketiyle önizlenip içe aktarılır." : "Dosyayı seçip önizledikten sonra içe aktarılır.")},
        {id:"calendarEdit",title:Language.text("Yerel etkinlik düzenleme"),state:Status.localCalendarState(capabilities.canEditCalendar, capabilities.localPrivate, panel.safeMode),hint:Language.text("Elle eklenen saatli etkinlikler; içe aktarılanlar değişmez.")},
        {id:"widgetPacks",title:Language.text("Widget paketleri"),state:Status.widgetPackState(capabilities.canManageWidgetPacks, panel.widgetPacksBlocked, capabilities.localPrivate, panel.widgetPackState?.ok),hint:Language.text("Yerel metrik kartları; yalnız veri, çalıştırılabilir kod yok.")},
        {id:"remoteCatalog",title:Language.text("Uzak tema kataloğu"),state:capabilities.remoteCatalog,hint:Language.text(capabilities.remoteCatalog === "unsupported" ? "Uzak katalog aracı yok." : capabilities.catalog?.state === "disabled" ? "Varsayılan kapalı; uzak kaynak yapılandırılmamış." : "Yalnız açık istekle kontrol; hazır liste tema içeriğini doğrulamaz.")},
        {id:"ai",title:Language.text("Özel AI limit kaynağı"),state:limit?.customFeedSupported !== true ? "unsupported" : limit.customFeedEnabled !== true ? "off" : limit.customFeedStatus === "ready" ? "ready" : "unavailable",hint:Language.text("Kaynak isteğe bağlıdır; eski veriler gösterilmez.")},
        {id:"agents",title:Language.text("Yerel ajan durum kaynağı"),state:Status.agentState(panel.presentationMode, agents?.agentFeedSupported, agents?.agentFeedEnabled, agents?.agentFeedStatus),hint:Language.text("Yalnız durum; oturumu açmaz veya onay vermez.")},
        {id:"mail",title:Language.text("Posta etkinliği"),state:Status.noticeState(panel.nativeShell, capabilities.privateTools, hub?.canListen, hub?.listening, !!panel.alertFeed),hint:Language.text("Masaüstü bildirimleri · gelen kutusu değil")},
        {id:"systemSettings",title:Language.text("Sistem Ayarları"),state:typeof desktop.systemSettingsCommands === "function" ? "unknown" : "unsupported",hint:Language.text("Yalnız sistemin bildirdiği seçenekler; arama veya denetimlerden açılır.")}
    ]
    function label(state) {
        switch(state) {
        case "ready": return Language.text("Hazır")
        case "local": return Language.text("Yerel")
        case "checking": return Language.text("Bakılıyor…")
        case "off": return Language.text("Kapalı")
        case "private": return Language.text("Özel")
        case "unsupported": return Language.text("Desteklenmiyor")
        case "unknown": return Language.text("Doğrulanmadı")
        case "preview": return Language.text("Yalnız önizleme")
        default: return Language.text("Kullanılamıyor")
        }
    }
    function tone(state) {
        return state === "ready" || state === "local" ? (Look.light ? "#176b3a" : "#83e6ae") : state === "unavailable" || state === "unknown" || state === "preview" || state === "checking" ? (Look.light ? "#875109" : "#efc17b") : Look.quiet
    }
    spacing: Look.gap
    PanelButton {
        objectName: "capabilitiesToggle"
        Layout.fillWidth: true
        Layout.preferredHeight: Look.controlHeight
        text: Language.text("Platform desteği") + " · " + capabilities.host
        symbol:capabilities.expanded ? "up" : "down"
        onClicked: capabilities.expanded = !capabilities.expanded
    }
    Text {
        visible: capabilities.expanded
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        color: Look.quiet
        text: Language.text("Bu liste mevcut aracıları gösterir; gerçek donanım testi yerine geçmez.")
        font {family:Look.family;pixelSize:Look.captionSize}
    }
    IntegrationSummaryPane {
        panel: capabilities.panel
        active: capabilities.expanded && capabilities.wanted && capabilities.visible
        visible: capabilities.expanded
    }
    Repeater {
        model: capabilities.expanded ? capabilities.rows : []
        delegate: PanelCard {
            id: row
            required property var modelData
            readonly property string stateCode: modelData.state
            objectName: "capability-" + modelData.id
            Layout.fillWidth: true
            Layout.preferredHeight: details.implicitHeight + 2 * Look.gap
            ColumnLayout {
                id: details
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: Look.gap }
                spacing: Look.unit
                GridLayout {
                    id: heading
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    columns: 2
                    columnSpacing: Look.gap
                    rowSpacing: Look.unit
                    // Never sacrifice the capability name to its (potentially
                    // long) status. Stack the status when either cannot fit.
                    readonly property bool stacked: width < titleLabel.implicitWidth + stateLabel.implicitWidth + columnSpacing
                    Text {
                        id: titleLabel
                        Layout.row: 0; Layout.column: 0; Layout.columnSpan: heading.stacked ? 2 : 1
                        Layout.fillWidth: true; Layout.minimumWidth: 0
                        text: row.modelData.title; color: Look.ink
                        wrapMode: Text.Wrap; textFormat: Text.PlainText
                        font {family:Look.family;pixelSize:Look.bodySize;weight:Font.DemiBold}
                    }
                    RowLayout {
                        id: stateLabel
                        Layout.row: heading.stacked ? 1 : 0; Layout.column: heading.stacked ? 0 : 1
                        Layout.columnSpan: heading.stacked ? 2 : 1
                        Layout.fillWidth: heading.stacked
                        spacing: Look.unit
                        Rectangle { Layout.preferredWidth: Look.unit*2; Layout.preferredHeight: Look.unit*2; radius: width/2; color: capabilities.tone(row.stateCode) }
                        Text {
                            Layout.fillWidth: heading.stacked; Layout.minimumWidth: 0
                            text: capabilities.label(row.stateCode); color: capabilities.tone(row.stateCode); wrapMode: Text.Wrap
                            font {family:Look.family;pixelSize:Look.captionSize;weight:Font.Medium}
                        }
                    }
                }
                Text { Layout.fillWidth:true; text:row.modelData.hint; wrapMode:Text.WordWrap; textFormat:Text.PlainText; color:Look.quiet; font {family:Look.family;pixelSize:Look.captionSize} }
            }
        }
    }
}
