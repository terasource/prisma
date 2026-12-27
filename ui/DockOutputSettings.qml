pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "."
import "Language.js" as Language
import "DockOutputProfiles.js" as Profiles
import "DockReadings.js" as Readings

// Settings for an explicitly selected, currently unique connector slot. These
// choices do not describe a monitor serial number or change window placement.
ColumnLayout {
    id: options
    required property var panel
    property bool wanted: true
    visible: wanted
    property var requested: null
    readonly property var targets: panel.dockOutputTargets
    readonly property var selected: targets.find(row => Profiles.sameTarget(requested, row)) ?? null
    readonly property bool editable: !panel.safeMode && !!panel.dockOutputProfileState && !!selected
    readonly property bool privateMode: panel.presentationMode || panel.tools?.clipboardPrivate === true
    readonly property var visual: selected ? panel.dockVisualForOutput(selected.name)
        : ({ size: panel.dockSize, gap: Look.get("dockGap"), localSize: false, localGap: false, groupOrder: Look.get("dockGroupOrder"), localGroupOrder: false, alignment: Look.get("dockPlace"), localAlignment: false, edge: Look.get("dockTop") ? "top" : "bottom", localEdge: false, canHide: false, outputHidden: false, localVisibility: false })
    spacing: Look.unit

    RowLayout {
        Layout.fillWidth: true
        spacing: Look.gap
        Text {
            Layout.fillWidth: true
            text: Language.text("Ekran çıkışı")
            color: Look.ink
            font { family: Look.family; pixelSize: Look.bodySize }
            elide: Text.ElideRight
        }
        PanelComboBox {
            id: choices
            objectName: "dockOutputProfileChoice"
            Layout.preferredWidth: 192
            Layout.minimumWidth: 0
            enabled: options.targets.length > 0 && !options.panel.safeMode
            model: [Language.text("Ekran seç")].concat(options.targets.map(Profiles.displayName))
            Accessible.name: Language.text("Ekrana özel alt bar çıkışı")
            function syncIndex() {
                currentIndex = options.selected ? options.targets.findIndex(row => Profiles.sameTarget(row, options.selected)) + 1 : 0
            }
            Component.onCompleted: syncIndex()
            onModelChanged: Qt.callLater(syncIndex)
            Connections { target: options; function onSelectedChanged() { choices.syncIndex() } }
            onActivated: index => options.requested = index > 0 ? options.targets[index - 1] : null
        }
    }
    Text {
        Layout.fillWidth: true
        text: Language.text(!options.targets.length ? "Belirsiz veya bağlı olmayan ekranlar genel ayarı kullanır."
            : selected && !selected.model && !selected.manufacturer ? "Model bilinmiyor; bağlantı adı kullanılır."
            : "Bağlantı ve model eşleşir; belirsizse genel ayar kullanılır.")
        color: Look.quiet
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        font { family: Look.family; pixelSize: Look.captionSize }
    }

    component Preference: RowLayout {
        id: preference
        required property string field
        required property string objectPrefix
        required property string label
        required property int minimum
        required property int maximum
        required property int settingValue
        required property bool customValue
        property string suffix: ""
        Layout.fillWidth: true
        visible: !!options.selected
        enabled: options.editable
        spacing: Look.unit
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 1
            Text {
                Layout.fillWidth: true
                text: preference.label
                color: Look.ink
                font { family: Look.family; pixelSize: Look.bodySize }
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: Language.text(preference.customValue ? "Ekrana özel" : "Genel ayar")
                color: Look.quiet
                font { family: Look.family; pixelSize: Look.captionSize }
                elide: Text.ElideRight
            }
        }
        PanelButton {
            objectName: preference.objectPrefix + "Reset"
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            iconOnly: true; symbol: "undo"; iconSize: 13
            text: Language.text("Genel ayara dön")
            enabled: preference.customValue && options.editable
            onClicked: options.panel.setDockOutputPreference(options.selected, preference.field, null)
        }
        PanelSlider {
            objectName: preference.objectPrefix
            Layout.preferredWidth: 105
            Layout.minimumWidth: 64
            Layout.preferredHeight: 26
            from: preference.minimum; to: preference.maximum; stepSize: 1
            value: preference.settingValue
            accent: options.panel.accent
            Accessible.name: preference.label
            onMoved: options.panel.setDockOutputPreference(options.selected, preference.field, Math.round(value))
        }
        Text {
            Layout.preferredWidth: 35
            horizontalAlignment: Text.AlignRight
            text: preference.settingValue + preference.suffix
            color: Look.ink
            font { family: Look.family; pixelSize: Look.captionSize }
        }
    }
    Preference {
        field: "size"; objectPrefix: "dockOutputSize"; label: Language.text("Ekrana özel boyut")
        minimum: 60; maximum: 130; suffix: "%"
        settingValue: options.visual.size
        customValue: options.visual.localSize
    }
    Preference {
        field: "gap"; objectPrefix: "dockOutputGap"; label: Language.text("Ekrana özel ikon aralığı")
        minimum: 0; maximum: 16; suffix: " px"
        settingValue: options.visual.gap
        customValue: options.visual.localGap
    }
    component ChoicePreference: RowLayout {
        id: preference
        required property string field
        required property string objectPrefix
        required property string label
        required property var values
        required property var labels
        required property string settingValue
        required property bool customValue
        readonly property int choiceIndex: values.indexOf(settingValue)
        Layout.fillWidth: true
        visible: !!options.selected
        enabled: options.editable && !options.privateMode
        spacing: Look.unit
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 1
            Text {
                Layout.fillWidth: true
                text: preference.label
                color: Look.ink
                font { family: Look.family; pixelSize: Look.bodySize }
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: Language.text(preference.customValue ? "Ekrana özel" : "Genel ayar") + " · "
                    + (preference.labels[preference.choiceIndex] ?? "")
                color: Look.quiet
                font { family: Look.family; pixelSize: Look.captionSize }
                elide: Text.ElideRight
            }
        }
        PanelButton {
            objectName: preference.objectPrefix + "Reset"
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            iconOnly: true; symbol: "undo"; iconSize: 13
            text: Language.text("Genel ayara dön")
            enabled: preference.customValue && options.editable && !options.privateMode
            onClicked: options.panel.setDockOutputPreference(options.selected, preference.field, null)
        }
        PanelComboBox {
            id: choices
            objectName: preference.objectPrefix
            Layout.preferredWidth: 105
            Layout.minimumWidth: 70
            model: preference.labels
            Accessible.name: preference.label
            function syncIndex() { currentIndex = preference.choiceIndex }
            Component.onCompleted: syncIndex()
            onEnabledChanged: if (!enabled) popup.close()
            Connections { target: preference; function onChoiceIndexChanged() { choices.syncIndex() } }
            onActivated: index => {
                if (!options.panel.setDockOutputPreference(options.selected, preference.field, preference.values[index]))
                    syncIndex()
            }
        }
    }
    ChoicePreference {
        field: "alignment"; objectPrefix: "dockOutputAlignment"; label: Language.text("Ekrana özel hizalama")
        values: ["left", "centre", "right"]; labels: [Language.text("Sol"), Language.text("Orta"), Language.text("Sağ")]
        settingValue: options.visual.alignment
        customValue: options.visual.localAlignment
    }
    ChoicePreference {
        field: "edge"; objectPrefix: "dockOutputEdge"; label: Language.text("Ekrana özel kenar")
        values: ["bottom", "top"]; labels: [Language.text("Alt kenar"), Language.text("Üst kenar")]
        settingValue: options.visual.edge
        customValue: options.visual.localEdge
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !!options.selected
        enabled: options.editable && !options.privateMode
        spacing: Look.unit
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 1
            Text {
                Layout.fillWidth: true
                text: Language.text("Ekrana özel alt bar görünürlüğü")
                color: Look.ink
                font { family: Look.family; pixelSize: Look.bodySize }
                elide: Text.ElideRight
            }
            Text {
                objectName: "dockOutputVisibilityHint"
                Layout.fillWidth: true
                text: Language.text(options.visual.outputHidden ? "Bu ekranda gizli"
                    : options.visual.localVisibility ? "Gizleme askıda · en az bir bar kalmalı"
                    : options.visual.canHide ? "Genel ayar · görünür"
                    : "Her ekranda ayrı bar ve en az bir başka bar gerekli")
                color: Look.quiet
                font { family: Look.family; pixelSize: Look.captionSize }
                wrapMode: Text.WordWrap
            }
        }
        PanelButton {
            objectName: "dockOutputVisibility"
            Layout.preferredHeight: Look.controlHeight
            Layout.maximumWidth: 158
            text: Language.text(options.visual.localVisibility ? "Genel ayara dön" : "Bu ekranda gizle")
            symbol: options.visual.localVisibility ? "undo" : ""
            enabled: options.editable && !options.privateMode && (options.visual.localVisibility || options.visual.canHide)
            onClicked: options.panel.setDockOutputPreference(options.selected, "visibility", options.visual.localVisibility ? null : "hide")
        }
    }
    DockGroupOrderEditor {
        visible: !!options.selected && options.panel.dockStatus
        objectPrefix: "dockOutputGroup"
        heading: Language.text("Ekrana özel grup sırası") + " · " + Language.text(options.visual.localGroupOrder ? "Ekrana özel" : "Genel ayar")
        hint: Language.text("Yalnız seçilen ekran · dar ekranda eski düzen")
        order: Readings.groupOrder(options.visual.groupOrder, Look.get("dockReadingSide"))
        customized: options.visual.localGroupOrder
        editable: options.editable && !options.panel.presentationMode
        resetText: Language.text("Genel grup sırasına dön")
        onOrderEdited: value => options.panel.setDockOutputPreference(options.selected, "groupOrder", value)
        onResetRequested: options.panel.setDockOutputPreference(options.selected, "groupOrder", null)
    }
    RowLayout {
        Layout.fillWidth: true
        visible: !options.panel.dockOutputProfileState || (options.panel.dockOutputProfileState?.entries.length ?? 0) > 0
        Text {
            Layout.fillWidth: true
            text: Language.text(!options.panel.dockOutputProfileState ? "Ekran ayarı okunamadı; genel görünüm kullanılıyor." : "Yalnızca çıkışa özel görünümler sıfırlanır.")
            color: Look.quiet
            wrapMode: Text.WordWrap
            font { family: Look.family; pixelSize: Look.captionSize }
        }
        PanelButton {
            objectName: "dockOutputResetAll"
            Layout.preferredHeight: 28
            text: Language.text("Sıfırla")
            symbol: "undo"; iconSize: 12
            enabled: !options.panel.safeMode && !options.privateMode
            onClicked: options.panel.resetDockOutputProfiles()
        }
    }
}
