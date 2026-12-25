pragma ComponentBehavior: Bound
import QtQuick
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page
    required property var panel
    readonly property var recorder: panel.recorder
    readonly property var outputs: Array.from(desktop.panelOutputs ?? [])
    readonly property bool running: recorder?.recording ?? false
    spacing: 10

    SectionHeading { panel: page.panel; title: Language.text("Ekran kaydı"); Layout.fillWidth: true }

    Flow {
        Layout.fillWidth: true
        visible: page.outputs.length > 1
        spacing: 6
        Repeater {
            model: page.outputs
            PanelButton {
                required property string modelData
                objectName: "recordOutput-" + modelData
                height: 30
                enabled: !page.running
                text: desktop.outputLabel?.(modelData) ?? modelData
                symbol: "windows"
                iconSize: 13
                accent: page.panel.accent
                selected: page.panel.recordTarget === modelData
                onClicked: page.panel.recordOutput = modelData
            }
        }
    }
    CompactCheckBox {
        objectName: "recordSound"
        enabled: !page.running
        text: Language.text("Bilgisayarın sesi")
        checked: page.panel.recordSound
        onToggled: page.panel.recordSound = checked
    }
    CompactCheckBox {
        objectName: "recordMicrophone"
        enabled: !page.running
        text: Language.text("Mikrofon")
        checked: page.panel.recordMicrophone
        onToggled: page.panel.recordMicrophone = checked
    }
    PanelButton {
        objectName: "recordToggle"
        Layout.fillWidth: true
        Layout.preferredHeight: 38
        enabled: page.recorder?.available ?? false
        text: page.running ? Language.text("Durdur ve kaydet") + " · " + page.panel.recordTime : Language.text("Kaydı başlat")
        symbol: page.running ? "stop" : "record"
        iconInk: "#ff5c5c"
        accent: page.running ? "#ff5c5c" : page.panel.accent
        selected: true
        onClicked: page.panel.toggleRecording()
    }
    Text {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: page.recorder?.available ? Language.text("Meta+Shift+R de başlatır ve durdurur. Kayıtlar Videolar/Screencasts klasörüne gider.")
            : Language.text("Kayıt için gpu-screen-recorder programı gerekir.")
        color: page.panel.muted
        font { family: page.panel.typeface; pixelSize: 10 }
    }
    Item { Layout.fillHeight: true }
}
