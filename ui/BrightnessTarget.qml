pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language

PanelComboBox {
    id: target
    required property var session
    property var dimmer: null
    property bool strictHardware: false
    readonly property var hardware: Array.from(session.devices?.brightnessDisplays ?? [])
    readonly property var software: Array.from(dimmer?.devices?.brightnessDisplays ?? [])
    // Only rebuild menu labels when the topology changes, never for a slider movement.
    readonly property string names: JSON.stringify([hardware, software].map(group =>
        group.map(d => [d.id, d.internal ? Language.text("Dahili ekran") : d.label, d.method ?? ""])))
    readonly property var choices: {
        const groups = JSON.parse(names)
        const options = []
        for (let group = 0; group < groups.length; ++group) {
            const rows = groups[group]
            const soft = group === 1
            if (!rows.length && (soft || dimmer)) continue
            const prefix = soft ? "dim:" : ""
            const method = soft ? Language.text("Karartma") : Language.text("Parlaklık")
            if (!strictHardware && (rows.length !== 1 || !dimmer))
                options.push({ key: prefix, id: "", soft, label: (dimmer ? method + " · " : "") + Language.text("Tüm ekranlar") })
            for (let i = 0; i < rows.length; ++i) {
                const [id, name, backend] = rows[i]
                const label = (dimmer ? (backend || method) + " · " : "") + (i + 1) + " · " + (name || id)
                options.push({ key: prefix + id, id, soft, label })
            }
        }
        return options
    }
    property string chosen: ""
    readonly property var choice: strictHardware && chosen ? choices.find(item => item.key === chosen) : choices.find(item => item.key === chosen) ?? choices[0]
    readonly property bool dimming: choice?.soft === true
    readonly property var displays: dimming ? software : hardware
    readonly property var selected: displays.find(d => d.id === choice?.id)
    readonly property int reading: strictHardware && !choice ? -1 : selected?.value ?? (displays.length
        ? Math.round(displays.reduce((sum, d) => sum + d.value, 0) / displays.length)
        : session.devices?.brightness ?? -1)
    readonly property string controlName: dimming ? Language.text("Ekranı karart") : Language.text("Parlaklık")
    visible: strictHardware ? hardware.length > 1 || hardware.length > 0 && !choice : dimmer ? choices.length > 0 : hardware.length > 1
    Accessible.name: controlName
    model: choices.map(item => item.label)
    // ComboBox resets its index when the model is replaced, even if the selection survives.
    function syncIndex() { currentIndex = choices.findIndex(item => item.key === choice?.key) }
    onChoiceChanged: syncIndex()
    onModelChanged: Qt.callLater(syncIndex)
    onActivated: index => chosen = choices[index]?.key ?? ""
    onChoicesChanged: {
        if (strictHardware) {
            if (!chosen && choices.length) chosen = choices[0].key
            // Removed outputs stay unselected until a deliberate new choice.
        } else if (chosen && !choices.some(item => item.key === chosen)) chosen = ""
    }
    function adjust(percent) {
        if (strictHardware && (!choice || !selected)) return
        // A slow hardware probe must not redirect an ongoing dimmer drag.
        if (dimming && !chosen) chosen = choice.key
        const source = dimming ? dimmer : session
        if (selected) source.setBrightness(percent, selected.id)
        else source.setBrightness(percent)
    }
}
