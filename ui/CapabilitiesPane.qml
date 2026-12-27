pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "."
import "Language.js" as Language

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
    readonly property string host: panel.nativeShell ? (Qt.platform.os === "windows" ? "Windows" : panel.islandOnly ? "macOS" : "Qt native preview") : "KDE / Linux"
    readonly property var rows: [
        {id:"dock",title:Language.text("Alt bar"),state:panel.islandOnly ? "unsupported" : "ready",hint:panel.islandOnly ? Language.text("Sistemin Dock'u korunuyor.") : Language.text("Prizma'nın kendi barı; sistem kabuğu değiştirilmez.")},
        {id:"resume",title:Language.text("Çalışma alanına dön"),state: panel.nativeShell || layouts?.resumeEnabled === undefined ? "unsupported" : layouts.available === false ? "unavailable" : layouts.resumeEnabled ? "ready" : "off",hint:Language.text("Yalnız doğrulanmış canlı pencereler; açık önizleme gerekir.")},
        {id:"tile",title:Language.text("Seçili pencereleri döşe"),state:typeof layouts?.previewTile !== "function" ? "unsupported" : layouts.available === false ? "unavailable" : "ready",hint:Language.text("Seçim, önizleme ve geri alma.")},
        {id:"desktop",title:Language.text("Masaüstünü göster"),state:layouts?.showDesktopSupported === true ? "ready" : panel.islandOnly ? "unsupported" : "unavailable",hint:Language.text("Yalnız işletim sisteminin kendi komutuyla.")},
        {id:"wallpaper",title:Language.text("Duvar kâğıdını izle"),state:!Look.wallpaperAvailable ? "unavailable" : Look.get("wallpaperAccent") ? "ready" : "off",hint:Language.text("Kaynak yoksa seçili tema kullanılır.")},
        {id:"audio",title:Language.text("Ses denetimleri"),state:panel.session?.audioReady === true ? "ready" : "unavailable",hint:Language.text("Ses aygıtı hazır olduğunda denetimler açılır.")},
        {id:"notifications",title:Language.text("Bildirim geçmişi"),state:panel.presentationMode ? "private" : panel.nativeShell ? hub?.canListen === true ? hub.listening ? "ready" : "off" : "unsupported" : panel.alertFeed ? "unknown" : "unavailable",hint:Language.text("İzin ve bağlantı durumu aracıya bağlıdır.")},
        {id:"clipboard",title:Language.text("Pano geçmişi"),state:panel.presentationMode || tools?.clipboardPrivate === true ? "private" : tools?.clipboardEnabled === true || (!panel.nativeShell && panel.clips?.available === true) ? "ready" : "off",hint:Language.text("Özel ve sunum modları geçmişi gizler.")},
        {id:"capture",title:Language.text("Ekran görüntüsü"),state:tools?.captureAvailable === true ? "ready" : "unavailable",hint:Language.text("Yerel yakalama aracı yoksa işlem yapılmaz.")},
        {id:"calendar",title:Language.text("Yerel ICS takvim"),state:typeof panel.planner?.previewIcs === "function" ? "ready" : "unsupported",hint:Language.text("Dosyayı seçip önizledikten sonra içe aktarılır.")},
        {id:"ai",title:Language.text("Özel AI limit kaynağı"),state:limit?.customFeedSupported !== true ? "unsupported" : limit.customFeedEnabled !== true ? "off" : limit.customFeedStatus === "ready" ? "ready" : "unavailable",hint:Language.text("Kaynak isteğe bağlıdır; eski veriler gösterilmez.")}
    ]
    function label(state) {
        switch(state) {
        case "ready": return Language.text("Hazır")
        case "off": return Language.text("Kapalı")
        case "private": return Language.text("Özel")
        case "unsupported": return Language.text("Desteklenmiyor")
        case "unknown": return Language.text("Doğrulanmadı")
        default: return Language.text("Kullanılamıyor")
        }
    }
    function tone(state) {
        return state === "ready" ? (Look.light ? "#176b3a" : "#83e6ae") : state === "unavailable" || state === "unknown" ? (Look.light ? "#875109" : "#efc17b") : Look.quiet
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
                RowLayout {
                    Layout.fillWidth: true; spacing: Look.gap
                    Text { Layout.fillWidth:true; text:row.modelData.title; color:Look.ink; elide:Text.ElideRight; textFormat:Text.PlainText; font {family:Look.family;pixelSize:Look.bodySize;weight:Font.DemiBold} }
                    Rectangle { width:Look.unit*2; height:width; radius:width/2; color:capabilities.tone(row.stateCode) }
                    Text { text:capabilities.label(row.stateCode); color:capabilities.tone(row.stateCode); font {family:Look.family;pixelSize:Look.captionSize;weight:Font.Medium} }
                }
                Text { Layout.fillWidth:true; text:row.modelData.hint; wrapMode:Text.WordWrap; textFormat:Text.PlainText; color:Look.quiet; font {family:Look.family;pixelSize:Look.captionSize} }
            }
        }
    }
}
