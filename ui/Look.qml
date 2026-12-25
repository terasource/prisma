pragma Singleton
import QtQuick

// Every colour, size and delay that can be changed, with its usual value. The settings write into "values";
// everything else asks here.
QtObject {
    id: look
    property var values: ({})
    readonly property var usual: ({
        accent: "", ground: "", family: "", textSize: 100, pace: 100,
        clock12: false, clockSeconds: false, idle: "clock", pageSize: 100, peekDelay: 110, leaveDelay: 420, messages: 100, lip: true, lipWidth: 124,
        tabOrder: "", tabsHidden: "",
        dockGap: 2, dockRadius: 16, dockBottom: 5, dockIcon: 30, dockGrow: 30, dockPlace: "centre", dockOpacity: 100, dockLines: true,
        dockApps: true, dockProjects: true, dockDate: true, dockHop: true, previewDelay: 380,
        recordFps: 60, recordQuality: "very_high", recordFolder: "", gifSeconds: 20, gifFps: 15, gifWidth: 800,
        snapGap: 0, snapHidden: "", deckHidden: "", appsHidden: ""
    })
    // The least and the most, so that a damaged file cannot make the panel unusable.
    readonly property var bounds: ({
        textSize: [90, 120], pace: [25, 250], pageSize: [90, 130], peekDelay: [0, 800], leaveDelay: [100, 3000], messages: [50, 300], lipWidth: [60, 300],
        dockGap: [0, 16], dockRadius: [0, 23], dockBottom: [0, 24], dockIcon: [22, 36], dockGrow: [0, 60], dockOpacity: [0, 100], previewDelay: [100, 1500],
        recordFps: [30, 120], gifSeconds: [5, 40], gifFps: [8, 25], gifWidth: [320, 1200], snapGap: [0, 32]
    })
    function sound(key, value) {
        const plain = usual[key]
        if (plain === undefined || typeof value !== typeof plain) return plain
        if (typeof plain !== "number") return value
        return Number.isFinite(value) ? Math.max(bounds[key][0], Math.min(bounds[key][1], Math.round(value))) : plain
    }
    function get(key) { return sound(key, values[key]) }
    function list(key) { return String(get(key)).split(",").filter(Boolean) }

    function hex(text) { return /^#[0-9a-f]{6}$/i.test(text) ? text : "" }
    readonly property string accent: hex(get("accent"))
    // Light text needs a dark ground, whatever was typed.
    readonly property color ground: {
        const wanted = hex(get("ground"))
        if (!wanted) return "#000000"
        const tone = Qt.color(wanted)
        return tone.hslLightness > 0.2 ? Qt.hsla(Math.max(0, tone.hslHue), tone.hslSaturation, 0.2, 1) : tone
    }
    readonly property bool black: ground.r + ground.g + ground.b < 0.01
    function lifted(usualTone, share) { return black ? usualTone : Qt.tint(ground, Qt.rgba(1, 1, 1, share)) }
    readonly property color card: lifted("#1c1c1e", 0.09)
    readonly property color raised: lifted("#2b2b2e", 0.14)
    readonly property color chip: lifted("#333336", 0.18)
    readonly property color pressed: lifted("#3a3a3d", 0.21)
    readonly property string family: get("family") || "Inter Variable"
    readonly property real textShare: get("textSize") / 100
    function type(size) { return textShare === 1 ? size : Math.max(8, Math.round(size * textShare)) }
    readonly property real paceShare: get("pace") / 100
    function time(duration) { return Math.round(duration / paceShare) }
}
