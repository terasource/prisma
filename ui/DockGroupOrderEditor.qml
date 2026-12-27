pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "DockReadings.js" as Readings

// Shared global/local presentation editor. The owning view controls the
// authority and persistence; this component only emits explicit edits.
ColumnLayout {
    id: editor
    required property var order
    required property string objectPrefix
    required property string heading
    property string hint: ""
    property string resetText: Language.text("Grup sırasını sıfırla")
    property bool customized: false
    property bool editable: true
    signal orderEdited(string value)
    signal resetRequested()
    readonly property var names: ({apps:Language.text("Uygulamalar"), status:Language.text("Bilgiler"),
        tray:Language.text("Bildirim alanı"), clock:Language.text("Saat")})
    Layout.fillWidth: true
    spacing: 2

    function move(group, step, keyboard) {
        if (!editable) return
        const target = order.indexOf(group) + step
        if (target < 0 || target >= order.length) return
        orderEdited(Readings.moveGroup(order, group, step).join(","))
        // A changed model can destroy its delegates. Only refocus the exact
        // moved group if the owner accepted the edit.
        if (keyboard) Qt.callLater(() => {
            const row = entries.itemAt(target)
            if (row?.modelData === group) row.focusMove(step)
        })
    }
    Text {
        Layout.fillWidth: true; Layout.topMargin: 6
        text: editor.heading
        color: Look.ink; font { family: Look.family; pixelSize: Look.bodySize; weight: Font.DemiBold }
    }
    Text {
        Layout.fillWidth: true
        visible: !!editor.hint
        text: editor.hint
        color: Look.quiet; font { family: Look.family; pixelSize: Look.captionSize }
        wrapMode: Text.WordWrap
    }
    Repeater {
        id: entries
        model: editor.order
        delegate: RowLayout {
            id: groupRow
            required property string modelData
            required property int index
            Layout.fillWidth: true
            function focusMove(step) {
                const preferred = step < 0 ? groupLeft : groupRight
                const alternative = step < 0 ? groupRight : groupLeft
                if (preferred.enabled) preferred.forceActiveFocus()
                else if (alternative.enabled) alternative.forceActiveFocus()
            }
            Text {
                Layout.fillWidth: true
                text: (groupRow.index + 1) + ". " + editor.names[groupRow.modelData]
                color: Look.ink; font { family: Look.family; pixelSize: Look.bodySize }
                elide: Text.ElideRight
            }
            PanelButton {
                id: groupLeft
                objectName: editor.objectPrefix + "Left-" + groupRow.modelData
                Layout.preferredWidth: 30; Layout.preferredHeight: 28
                iconOnly: true; iconSize: 14; symbol: "back"
                text: editor.names[groupRow.modelData] + " · " + Language.text("Bir sola taşı")
                enabled: groupRow.index > 0 && editor.editable
                onClicked: editor.move(groupRow.modelData, -1, activeFocus)
            }
            PanelButton {
                id: groupRight
                objectName: editor.objectPrefix + "Right-" + groupRow.modelData
                Layout.preferredWidth: 30; Layout.preferredHeight: 28
                iconOnly: true; iconSize: 14; symbol: "forward"
                text: editor.names[groupRow.modelData] + " · " + Language.text("Bir sağa taşı")
                enabled: groupRow.index < 3 && editor.editable
                onClicked: editor.move(groupRow.modelData, 1, activeFocus)
            }
        }
    }
    PanelButton {
        objectName: editor.objectPrefix + "Reset"
        visible: editor.customized
        Layout.fillWidth: true; Layout.preferredHeight: 28
        text: editor.resetText; symbol: "refresh"
        enabled: editor.editable
        onClicked: editor.resetRequested()
    }
}
