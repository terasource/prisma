pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

// Before a program goes: what exactly leaves the computer, and what stays.
ColumnLayout {
    id: page
    required property var panel
    required property var app
    signal finished()
    readonly property var source: panel.removal
    readonly property var plan: source?.plan?.id === app?.id ? source.plan : ({})
    readonly property string stage: plan.id ? source.stage : "looking"
    readonly property string kind: stage === "looking" ? "" : plan.kind ?? ""
    readonly property bool possible: kind !== "" && kind !== "none"
    readonly property var extras: Array.from(plan.extras ?? [])
    readonly property var others: Array.from(plan.others ?? [])
    spacing: 10
    function size(bytes) { return Language.locale().formattedDataSize(bytes ?? 0, 1, Locale.DataSizeSIFormat) }
    function names(list, most) {
        const all = Array.from(list ?? [])
        return all.slice(0, most).join(", ") + (all.length > most ? Language.text(" ve %1 tane daha").arg(all.length - most) : "")
    }
    readonly property string origin: kind === "package" ? Language.text("Paket") + " · " + plan.package
        : kind === "flatpak" ? "Flatpak · " + plan.package
        : kind === "steam" ? Language.text("Steam oyunu")
        : kind === "shortcut" ? (plan.program ? "AppImage" : Language.text("Kısayol")) : ""
    readonly property string words: stage === "looking" ? Language.text("Bakılıyor…")
        : kind === "package" ? Language.text("Program bilgisayardan kaldırılır. Sana ait ayarlar ve dosyalar kalır. Sistem parolanı sorar.")
        : kind === "flatpak" ? Language.text("Program bilgisayardan kaldırılır. Sana ait ayarlar ve dosyalar kalır.")
        : kind === "steam" ? Language.text("Steam açılır ve oyunu silmek için sana bir kez daha sorar.")
        : kind === "shortcut" ? (plan.program ? Language.text("Program dosyası ve kısayolu çöpe gider. Çöpten geri alabilirsin.")
            : Language.text("Bu yalnız bir kısayol. Çöpe gider, açtığı program bilgisayarda kalır."))
        : plan.why === "prizma" ? Language.text("Prizma kendini buradan kaldıramaz.")
        : plan.why === "needed" ? Language.text("Kaldırılamaz, şunlar ona ihtiyaç duyuyor: %1").arg(names(plan.neededBy, 6))
        : plan.why === "system" ? Language.text("Bu sistemde paketleri kaldırmak desteklenmiyor. Yazılım merkezini kullan.")
        : plan.why === "unowned" ? Language.text("Hangi pakete ait olduğu bulunamadı, bu yüzden kaldırılamaz.")
        : Language.text("Bu program kaldırılamıyor.")
    Component.onCompleted: source?.look(app.id)
    Component.onDestruction: source?.forget()

    component Words: Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: page.panel.ink
        font { family: page.panel.typeface; pixelSize: Look.bodySize }
    }

    PanelCard {
        Layout.fillWidth: true
        Layout.preferredHeight: 74
        RowLayout {
            anchors { fill: parent; margins: 13 }
            spacing: Look.inset
            AppIcon { Layout.preferredWidth: 44; Layout.preferredHeight: 44; icon: page.app?.icon ?? ""; name: page.app?.name ?? "" }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Words { text: page.app?.name ?? ""; wrapMode: Text.NoWrap; elide: Text.ElideRight; font.pixelSize: Look.type(15); font.weight: Font.DemiBold }
                Words { visible: text !== ""; text: page.origin; wrapMode: Text.NoWrap; elide: Text.ElideMiddle; color: Look.quiet; font.pixelSize: Look.captionSize }
            }
            Text {
                objectName: "removalSize"
                visible: page.possible && page.plan.size > 0
                text: page.size(page.plan.size)
                color: "#d5d5d9"
                font { family: page.panel.typeface; pixelSize: Look.type(13); weight: Font.DemiBold; features: ({ "tnum": 1 }) }
            }
        }
    }
    Words { objectName: "removalWords"; text: page.words; lineHeight: 1.15 }
    Words {
        objectName: "removalOthers"
        visible: page.possible && page.others.length > 0
        text: Language.text("Aynı pakette olduğu için bunlar da gider: %1").arg(page.names(page.others, 8))
        color: "#ffb340"
    }
    CompactCheckBox {
        id: withExtras
        objectName: "removalExtras"
        visible: page.kind === "package" && page.extras.length > 0
        enabled: page.stage === "ready"
        text: Language.text("Artık gerekmeyen %1 paketi de kaldır · %2").arg(page.extras.length).arg(page.size(page.plan.extraSize))
    }
    Words {
        visible: withExtras.visible
        text: page.names(page.extras.map(extra => extra.name), 14)
        color: Look.quiet
        font.pixelSize: Look.captionSize
        maximumLineCount: 5
        elide: Text.ElideRight
    }
    Item { Layout.fillHeight: true }
    RowLayout {
        Layout.fillWidth: true
        spacing: Look.gap
        PanelButton {
            objectName: "removalCancel"
            Layout.fillWidth: true; Layout.preferredWidth: 100; Layout.preferredHeight: 40
            text: page.possible ? Language.text("Vazgeç") : Language.text("Geri dön")
            onClicked: page.finished()
        }
        PanelButton {
            objectName: "removalConfirm"
            visible: page.possible
            Layout.fillWidth: true; Layout.preferredWidth: 100; Layout.preferredHeight: 40
            enabled: page.stage === "ready"
            symbol: "trash"; iconSize: 15; iconInk: "#ff6961"
            text: page.stage === "removing" ? Language.text("Kaldırılıyor…") : page.kind === "steam" ? Language.text("Steam'de kaldır")
                : page.kind === "shortcut" ? Language.text("Çöpe at") : Language.text("Kaldır")
            onClicked: {
                const steam = page.kind === "steam"
                page.panel.statusText = ""
                page.panel.removing = page.app.name
                if (!page.source.remove(withExtras.visible && withExtras.checked)) page.panel.report(Language.text("Bu program kaldırılamıyor."))
                else if (steam) page.panel.mode = ""
            }
        }
    }
}
