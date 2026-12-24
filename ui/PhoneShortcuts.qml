pragma ComponentBehavior: Bound
import QtQuick
import "Language.js" as Language
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kdeconnect 1.0 as Connect

ColumnLayout {
    id: root
    property string deviceId: ""
    readonly property var apps: typeof desktop !== "undefined" && typeof desktop.allApps === "function" ? desktop.allApps() : []
    readonly property string launchCommand: chooser.currentValue ? prizmaDeviceStudio.phoneLaunchCommand(chooser.currentValue) : ""
    Connect.CommandsModel { id: commands; deviceId: root.deviceId }

    Label {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: Language.text("Telefondaki Komut çalıştır menüsüne bir uygulama veya oyun ekleyin.")
    }
    RowLayout {
        Layout.fillWidth: true
        PanelComboBox {
            id: chooser
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            model: root.apps
            textRole: "name"
            valueRole: "id"
            currentIndex: -1
            displayText: currentText || Language.text("Uygulama veya oyun seçin")
        }
        PanelButton {
            text: Language.text("Ekle")
            symbol: "plus"
            readonly property bool alreadyAdded: {
                for (let i = 0; i < configured.count; ++i) {
                    if (configured.itemAt(i)?.command === root.launchCommand) return true
                }
                return false
            }
            enabled: root.deviceId !== "" && root.launchCommand !== "" && !alreadyAdded
            onClicked: commands.addCommand(chooser.currentText, root.launchCommand)
        }
    }
    Label {
        visible: chooser.currentIndex >= 0 && !root.launchCommand
        text: Language.text("Kısayol oluşturmak için gtk-launch gerekli.")
    }
    Repeater {
        id: configured
        model: commands
        RowLayout {
            id: entry
            required property string name
            required property string command
            required property int index
            visible: command === root.launchCommand
            Layout.fillWidth: true
            Label { Layout.fillWidth: true; text: entry.name + Language.text(" · Telefona eklendi"); elide: Text.ElideRight }
            PanelButton {
                text: Language.text("Kaldır")
                onClicked: commands.removeCommand(entry.index)
            }
        }
    }
}
