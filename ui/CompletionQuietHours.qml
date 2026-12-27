import QtQuick
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "NotificationFilters.js" as NotificationFilters

// Local, explicit schedule editor. Draft times do not alter the persisted pair
// until Apply; selecting another settings page or a privacy transition clears drafts.
Item {
    id: quietHours
    required property var panel
    property bool highlighted: false
    objectName: "completionQuietHoursRow"
    Layout.fillWidth: true
    implicitHeight: contents.implicitHeight
    readonly property bool offered: !quietHours.panel.nativeShell && !!quietHours.panel.promptNotifications
        && quietHours.panel.promptNotifications.completionPopups !== undefined
    readonly property string searchLabel: Language.text("AI bildirimleri için sessiz saatler")
    property bool wanted: offered
    visible: wanted
    enabled: !quietHours.panel.safeMode && !quietHours.panel.presentationMode
        && quietHours.panel.tools?.clipboardPrivate !== true
    readonly property var stored: NotificationFilters.completionQuietRange(quietHours.panel.completionQuietHours)
    readonly property var candidate: NotificationFilters.completionQuietSchedule(quietStart.text, quietEnd.text)
    function resetDraft() {
        quietStart.text = stored?.start ?? "22:00"
        quietEnd.text = stored?.end ?? "08:00"
    }
    Component.onCompleted: resetDraft()
    onStoredChanged: if (quietStart && quietEnd) resetDraft()
    onVisibleChanged: if (quietStart && quietEnd) resetDraft()
    onEnabledChanged: if (!enabled && quietStart && quietEnd) resetDraft()
    ColumnLayout {
        id: contents
        anchors.fill: parent
        spacing: Look.gap
        Text {
            Layout.fillWidth: true
            text: quietHours.searchLabel
            color: quietHours.panel.ink
            font { family: quietHours.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
            wrapMode: Text.WordWrap
        }
        Text {
            Layout.fillWidth: true
            text: Language.text("Yalnız tamamlanan AI yanıtları; onaylar, uyarılar ve geçmiş etkilenmez.")
            color: Look.quiet
            font { family: quietHours.panel.typeface; pixelSize: Look.captionSize }
            wrapMode: Text.WordWrap
        }
        Text {
            objectName: "completionQuietStatus"
            Layout.fillWidth: true
            text: quietHours.stored ? (quietHours.panel.completionQuietNow
                ? Language.text("%1–%2 · şu an sessiz").arg(quietHours.stored.start).arg(quietHours.stored.end)
                : Language.text("%1–%2 · şu an dışında").arg(quietHours.stored.start).arg(quietHours.stored.end))
                : quietHours.panel.completionQuietHours !== "" ? Language.text("Geçersiz sessiz saatler · devre dışı")
                : Language.text("Sessiz saatler kapalı")
            color: Look.quiet
            font { family: quietHours.panel.typeface; pixelSize: Look.captionSize }
            wrapMode: Text.WordWrap
        }
        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text { text: Language.text("Sessiz başlangıç"); color: Look.quiet; font.pixelSize: Look.captionSize }
                PanelTextField {
                    id: quietStart
                    objectName: "completionQuietStart"
                    Layout.fillWidth: true
                    maximumLength: 5
                    placeholderText: "HH:mm"
                    Accessible.name: Language.text("Sessiz başlangıç")
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text { text: Language.text("Sessiz bitiş"); color: Look.quiet; font.pixelSize: Look.captionSize }
                PanelTextField {
                    id: quietEnd
                    objectName: "completionQuietEnd"
                    Layout.fillWidth: true
                    maximumLength: 5
                    placeholderText: "HH:mm"
                    Accessible.name: Language.text("Sessiz bitiş")
                }
            }
        }
        Text {
            Layout.fillWidth: true
            text: Language.text("Yerel saat · SS:DD · geceyi aşabilir; iki saat farklı olmalı.")
            color: quietHours.candidate === null ? quietHours.panel.accent : Look.quiet
            font { family: quietHours.panel.typeface; pixelSize: Look.captionSize }
            wrapMode: Text.WordWrap
        }
        RowLayout {
            Layout.fillWidth: true
            PanelButton {
                objectName: "completionQuietApply"
                Layout.fillWidth: true
                fontSize: 11
                text: quietHours.stored ? Language.text("Saatleri güncelle") : Language.text("Sessiz saatleri etkinleştir")
                enabled: quietHours.candidate !== null && quietHours.candidate !== quietHours.panel.completionQuietHours
                onClicked: if (quietHours.enabled && quietHours.candidate !== null)
                    quietHours.panel.completionQuietHours = quietHours.candidate
            }
            PanelButton {
                objectName: "completionQuietReset"
                Layout.fillWidth: true
                fontSize: 11
                text: Language.text("Kapat ve sıfırla")
                enabled: quietHours.panel.completionQuietHours !== "" || quietStart.text !== "22:00" || quietEnd.text !== "08:00"
                onClicked: if (quietHours.enabled) {
                    quietHours.panel.completionQuietHours = ""
                    quietHours.resetDraft()
                }
            }
        }
    }
    Rectangle { anchors.fill: parent; radius: Look.corner(8); color: "transparent"; border.color: quietHours.panel.accent; border.width: 1; visible: quietHours.highlighted }
}
