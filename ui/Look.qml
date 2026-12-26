pragma Singleton
import QtQuick

// Every colour, size and delay that can be changed, with its usual value. The settings write into "values";
// everything else asks here.
QtObject {
    id: look
    property var values: ({})
    readonly property var usual: ({
        design: "classic", accent: "", ground: "", family: "", textSize: 100, pace: 100,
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
        if (!wanted) return ({ vitray: "#17101f", tayf: "#050505", kesme: "#0c0f16" })[design] ?? "#000000"
        const tone = Qt.color(wanted)
        return tone.hslLightness > 0.2 ? Qt.hsla(Math.max(0, tone.hslHue), tone.hslSaturation, 0.2, 1) : tone
    }
    readonly property bool black: ground.r + ground.g + ground.b < 0.01
    function lifted(usualTone, share) { return black && usualTone ? usualTone : Qt.tint(ground, Qt.rgba(1, 1, 1, share)) }
    // Three looks besides the usual one. Vitray: every page and card is a pane of coloured glass. Tayf: no cards,
    // only fine lines, light figures and the colours of the spectrum. Kesme: straight edges with one corner cut off.
    readonly property string design: ["vitray", "tayf", "kesme"].includes(get("design")) ? get("design") : "classic"
    readonly property bool stained: design === "vitray"
    readonly property bool lined: design === "tayf"
    readonly property bool cut: design === "kesme"
    readonly property var spectrum: ["#ff4d4d", "#ffb03a", "#f4e04d", "#43d17c", "#4aa8ff", "#9a6bff"]
    readonly property var panes: ({ plum: "#5b2a6e", teal: "#12575f", rust: "#8f3a28", ochre: "#76500f", green: "#2b5e3e", navy: "#274478", rose: "#822b50" })
    readonly property var pageTones: ({ activity: "rose", sites: "navy", sessions: "rust", tools: "teal", clipboard: "green", overview: "plum", day: "teal",
        notes: "ochre", controls: "navy", system: "teal", metrics: "ochre", record: "plum", phone: "green", call: "rose", calendar: "rust", mixer: "rose",
        battery: "green", limits: "plum", tokens: "plum", downloads: "navy", disk: "teal", game: "plum", updates: "green", search: "navy", windows: "navy", focus: "ochre" })
    // The page that is open. It gives its colour to everything on it.
    property string page: ""
    function pane(name) { return panes[name] ?? panes[pageTones[page]] ?? panes.plum }
    // What the bar's tiles are made of; it does not change with the pages.
    readonly property color slab: lifted("#1c1c1e", 0.09)
    readonly property color card: stained ? pane("") : slab
    readonly property color raised: stained ? Qt.lighter(card, 1.25) : lifted("#2b2b2e", 0.14)
    readonly property color chip: stained ? Qt.lighter(card, 1.42) : lifted("#333336", 0.18)
    readonly property color pressed: stained ? Qt.lighter(card, 1.55) : lifted("#3a3a3d", 0.21)
    // Second and third voice of the text. Greys would drown in coloured glass.
    readonly property color quiet: stained ? "#d3cbdb" : "#8e8e93"
    readonly property color soft: stained ? "#e0dae6" : "#a5a5aa"
    readonly property color faint: stained ? "#bdb3c9" : "#77777c"
    // The one bright colour of a design, unless the user chose an accent.
    readonly property string bright: accent || (({ vitray: "#f2c14e", tayf: "#f5f5f5", kesme: "#dfe7f5" })[design] ?? "")
    // The start card is warm brown as usual; the other designs give it their own colours.
    readonly property var warmth: ({ "#1fffe4c8": stained ? panes.navy : slab, "#2bffe4c8": stained ? Qt.lighter(panes.navy, 1.4) : lifted("", 0.18), "#30ffe4c8": stained ? Qt.lighter(panes.navy, 1.2) : lifted("", 0.14),
        "#3dffe4c8": stained ? Qt.lighter(panes.navy, 1.4) : lifted("", 0.2), "#d99f63": bright, "#e5ad74": Qt.lighter(bright || "#ffffff", 1.08), "#e8ae74": bright, "#fbf4ec": "#f5f5f7", "#b8a797": quiet,
        "#24170d": ground, "#ffc48a": bright, "#d98a4a": Qt.darker(bright || "#ffffff", 1.2), "#2a1508": ground, "#f8e9dd": "#f5f5f7", "#4a301a": stained ? "#2a1d38" : ground, "#cbbbab": soft, "#1fffd9b0": "#33ffffff", "#1c120b": ground, "#150d07": ground, "#5c3d1f": Qt.alpha(ground, 0.75) })
    function warm(usualTone) { return design === "classic" ? usualTone : warmth[usualTone] ?? usualTone }
    function corner(size) { return stained ? Math.min(size, 6) : lined ? Math.min(size, 3) : cut ? 0 : size }
    // Round things: icon buttons and discs. Coloured glass has one corner for all that lies inside a surface.
    function round(size) { return cut ? 0 : stained ? Math.min(size, 6) : size }
    // Whatever floats on the desktop: the island in every state, rails, the bar, menus and cards of their own.
    function outer(size) { return stained ? 12 : lined ? 6 : cut ? 0 : size }
    // Large figures: heavy as usual, light on fine lines.
    readonly property int heavy: lined ? Font.Light : Font.Bold
    readonly property string family: get("family") || "Inter Variable"
    readonly property real textShare: get("textSize") / 100
    function type(size) { return textShare === 1 ? size : Math.max(8, Math.round(size * textShare)) }
    readonly property real paceShare: get("pace") / 100
    function time(duration) { return Math.round(duration / paceShare) }
}
