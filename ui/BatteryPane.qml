pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language
import "ViewPresence.js" as ViewPresence
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    readonly property var source: typeof prizmaBattery === "undefined" ? null : prizmaBattery
    readonly property var battery: source?.state ?? ({state: panel.metrics?.batteryState, seconds: panel.metrics?.batterySeconds})
    readonly property int percent: battery.percent ?? panel.batteryPercent
    readonly property bool charging: battery.state ? battery.state === "charging" : panel.charging
    readonly property color tone: percent <= 20 && !charging ? "#ffad9d" : charging ? "#a5edc5" : panel.accent
    readonly property var devices: panel.session.devices ?? ({})
    property string problem: ""
    spacing: Look.gap
    Component.onCompleted: { if (source) ViewPresence.acquire(source, "watching"); panel.session.refreshDevices?.() }
    Component.onDestruction: if (source) ViewPresence.release(source, "watching")
    Connections {
        target: page.source
        ignoreUnknownSignals: true
        function onFailed(message) { page.problem = message }
    }

    readonly property string stateText: {
        const time = battery.seconds > 0 ? panel.durationText(battery.seconds) : ""
        if (battery.state === "unknown" || (!battery.state && panel.nativeShell)) return Language.text("Pil")
        if (battery.state === "charging") return time ? Language.text("Dolmasına %1").arg(time) : Language.text("Şarj oluyor")
        if (battery.state === "discharging") return time ? Language.text("Yaklaşık %1 yeter").arg(time) : Language.text("Pilden çalışıyor")
        if (battery.state === "full") return Language.text("Dolu, prize takılı")
        return Language.text("Prize takılı, şarj olmuyor")
    }

    SectionHeading { panel: page.panel; title: Language.text("Pil"); Layout.fillWidth: true }

    PanelCard {
        Layout.fillWidth: true
        Layout.preferredHeight: 92
        accent: page.tone
        light: 0.35
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 13
            spacing: 9
            RowLayout {
                Layout.fillWidth: true
                spacing: 11
                Text {
                    objectName: "batteryPercent"
                    text: page.percent + "%"
                    color: page.panel.ink
                    font { family: page.panel.typeface; pixelSize: Look.type(30); weight: Font.DemiBold; letterSpacing: -0.8 }
                }
                Text {
                    objectName: "batteryState"
                    Layout.fillWidth: true
                    text: page.stateText
                    elide: Text.ElideRight
                    color: page.panel.muted
                    font { family: page.panel.typeface; pixelSize: Look.bodySize }
                }
                SymbolIcon {
                    Layout.preferredWidth: 26; Layout.preferredHeight: 26
                    name: page.charging ? "charging" : "battery"
                    ink: page.tone
                }
            }
            GlowBar { Layout.fillWidth: true; Layout.preferredHeight: 6; tone: page.tone; progress: page.percent / 100 }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: !!page.source
        spacing: 7
        Repeater {
            model: [
                { value: page.battery.watts > 0.05 ? Language.locale().toString(page.battery.watts, "f", 1) + " W" : "—",
                  label: page.charging ? Language.text("şarj gücü") : Language.text("tüketim") },
                { value: page.battery.health >= 0 ? page.battery.health + "%" : "—", label: Language.text("pil sağlığı") },
                { value: page.battery.full > 0 ? Language.locale().toString(page.battery.full, "f", 0) + " Wh" : "—",
                  label: page.battery.design > 0 ? Language.text("yeniyken %1").arg(Math.round(page.battery.design)) : Language.text("kapasite") }
            ]
            PanelCard {
                id: fact
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 80
                Layout.preferredHeight: 52
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 2
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: fact.modelData.value
                        color: page.panel.ink
                        font { family: page.panel.typeface; pixelSize: Look.type(15); weight: Font.DemiBold }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: fact.modelData.label
                        color: page.panel.muted
                        font { family: page.panel.typeface; pixelSize: Look.type(10) }
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: page.battery.limitable === true
        spacing: 10
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Text {
                Layout.fillWidth: true
                text: page.battery.limit > 0 ? Language.text("%%1 dolunca dur").arg(page.battery.limit) : Language.text("Şarjı sınırla")
                color: page.panel.ink
                font { family: page.panel.typeface; pixelSize: Look.bodySize; weight: Font.DemiBold }
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: Language.text("Hep prizdeysen pilin daha yavaş yaşlanır.")
                color: page.panel.muted
                font { family: page.panel.typeface; pixelSize: Look.type(10) }
            }
        }
        PanelSwitch {
            objectName: "batteryLimit"
            Layout.preferredWidth: 38
            Layout.minimumWidth: 38
            Accessible.name: Language.text("Şarjı sınırla")
            checked: page.battery.limited === true
            onToggled: {
                page.problem = ""
                page.source.limitCharge(checked)
                checked = Qt.binding(() => page.battery.limited === true)
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: (page.devices.powerProfiles?.length ?? 0) > 0
        spacing: 6
        Repeater {
            model: [["power-saver", Language.text("Tasarruf")], ["balanced", Language.text("Dengeli")], ["performance", Language.text("Performans")]]
            PanelButton {
                required property var modelData
                visible: Array.from(page.devices.powerProfiles ?? []).includes(modelData[0])
                objectName: "batteryProfile-" + modelData[0]
                Layout.fillWidth: true
                Layout.preferredWidth: 80
                Layout.preferredHeight: 31
                text: modelData[1]
                accent: page.panel.accent
                selected: page.devices.powerProfile === modelData[0]
                onClicked: if (!selected) page.panel.session.setPowerProfile(modelData[0])
            }
        }
    }
    Text {
        Layout.fillWidth: true
        visible: text !== ""
        text: page.problem
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: "#ffd0bc"
        font { family: page.panel.typeface; pixelSize: Look.type(10) }
    }
    Item { Layout.fillHeight: true }
}
