pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// Packages with a newer version. Installing happens in a terminal, where the password is asked.
ColumnLayout {
    id: page
    required property var panel
    readonly property var source: panel.updates
    readonly property var packages: Array.from(source?.packages ?? [])
    readonly property var releases: typeof prizmaReleaseUpdates === "undefined" ? null : prizmaReleaseUpdates
    readonly property string releaseState: releases?.state ?? "disabled"
    readonly property string releaseError: releases?.errorKind ?? ""
    readonly property string freshPageUrl: releaseState === "available" ? releases?.releasePageUrl ?? "" : ""
    function releaseTimestamp(value) { return Language.locale().toString(new Date(value), "dd MMM HH:mm") }
    spacing: 9
    Component.onCompleted: source?.check(false)

    SectionHeading {
        panel: page.panel
        title: Language.text("Güncellemeler")
        Layout.fillWidth: true
        PanelButton {
            objectName: "updatesCheck"
            visible: page.source !== null
            Layout.preferredHeight: 28
            text: page.source?.busy ? Language.text("Bakılıyor…") : Language.text("Yeniden bak")
            enabled: page.source?.available === true && !page.source.busy
            onClicked: page.source.check(true)
        }
    }
    PanelCard {
        objectName: "prizmaReleaseCard"
        Layout.fillWidth: true
        Layout.preferredHeight: releaseColumn.implicitHeight + 20
        ColumnLayout {
            id: releaseColumn
            anchors { fill: parent; margins: 10 }
            spacing: 6
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: "Prizma · " + (page.releases?.currentVersion || Language.text("Geliştirme sürümü"))
                    textFormat: Text.PlainText; elide: Text.ElideRight
                    color: page.panel.ink
                    font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
                }
                PanelButton {
                    objectName: "prizmaReleaseCheck"
                    text: page.releaseState === "checking" ? Language.text("Bakılıyor…") : Language.text("Sürümü kontrol et")
                    Layout.preferredHeight: 27
                    visible: page.releaseState !== "disabled"
                    enabled: page.releaseState !== "checking"
                    onClicked: page.releases.check()
                }
            }
            Text {
                objectName: "prizmaReleaseStatus"
                Layout.fillWidth: true
                text: page.releaseState === "disabled" ? Language.text("Sürüm kaynağı henüz yapılandırılmamış.")
                    : page.releaseState === "checking" ? Language.text("Güncellemelere bakılıyor…")
                    : page.releaseState === "available" ? Language.text("Yeni sürüm: %1").arg(page.releases.latestVersion)
                    : page.releaseState === "current" ? Language.text("Yeni sürüm yok · Kaynak sürümü: %1").arg(page.releases?.latestVersion ?? "—")
                    : page.releaseState === "stale" ? Language.text("Sürüm bilgisi eskidi. Yeniden kontrol et.")
                    : page.releaseState === "error" ? (({
                        network: Language.text("Sürüm kaynağına ulaşılamadı."),
                        timeout: Language.text("Sürüm sorgusu zaman aşımına uğradı."),
                        tls: Language.text("Güvenli sürüm bağlantısı kurulamadı."),
                        http: Language.text("Sunucu geçerli sürüm yanıtı vermedi."),
                        redirect: Language.text("Beklenmeyen sürüm yönlendirmesi reddedildi."),
                        metadata: Language.text("Geçersiz veya çok büyük sürüm bilgisi.")
                    })[page.releaseError] ?? Language.text("Sürüm bilgisi alınamadı."))
                    : Language.text("Yalnızca isteğinle sürüm bilgisi alınır.")
                color: page.releaseState === "available" ? page.panel.accent : Look.soft
                textFormat: Text.PlainText; wrapMode: Text.Wrap
                font { family: page.panel.typeface; pixelSize: Look.bodySize }
            }
            Text {
                Layout.fillWidth: true
                visible: page.releaseState !== "disabled"
                text: Language.text("Kaynak: %1 · Otomatik kurulum yok").arg(page.releases?.sourceHost ?? "")
                color: Look.quiet; textFormat: Text.PlainText; elide: Text.ElideRight
                font { family: page.panel.typeface; pixelSize: Look.type(10) }
            }
            Text {
                objectName: "prizmaReleaseCheckTime"
                Layout.fillWidth: true
                visible: page.releaseState !== "disabled" && (page.releases?.lastCheckedAt ?? 0) > 0
                text: Language.text("Son kontrol: %1").arg(page.releaseTimestamp(page.releases?.lastCheckedAt ?? 0))
                    + (page.releaseState === "error" && (page.releases?.lastSuccessAt ?? 0) > 0
                        ? " · " + Language.text("Son geçerli bilgi: %1").arg(page.releaseTimestamp(page.releases.lastSuccessAt)) : "")
                color: Look.quiet; textFormat: Text.PlainText; elide: Text.ElideRight
                font { family: page.panel.typeface; pixelSize: Look.type(10) }
            }
            Text {
                objectName: "prizmaReleasePageHost"
                Layout.fillWidth: true
                visible: page.freshPageUrl !== ""
                text: Language.text("Sürüm sayfası: %1 · İmza doğrulaması yok").arg(page.releases?.pageHost ?? "")
                color: Look.quiet; textFormat: Text.PlainText; elide: Text.ElideRight
                font { family: page.panel.typeface; pixelSize: Look.type(10) }
            }
            ScrollView {
                objectName: "prizmaReleaseNotes"
                Layout.fillWidth: true
                Layout.preferredHeight: 65
                visible: page.releaseState === "available" && (page.releases?.notes ?? "").length > 0
                clip: true
                TextArea {
                    objectName: "prizmaReleaseNotesText"
                    text: page.releases?.notes ?? ""
                    readOnly: true; selectByMouse: true
                    textFormat: TextEdit.PlainText; wrapMode: TextEdit.Wrap
                    color: page.panel.ink; background: null
                    font { family: page.panel.typeface; pixelSize: Look.type(11) }
                    padding: 0
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: page.freshPageUrl !== ""
                PanelButton {
                    objectName: "prizmaReleaseOpen"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 29
                    text: Language.text("Resmî sürüm sayfası")
                    onClicked: {
                        if (!page.releases.openRelease()) page.panel.flash("refresh", Language.text("Sürüm sayfası açılamadı"), -1, "#ffad9d", 4000)
                    }
                }
                PanelButton {
                    objectName: "prizmaReleaseCopy"
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 29
                    text: Language.text("Sürüm bağlantısını kopyala")
                    iconOnly: true; symbol: "copy"
                    enabled: !!page.panel.clips && !page.panel.presentationMode && page.panel.tools?.clipboardPrivate !== true
                    onClicked: {
                        // The C++ property rechecks monotonic freshness; a stale
                        // result cannot be shared even before this view updates.
                        const url = page.releases?.releasePageUrl ?? ""
                        if (url && !page.panel.presentationMode && page.panel.tools?.clipboardPrivate !== true) page.panel.clips.copy(url)
                    }
                }
            }
        }
    }
    PanelCard {
        Layout.fillWidth: true
        Layout.preferredHeight: 34
        visible: page.source?.restartNeeded === true
        radius: Look.controlRadius
        Text {
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            verticalAlignment: Text.AlignVCenter
            text: Language.text("Çekirdek güncellendi. Bilgisayarı yeniden başlatman gerekiyor.")
            elide: Text.ElideRight
            color: "#f2c583"
            font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
        }
    }
    ListView {
        id: list
        objectName: "updatesList"
        visible: page.source !== null
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: Look.unit
        model: page.packages
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: Rectangle {
            id: row
            required property var modelData
            width: ListView.view.width
            height: 40
            radius: Look.controlRadius
            color: Look.card
            Column {
                anchors { left: parent.left; leftMargin: 12; right: parent.right; rightMargin: row.modelData.aur ? 50 : 12; verticalCenter: parent.verticalCenter }
                Text { width: parent.width; text: row.modelData.name; textFormat: Text.PlainText; elide: Text.ElideRight; color: page.panel.ink; font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold } }
                Text { width: parent.width; text: row.modelData.from + "  →  " + row.modelData.to; textFormat: Text.PlainText; elide: Text.ElideRight; color: Look.quiet; font { family: page.panel.typeface; pixelSize: Look.type(10) } }
            }
            Rectangle {
                visible: row.modelData.aur === true
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                width: 34; height: 18; radius: Look.corner(7)
                color: Look.chip
                Text { anchors.centerIn: parent; text: "AUR"; color: Look.soft; font { family: page.panel.typeface; pixelSize: Look.type(9); weight: Font.Bold } }
            }
        }
        EmptyState {
            anchors.centerIn: parent
            visible: list.count === 0
            symbol: page.source?.failed ? "wifi" : page.source?.busy || !page.source?.checkedAt ? "refresh" : "check"
            title: !page.source?.available ? Language.text("Bu bilgisayarda checkupdates kurulu değil.") : page.source.failed ? Language.text("Güncellemelere bakılamadı.")
                : page.source.busy || !page.source.checkedAt ? Language.text("Güncellemelere bakılıyor…") : Language.text("Her şey güncel.")
            hint: page.source?.available === false ? "pacman-contrib" : ""
        }
        ListFade { parent: list; list: list; z: 2 }
    }
    Item { Layout.fillHeight: true; visible: page.source === null }
    PanelButton {
        objectName: "updatesInstall"
        Layout.fillWidth: true
        Layout.preferredHeight: 38
        visible: list.count > 0
        text: Language.text("%1 paketi güncelle").arg(list.count)
        selected: true
        onClicked: {
            if (page.source.upgrade()) page.panel.mode = ""
            else page.panel.flash("refresh", Language.text("Terminal açılamadı"), -1, "#ffad9d", 4000)
        }
    }
}
