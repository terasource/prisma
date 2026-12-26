.pragma library

// Every theme in full. What each entry means, what a theme may touch and what it may not is written in
// docs/SOZLESME.md; tests/themes.test.js holds this file to it.

// Settings a theme owns. Wearing one clears what the user had changed of these; everything else stays theirs.
const owned = ["accent", "ground", "pace", "dockGap", "dockRadius", "dockBottom", "dockGrow", "dockOpacity", "dockLines"]

const list = [
    {
        id: "klasik", name: "Klasik", about: "Saf siyah ada, gri kartlar, sıcak başlat kartı",
        cards: "solid", tabs: "dot", start: "warm", figures: "bold", preset: 3,
        ground: "#000000", bright: "", card: "#1c1c1e", raised: "#2b2b2e", chip: "#333336", pressed: "#3a3a3d",
        quiet: "#8e8e93", soft: "#a5a5aa", faint: "#77777c", edge: "",
        outer: 0, inner: 0,
        icons: { dock: "tile", tab: "line" },
        dock: { pace: 100, dockGap: 2, dockRadius: 16, dockBottom: 5, dockGrow: 30, dockOpacity: 100, dockLines: true },
        glass: { cornerRoundness: 100, glassTransparency: 7, shadowStrength: 45, glowStrength: 0, rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 1, widgetSpacing: 8 }
    }, {
        id: "buzlu", name: "Buzlu cam", about: "Arkası bulanık görünen cam: ada, kartlar, alt bar ve başlat kartı",
        cards: "glass", tabs: "fill", start: "own", figures: "bold", preset: -1,
        ground: "#121624", bright: "#ffffff", card: "#17ffffff", raised: "#2effffff", chip: "#3affffff", pressed: "#48ffffff",
        quiet: "#ccd2e0", soft: "#dce1ec", faint: "#b4bccd", edge: "#33ffffff",
        outer: 22, inner: 14,
        icons: { dock: "glass", tab: "line" },
        dock: { pace: 90, dockGap: 4, dockRadius: 22, dockBottom: 10, dockGrow: 30, dockOpacity: 66, dockLines: false },
        glass: { cornerRoundness: 50, glassTransparency: 30, shadowStrength: 50, glowStrength: 0, rimThickness: 55, rimTransparency: 45, rimColor: 0, blurBehind: 1, widgetSpacing: 10 }
    }, {
        id: "vitray", name: "Vitray", about: "Her sayfa ve kart kendi renginde bir cam parçası",
        cards: "pane", tabs: "fill", start: "own", figures: "bold", preset: 1,
        ground: "#17101f", bright: "#f2c14e", card: "", raised: "", chip: "", pressed: "",
        quiet: "#d3cbdb", soft: "#e0dae6", faint: "#bdb3c9", edge: "",
        outer: 12, inner: 6,
        icons: { dock: "tile", tab: "line" },
        dock: { pace: 100, dockGap: 2, dockRadius: 12, dockBottom: 5, dockGrow: 20, dockOpacity: 100, dockLines: false },
        glass: { cornerRoundness: 50, glassTransparency: 7, shadowStrength: 60, glowStrength: 45, rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 0, widgetSpacing: 6 }
    }, {
        id: "tayf", name: "Tayf", about: "Kutu yok: ince çizgiler, ince rakamlar, yazılı sekmeler",
        cards: "line", tabs: "words", start: "own", figures: "light", preset: 3,
        ground: "#050505", bright: "#f5f5f5", card: "#1a1a1a", raised: "#272727", chip: "#303030", pressed: "#383838",
        quiet: "#8f8f8f", soft: "#a8a8a8", faint: "#787878", edge: "",
        outer: 6, inner: 3,
        icons: { dock: "line", tab: "line" },
        dock: { pace: 110, dockGap: 4, dockRadius: 3, dockBottom: 0, dockGrow: 15, dockOpacity: 100, dockLines: true },
        glass: { cornerRoundness: 50, glassTransparency: 0, shadowStrength: 30, glowStrength: 0, rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 0, widgetSpacing: 8 }
    }, {
        id: "kesme", name: "Kesme", about: "Düz kenarlar, kesik köşe, kesikte renk tayfı",
        cards: "cut", tabs: "fill", start: "own", figures: "bold", preset: 0,
        ground: "#0c0f16", bright: "#dfe7f5", card: "#1c212c", raised: "#282e3b", chip: "#323947", pressed: "#3b4353",
        quiet: "#8b95a7", soft: "#a6afbf", faint: "#76808f", edge: "",
        outer: 0, inner: 0,
        icons: { dock: "line", tab: "line" },
        dock: { pace: 130, dockGap: 2, dockRadius: 0, dockBottom: 0, dockGrow: 0, dockOpacity: 100, dockLines: true },
        glass: { cornerRoundness: 50, glassTransparency: 0, shadowStrength: 40, glowStrength: 0, rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 0, widgetSpacing: 6 }
    }, {
        id: "neon", name: "Neon", about: "Koyu mor zemin, kenarları yanan kartlar, güçlü ışıma",
        cards: "neon", tabs: "fill", start: "own", figures: "bold", preset: 2,
        ground: "#08060f", bright: "#3df5ff", card: "#130f20", raised: "#201833", chip: "#2c2146", pressed: "#38295a",
        quiet: "#a99fc7", soft: "#c3bade", faint: "#8f85ad", edge: "",
        outer: 16, inner: 10,
        icons: { dock: "neon", tab: "color" },
        dock: { pace: 115, dockGap: 4, dockRadius: 16, dockBottom: 8, dockGrow: 35, dockOpacity: 100, dockLines: false },
        glass: { cornerRoundness: 50, glassTransparency: 0, shadowStrength: 70, glowStrength: 100, rimThickness: 70, rimTransparency: 20, rimColor: 0, blurBehind: 0, widgetSpacing: 8 }
    }, {
        id: "aksam", name: "Akşam", about: "Kahve ve kehribar, yumuşak köşeler, ağır hareket",
        cards: "solid", tabs: "fill", start: "warm", figures: "bold", preset: 1,
        ground: "#1c120b", bright: "#e8ae74", card: "#382c22", raised: "#4a3b2e", chip: "#58473a", pressed: "#645240",
        quiet: "#c4b09c", soft: "#d8c6b3", faint: "#ae9a85", edge: "",
        outer: 24, inner: 16,
        icons: { dock: "pastel", tab: "line" },
        dock: { pace: 80, dockGap: 4, dockRadius: 23, dockBottom: 8, dockGrow: 30, dockOpacity: 100, dockLines: false },
        glass: { cornerRoundness: 50, glassTransparency: 7, shadowStrength: 70, glowStrength: 60, rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 0, widgetSpacing: 10 }
    }, {
        id: "sade", name: "Sade", about: "Işık, gölge ve büyüme yok; tek renk ikonlar, hızlı açılış",
        cards: "solid", tabs: "dot", start: "own", figures: "bold", preset: 3,
        ground: "#161618", bright: "#e4e4e6", card: "#222225", raised: "#2e2e32", chip: "#38383c", pressed: "#424247",
        quiet: "#98989d", soft: "#adadb2", faint: "#828288", edge: "",
        outer: 8, inner: 5,
        icons: { dock: "line", tab: "line" },
        dock: { pace: 180, dockGap: 0, dockRadius: 6, dockBottom: 0, dockGrow: 0, dockOpacity: 100, dockLines: true },
        glass: { cornerRoundness: 50, glassTransparency: 0, shadowStrength: 0, glowStrength: 0, rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 0, widgetSpacing: 6 }
    }
]

function find(id) { return list.find(theme => theme.id === id) ?? list[0] }

// Which of today's themes someone wore before there were whole themes, judged by the settings they left behind.
function formerly(design, glass) {
    if (["vitray", "tayf", "kesme"].includes(design)) return design
    const was = (corner, clear, light) => glass?.cornerRoundness === corner && glass?.glassTransparency === clear && glass?.glowStrength === light
    return was(72, 42, 45) ? "buzlu" : was(62, 12, 100) ? "neon" : was(50, 9, 78) ? "aksam" : was(20, 0, 0) ? "sade" : ""
}
