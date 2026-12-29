pragma Singleton
import QtQuick
import "Themes.js" as Themes
import "LayoutProfiles.js" as Layouts

// Every colour, size and delay that can be changed, with its usual value. The settings write into "values";
// everything else asks here.
QtObject {
    id: look
    property var values: ({})
    property var extensions: []
    property string layoutProfile: Layouts.fallback
    readonly property string layoutId: Layouts.normalized(layoutProfile)
    readonly property bool workspaceLayout: layoutId === "workspace"
    readonly property bool cloneLayout: layoutId === "clone"
    readonly property bool wordNavigation: lined && layoutId === Layouts.fallback
    readonly property bool refractLayout: layoutId === "refract"
    readonly property bool compactLayout: layoutId === "compact"
    readonly property bool smoothStructure: layoutId === Layouts.fallback ? smoothPanels : layoutId === "smooth"
    readonly property bool segmentedDockLayout: layoutId === Layouts.fallback ? smoothPanels : layoutId === "smooth" || refractLayout || cloneLayout
    readonly property bool dashboardExpanded: layoutId === Layouts.fallback ? smoothPanels : workspaceLayout || refractLayout
    function layoutControls(key) { return Layouts.controls(key) }
    readonly property var usual: ({
        theme: "klasik", githubUser: "", islandAlerts: false, homeDashboard: false, themeIcons: true, wallpaperAccent: false, accent: "", ground: "", family: "", textSize: 100, pace: 100, motionPreset: "personal", controlsLevelStyle: "theme",
        clock12: false, clockSeconds: false, idle: "clock", trackRest: 60, pageSize: 100, peekDelay: 110, leaveDelay: 420, messages: 100, lip: true, lipWidth: 124,
        tabOrder: "", tabsHidden: "", compactNavigation: false,
        dockGap: 2, dockRadius: 16, dockBottom: 5, dockIcon: 30, dockGrow: 30, dockPlace: "centre", dockOpacity: 100, dockLines: true, middleClose: false, dockTop: false, dockIslands: false,
        dockReadingOrder: "",
        dockReadingSide: "right",
        dockGroupOrder: "",
        dockAllWindows: false,
        dockTrayPins: "",
        dockApps: true, dockProjects: true, dockDate: true, dockHop: true, previewDelay: 380,
        recordFps: 60, recordQuality: "very_high", recordFolder: "", gifSeconds: 20, gifFps: 15, gifWidth: 800,
        snapGap: 0, snapHidden: "", deckHidden: "", appsHidden: ""
    })
    // The least and the most, so that a damaged file cannot make the panel unusable.
    readonly property var bounds: ({
        textSize: [90, 120], pace: [25, 250], pageSize: [90, 130], peekDelay: [0, 800], leaveDelay: [100, 3000], messages: [50, 300], trackRest: [0, 600], lipWidth: [60, 300],
        dockGap: [0, 16], dockRadius: [0, 23], dockBottom: [0, 24], dockIcon: [22, 36], dockGrow: [0, 60], dockOpacity: [0, 100], previewDelay: [100, 1500],
        recordFps: [30, 120], gifSeconds: [5, 40], gifFps: [8, 25], gifWidth: [320, 1200], snapGap: [0, 32]
    })
    function sound(key, value) {
        const plain = usual[key]
        if (plain === undefined || typeof value !== typeof plain) return plain
        if (key === "motionPreset") return Object.keys(motionRates).includes(value) || value === plain ? value : plain
        if (key === "controlsLevelStyle") return ["theme", "bars", "rings"].includes(value) ? value : plain
        if (typeof plain !== "number") return value
        return Number.isFinite(value) ? Math.max(bounds[key][0], Math.min(bounds[key][1], Math.round(value))) : plain
    }
    // What a setting is while the user has not touched it.
    function standard(key) {
        // A manually chosen left/right side predates the new default group
        // order. Keep that explicit preference unless a custom group order wins.
        if (key === "dockGroupOrder" && layoutId === "smooth" && "dockReadingSide" in values) return ""
        const structural = Layouts.value(layoutId, key)
        if (structural !== undefined) return structural
        if (key === "dockIslands" && (smoothPanels || pebbles || theme.id === "morufuk")) return true
        if (key === "homeDashboard" && smoothPanels) return true
        return key in theme.settings ? theme.settings[key] : usual[key]
    }
    function get(key) { return key !== "theme" && !(key in values) ? standard(key) : sound(key, values[key]) }
    function list(key) { return String(get(key)).split(",").filter(Boolean) }

    function hex(text) { return /^#[0-9a-f]{6}$/i.test(text) ? text : "" }
    // Visual tokens: manual values win, then layout defaults, then theme and usual values.
    readonly property var theme: Themes.find(get("theme"), extensions)
    readonly property bool smoothPanels: theme.id === "inci" || theme.id === "gece"
    readonly property bool dialLevels: theme.levels === "ring"
    readonly property bool pebbles: theme.id === "nane"
    readonly property bool stained: theme.cards === "pane"
    readonly property bool lined: theme.cards === "line"
    readonly property bool cut: theme.cards === "cut"
    readonly property bool frosted: theme.cards === "glass"
    readonly property bool liquidGlass: Themes.isLiquid(theme)
    // Readability is bounded even when a compositor cannot honor the blur
    // request. Disabled motion/effects or unavailable blur use an opaque base.
    function liquidOpacity(transparency, blur, simple = false) {
        return motionOff || simple || !blur ? 1 : Math.max(0.76, 1 - Math.max(0, transparency))
    }
    readonly property bool neon: theme.cards === "neon"
    readonly property bool filledTabs: theme.tabs === "fill"
    readonly property bool dottedTabs: theme.tabs === "dot"

    // The wallpaper source is managed by the host. It is not imported, saved
    // in a theme pack, nor sampled repeatedly by the UI.
    property string wallpaperTone: ""
    readonly property bool wallpaperAvailable: hex(wallpaperTone) !== ""
    readonly property string accent: hex(get("accent"))
    readonly property string adaptiveBright: get("wallpaperAccent") && wallpaperAvailable && !accent
        ? Themes.adaptiveAccent(wallpaperTone, String(ground), String(slab), light) : ""
    // Explicit user colour wins; unavailable host and invalid input fall
    // back to the selected theme (or the Klasik preset).
    readonly property string bright: accent || adaptiveBright || theme.bright
    readonly property bool light: Qt.color(theme.ground).hslLightness > 0.65
    readonly property color ink: light ? "#19182b" : "#f5f5f7"
    function foregroundFor(tone) { return Themes.accentForeground(String(tone)) }
    readonly property bool ownGround: hex(get("ground")) !== ""
    readonly property color ground: {
        const tone = Qt.color(hex(get("ground")) || theme.ground)
        if (light) return tone.hslLightness < 0.8 ? Qt.hsla(Math.max(0, tone.hslHue), tone.hslSaturation, 0.9, 1) : tone
        return tone.hslLightness > 0.2 ? Qt.hsla(Math.max(0, tone.hslHue), tone.hslSaturation, 0.2, 1) : tone
    }
    // On a ground of the user's own the greys are made to match it. Clear glass needs no matching.
    function lifted(themeTone, share) { return ownGround && !frosted || !themeTone ? Qt.tint(ground, light ? Qt.rgba(0, 0, 0, share) : Qt.rgba(1, 1, 1, share)) : themeTone }
    readonly property var spectrum: ["#ff4d4d", "#ffb03a", "#f4e04d", "#43d17c", "#4aa8ff", "#9a6bff"]
    readonly property var panes: ({ plum: "#5b2a6e", teal: "#12575f", rust: "#8f3a28", ochre: "#76500f", green: "#2b5e3e", navy: "#274478", rose: "#822b50" })
    readonly property var tubes: ({ plum: "#c04dff", teal: "#19f0d8", rust: "#ff5a4d", ochre: "#ffb020", green: "#3dff8b", navy: "#4d8dff", rose: "#ff3d9a" })
    readonly property var pageTones: ({ activity: "rose", sites: "navy", sessions: "rust", tools: "teal", clipboard: "green", overview: "plum", day: "teal",
        notes: "ochre", controls: "navy", system: "teal", metrics: "ochre", record: "plum", phone: "green", call: "rose", calendar: "rust", mixer: "rose",
        battery: "green", limits: "plum", tokens: "plum", downloads: "navy", disk: "teal", game: "plum", updates: "green", search: "navy", windows: "navy", focus: "ochre" })
    // The page that is open. It gives its colour to everything on it.
    property string page: ""
    function pane(name) { return panes[name] ?? panes[pageTones[page]] ?? panes.plum }
    function tube(name) { return tubes[name] ?? tubes[pageTones[page]] ?? tubes.plum }
    // What the bar's tiles are made of; it does not change with the pages.
    readonly property color slab: lifted(theme.card, 0.09)
    readonly property color card: stained ? pane("") : slab
    readonly property color raised: stained ? Qt.lighter(card, 1.25) : lifted(theme.raised, 0.14)
    readonly property color chip: stained ? Qt.lighter(card, 1.42) : lifted(theme.chip, 0.18)
    readonly property color pressed: stained ? Qt.lighter(card, 1.55) : lifted(theme.pressed, 0.21)
    // The line around a card, by its place.
    function edge(stain) { return neon ? Qt.alpha(tube(stain), 0.72) : theme.edge || "transparent" }
    // Second, third and fourth voice of the text.
    readonly property color quiet: theme.quiet
    readonly property color soft: theme.soft
    readonly property color faint: theme.faint
    // How much of what lies behind shows through a surface that is a window of its own, and whether it is blurred.
    property real clearness: 0
    property bool blurred: false
    function sheet(tone) {
        return liquidGlass ? Qt.alpha(tone, liquidOpacity(clearness, blurred))
            : frosted && blurred ? Qt.alpha(tone, 1 - clearness) : tone
    }
    // The start card is warm brown in the themes that say so; the others give it their own colours.
    readonly property var warmth: {
        const tile = stained ? panes.navy : slab
        const up = by => stained ? Qt.lighter(panes.navy, by) : by > 1.3 ? chip : raised
        return { "#1fffe4c8": tile, "#2bffe4c8": up(1.4), "#30ffe4c8": up(1.2), "#3dffe4c8": up(1.4),
            "#d99f63": bright, "#e5ad74": Qt.lighter(bright || "#ffffff", 1.08), "#e8ae74": bright, "#ffc48a": bright, "#d98a4a": Qt.darker(bright || "#ffffff", 1.2),
            "#fbf4ec": ink, "#f8e9dd": ink, "#b8a797": quiet, "#cbbbab": soft, "#1fffd9b0": frosted ? theme.edge : neon ? Qt.alpha(bright, 0.6) : "#33ffffff",
            "#1c120b": ground, "#24170d": ground, "#4a301a": stained ? "#2a1d38" : ground, "#2a1508": ground, "#150d07": ground, "#5c3d1f": Qt.alpha(ground, 0.75) }
    }
    function warm(usualTone) { return theme.start === "warm" ? usualTone : warmth[usualTone] ?? usualTone }

    // Corners. A theme with corners of its own has one for surfaces on the desktop and one for all inside them; the
    // roundness setting scales both, 50 being the theme's own. Klasik keeps the corner each part was drawn with.
    property real roundness: 50
    readonly property bool ownCorners: theme.outer > 0
    function scaled(size) { return Math.round(size * roundness / 50) }
    function corner(size) { return cut ? 0 : ownCorners ? Math.min(size, scaled(theme.inner)) : size }
    function round(size) { return cut ? 0 : stained ? Math.min(size, scaled(theme.inner)) : size }
    function outer(size) { return cut ? 0 : ownCorners ? scaled(theme.outer) : size }
    // What KWin's Alt+Tab wears. It runs outside of Prizma, so it gets plain opaque colours and numbers.
    readonly property var switcher: {
        const plain = tone => { const c = Qt.tint(ground, tone); return String(Qt.rgba(c.r, c.g, c.b, 1)) }
        const chosen = bright || "#f0efea"
        const quietFill = lined || neon
        const drawing = { ground: plain(ground), tones: stained ? Object.values(panes) : [lined ? plain(ground) : plain(slab)],
            edges: neon ? Object.values(tubes) : frosted ? [plain(theme.edge)] : lined ? ["#3a3a3a"] : [],
            underline: lined, cut: cut, light: theme.switcherLight,
            chosen: quietFill ? plain(raised) : String(Qt.color(chosen)), chosenEdge: quietFill ? String(Qt.color(chosen)) : "", chosenInk: quietFill ? "#f5f5f7" : foregroundFor(chosen),
            quiet: plain(quiet), outer: cut ? 0 : ownCorners ? Math.min(40, scaled(theme.outer)) : 34, inner: cut ? 0 : ownCorners ? Math.min(24, scaled(theme.inner)) : 20,
            family: family, heavy: heavy }
        // Opt in only. Omit this key for every other layout so an existing
        // installed default KWin drawing does not acquire a new digest.
        if (workspaceLayout) drawing.carousel = true
        return drawing
    }
    readonly property int heavy: theme.figures === "light" ? Font.Light : Font.Bold
    readonly property string family: get("family") || "Inter Variable"
    readonly property real textShare: get("textSize") / 100
    // Shared geometry, typography and motion for every panel.
    property bool motionOff: false
    // Qt 6.12+ supplies a live native OS accessibility hint when supported.
    // Optional access leaves older Qt/native platforms on Prizma's switch.
    readonly property var nativeMotion: Qt.styleHints?.accessibility?.motionPreference
    readonly property bool systemReducedMotion: nativeMotion !== undefined
        && Qt.MotionPreference?.ReducedMotion !== undefined
        && nativeMotion === Qt.MotionPreference.ReducedMotion
    readonly property var motionRates: ({ slow: 75, normal: 100, fast: 150 })
    readonly property int motionPace: motionRates[get("motionPreset")] ?? get("pace")
    readonly property int unit: 4
    readonly property int gap: unit * 2
    readonly property int inset: unit * 3
    readonly property int controlHeight: unit * 8
    readonly property int cardRadius: corner(unit * 4)
    readonly property int controlRadius: corner(inset)
    readonly property int smallRadius: corner(gap)
    readonly property int bodySize: type(12)
    readonly property int captionSize: type(11)
    readonly property int headingSize: type(18)
    readonly property color hairline: Qt.alpha(ink, light ? 0.16 : 0.12)
    readonly property color focusRing: bright || ink
    function type(size) { return textShare === 1 ? size : Math.max(8, Math.round(size * textShare)) }
    readonly property real paceShare: motionPace / 100
    function time(duration) { return motionOff ? 0 : Math.round(duration / paceShare) }
}
