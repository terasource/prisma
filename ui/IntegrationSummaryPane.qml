pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "DiagnosticSummary.js" as Summary

// Explicit local snapshot. No probe, log/file access, permission prompt,
// network request or report submission is performed by this component.
PanelCard {
    id: card
    objectName: "integrationSummaryCard"
    required property var panel
    property bool active: true
    property string snapshot: ""
    readonly property bool blocked: !active || !visible || panel.safeMode === true
        || panel.presentationMode === true || panel.tools?.presentationMode === true
        || panel.tools?.clipboardPrivate === true
    readonly property var studio: typeof prizmaDeviceStudio === "undefined" ? null : prizmaDeviceStudio
    readonly property var releases: typeof prizmaReleaseUpdates === "undefined" ? null : prizmaReleaseUpdates
    readonly property bool canCopy: !blocked && snapshot !== "" && typeof panel.clips?.copy === "function"
        && panel.clips.available !== false
    property bool copyRequested: false
    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + 2 * Look.gap
    stain: "navy"

    function clearSnapshot() {
        snapshot = ""
        copyRequested = false
    }
    function previewSummary() {
        if (blocked) return
        snapshot = Summary.buildSummary({
            nativeShell: panel.nativeShell === true,
            os: Qt.platform.os,
            releaseVersion: releases?.currentVersion,
            appVersion: Qt.application?.version,
            kwinAvailable: panel.layouts?.available,
            hasOverview: !!panel.overview,
            checks: panel.overview?.integrationChecks,
            observations: panel.overview?.integrationObservations,
            obsSupported: !!studio && typeof studio.obsConnection === "string",
            obsConnection: studio?.obsConnection,
            obsReady: studio?.obsReady,
            obsConnectionAt: studio?.obsConnectionAt
        }, Date.now(), blocked)
        copyRequested = false
    }
    function copySummary() {
        if (!canCopy || blocked) return
        // Copy exactly the reviewed snapshot, not freshly collected data.
        panel.clips.copy(snapshot)
        copyRequested = true
    }
    onBlockedChanged: if (blocked) clearSnapshot()
    onVisibleChanged: if (!visible) clearSnapshot()

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Look.gap }
        spacing: Look.unit
        RowLayout {
            Layout.fillWidth: true; spacing: Look.gap
            SymbolIcon { Layout.preferredWidth: 16; Layout.preferredHeight: 16; name: "check"; ink: Look.quiet }
            Text {
                Layout.fillWidth: true
                text: Language.text("Tanı özeti")
                font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
                textFormat: Text.PlainText; elide: Text.ElideRight; color: Look.ink
            }
            PanelButton {
                objectName: "integrationSummaryPreview"
                Layout.preferredHeight: 28
                text: Language.text(card.snapshot ? "Yeni özet" : "Önizle")
                enabled: !card.blocked
                onClicked: card.previewSummary()
            }
            PanelButton {
                objectName: "integrationSummaryCopy"
                visible: card.snapshot !== "" && !card.blocked
                Layout.preferredHeight: 28
                Layout.preferredWidth: iconOnly ? 30 : implicitWidth
                iconOnly: card.width < 350
                text: Language.text("Kopyala")
                symbol: "clipboard"; enabled: card.canCopy
                onClicked: card.copySummary()
            }
            PanelButton {
                objectName: "integrationSummaryClose"
                visible: card.snapshot !== "" && !card.blocked
                iconOnly: true; symbol: "close"; text: Language.text("Kapat")
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                onClicked: card.clearSnapshot()
            }
        }
        Text {
            Layout.fillWidth: true
            text: Language.text(card.blocked ? "Özel veya sunum modunda özet hazırlanmaz."
                : "Yalnız durum kodları ve zamanlar. Yeni kontrol başlatmaz; otomatik gönderim yok.")
            wrapMode: Text.WordWrap; textFormat: Text.PlainText; color: Look.quiet
            font.pixelSize: Look.captionSize
        }
        ScrollView {
            id: summaryScroll
            visible: card.snapshot !== "" && !card.blocked
            Layout.fillWidth: true
            Layout.preferredHeight: 138
            contentWidth: availableWidth
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical.policy: ScrollBar.AsNeeded
            TextArea {
                id: summaryText
                objectName: "integrationSummaryText"
                width: summaryScroll.availableWidth
                text: card.blocked ? "" : card.snapshot
                readOnly: true; selectByMouse: true
                enabled: !card.blocked && text !== ""
                wrapMode: TextEdit.WrapAnywhere
                textFormat: TextEdit.PlainText
                color: Look.ink
                font { family: "monospace"; pixelSize: Look.captionSize }
                Accessible.name: Language.text("Tanı özeti")
                background: Rectangle { color: Look.raised; radius: Look.smallRadius }
            }
        }
        Text {
            objectName: "integrationSummaryCopyStatus"
            visible: card.snapshot !== "" && !card.blocked && (card.copyRequested || !card.canCopy)
            Layout.fillWidth: true
            text: card.copyRequested ? Language.text("Kopyalama istendi")
                : !card.canCopy ? Language.text("Metni seçerek kopyalayabilirsin.") : ""
            textFormat: Text.PlainText; elide: Text.ElideRight
            color: Look.quiet; font.pixelSize: Look.captionSize
        }
    }
}
