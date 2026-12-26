pragma ComponentBehavior: Bound
import QtQuick
import "."
import "Language.js" as Language

PanelComboBox {
    id: target
    required property var session
    readonly property var displays: Array.from(session.devices?.brightnessDisplays ?? [])
    readonly property string names: JSON.stringify(displays.map(d => [d.id, d.internal ? Language.text("Dahili ekran") : d.label]))
    property string chosen: ""
    readonly property var selected: displays.find(d => d.id === chosen)
    readonly property int reading: selected?.value ?? (displays.length
        ? Math.round(displays.reduce((sum, d) => sum + d.value, 0) / displays.length)
        : session.devices?.brightness ?? -1)
    visible: displays.length > 1
    Accessible.name: Language.text("Parlaklık")
    // The popup model must stay put while readings change.
    model: [Language.text("Tüm ekranlar"), ...JSON.parse(names).map((d, i) => (i + 1) + " · " + (d[1] || d[0]))]
    currentIndex: displays.findIndex(d => d.id === chosen) + 1
    onActivated: index => chosen = displays[index - 1]?.id ?? ""
    onNamesChanged: if (chosen && !selected) chosen = ""
    function adjust(percent) {
        if (selected) session.setBrightness(percent, chosen)
        else session.setBrightness(percent)
    }
}
