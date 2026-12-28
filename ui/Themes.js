.pragma library

// Every theme in full. What each entry means, what a theme may touch and what it may not is written in
// docs/SOZLESME.md; tests/themes.test.js holds this file to it.

// Settings a theme owns: wearing one clears what the user had changed of these. The shape of the bar (size, corners,
// gaps, growth, lines, icons) is never a theme's business. Its opacity comes from the theme only until the user sets it.
const owned = ["accent", "ground", "pace"]

const list = [
    {
        id: "klasik", name: "Klasik", about: "Saf siyah ada, gri kartlar, sıcak başlat kartı",
        levels: "bar", cards: "solid", tabs: "dot", start: "warm", figures: "bold", switcherLight: true, preset: 3,
        ground: "#000000", bright: "", card: "#1c1c1e", raised: "#2b2b2e", chip: "#333336", pressed: "#3a3a3d",
        quiet: "#8e8e93", soft: "#a5a5aa", faint: "#77777c", edge: "",
        outer: 0, inner: 0,
        icons: { tab: "line" },
        settings: { pace: 100, dockOpacity: 100 },
        glass: { cornerRoundness: 100, glassTransparency: 7, shadowStrength: 45, glowStrength: 0, rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 1, widgetSpacing: 8 }
    }, {
        id: "buzlu", name: "Buzlu cam", about: "Arkası bulanık görünen cam: ada, kartlar, alt bar ve başlat kartı",
        levels: "bar", cards: "glass", tabs: "fill", start: "own", figures: "bold", switcherLight: false, preset: -1,
        ground: "#121624", bright: "#ffffff", card: "#17ffffff", raised: "#2effffff", chip: "#3affffff", pressed: "#48ffffff",
        quiet: "#ccd2e0", soft: "#dce1ec", faint: "#b4bccd", edge: "#33ffffff",
        outer: 22, inner: 14,
        icons: { tab: "line" },
        settings: { pace: 90, dockOpacity: 66 },
        glass: { cornerRoundness: 50, glassTransparency: 30, shadowStrength: 50, glowStrength: 0, rimThickness: 55, rimTransparency: 45, rimColor: 0, blurBehind: 1, widgetSpacing: 10 }
    }, {
        id: "vitray", name: "Vitray", about: "Her sayfa ve kart kendi renginde bir cam parçası",
        levels: "bar", cards: "pane", tabs: "fill", start: "own", figures: "bold", switcherLight: false, preset: 1,
        ground: "#17101f", bright: "#f2c14e", card: "", raised: "", chip: "", pressed: "",
        quiet: "#d3cbdb", soft: "#e0dae6", faint: "#bdb3c9", edge: "",
        outer: 12, inner: 6,
        icons: { tab: "line" },
        settings: { pace: 100, dockOpacity: 100 },
        glass: { cornerRoundness: 50, glassTransparency: 7, shadowStrength: 60, glowStrength: 45, rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 0, widgetSpacing: 6 }
    }, {
        id: "tayf", name: "Tayf", about: "Kutu yok: ince çizgiler, ince rakamlar, yazılı sekmeler",
        levels: "bar", cards: "line", tabs: "words", start: "own", figures: "light", switcherLight: false, preset: 3,
        ground: "#050505", bright: "#f5f5f5", card: "#1a1a1a", raised: "#272727", chip: "#303030", pressed: "#383838",
        quiet: "#8f8f8f", soft: "#a8a8a8", faint: "#787878", edge: "",
        outer: 6, inner: 3,
        icons: { tab: "line" },
        settings: { pace: 110, dockOpacity: 100 },
        glass: { cornerRoundness: 50, glassTransparency: 0, shadowStrength: 30, glowStrength: 0, rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 0, widgetSpacing: 8 }
    }, {
        id: "kesme", name: "Kesme", about: "Düz kenarlar, kesik köşe, kesikte renk tayfı",
        levels: "bar", cards: "cut", tabs: "fill", start: "own", figures: "bold", switcherLight: false, preset: 0,
        ground: "#0c0f16", bright: "#dfe7f5", card: "#1c212c", raised: "#282e3b", chip: "#323947", pressed: "#3b4353",
        quiet: "#8b95a7", soft: "#a6afbf", faint: "#76808f", edge: "",
        outer: 0, inner: 0,
        icons: { tab: "line" },
        settings: { pace: 130, dockOpacity: 100 },
        glass: { cornerRoundness: 50, glassTransparency: 0, shadowStrength: 40, glowStrength: 0, rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 0, widgetSpacing: 6 }
    }, {
        id: "neon", name: "Neon", about: "Koyu mor zemin, kenarları yanan kartlar, güçlü ışıma",
        levels: "bar", cards: "neon", tabs: "fill", start: "own", figures: "bold", switcherLight: false, preset: 2,
        ground: "#08060f", bright: "#3df5ff", card: "#130f20", raised: "#201833", chip: "#2c2146", pressed: "#38295a",
        quiet: "#a99fc7", soft: "#c3bade", faint: "#8f85ad", edge: "",
        outer: 16, inner: 10,
        icons: { tab: "color" },
        settings: { pace: 115, dockOpacity: 100 },
        glass: { cornerRoundness: 50, glassTransparency: 0, shadowStrength: 70, glowStrength: 100, rimThickness: 70, rimTransparency: 20, rimColor: 0, blurBehind: 0, widgetSpacing: 8 }
    }, {
        id: "aksam", name: "Akşam", about: "Kahve ve kehribar, yumuşak köşeler, ağır hareket",
        levels: "bar", cards: "solid", tabs: "fill", start: "warm", figures: "bold", switcherLight: true, preset: 1,
        ground: "#1c120b", bright: "#e8ae74", card: "#382c22", raised: "#4a3b2e", chip: "#58473a", pressed: "#645240",
        quiet: "#c4b09c", soft: "#d8c6b3", faint: "#ae9a85", edge: "",
        outer: 24, inner: 16,
        icons: { tab: "line" },
        settings: { pace: 80, dockOpacity: 100 },
        glass: { cornerRoundness: 50, glassTransparency: 7, shadowStrength: 70, glowStrength: 60, rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 0, widgetSpacing: 10 }
    }, {
        id: "sade", name: "Sade", about: "Işık ve gölge yok, düz gri, hızlı açılış",
        levels: "bar", cards: "solid", tabs: "dot", start: "own", figures: "bold", switcherLight: false, preset: 3,
        ground: "#161618", bright: "#e4e4e6", card: "#222225", raised: "#2e2e32", chip: "#38383c", pressed: "#424247",
        quiet: "#98989d", soft: "#adadb2", faint: "#828288", edge: "",
        outer: 8, inner: 5,
        icons: { tab: "line" },
        settings: { pace: 180, dockOpacity: 100 },
        glass: { cornerRoundness: 50, glassTransparency: 0, shadowStrength: 0, glowStrength: 0, rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 0, widgetSpacing: 6 }
    }, {
        id: "morufuk", name: "Mor Ufuk", about: "Mor cam, lavanta ışığı ve yuvarlak kartlar",
        levels: "bar", cards: "glass", tabs: "fill", start: "own", figures: "bold", switcherLight: false, preset: -1,
        ground: "#190f29", bright: "#e2bbff", card: "#21d8acff", raised: "#36d8acff", chip: "#45d8acff", pressed: "#58d8acff",
        quiet: "#c7cbd8", soft: "#e1e5ef", faint: "#aeb7c8", edge: "#36e2bbff",
        outer: 24, inner: 16,
        icons: { tab: "color" },
        settings: { pace: 105, dockOpacity: 80 },
        glass: { cornerRoundness: 72, glassTransparency: 19, shadowStrength: 45, glowStrength: 40, rimThickness: 25, rimTransparency: 65, rimColor: 0, blurBehind: 1, widgetSpacing: 8 }
    }, {
        id: "kutup", name: "Kutup", about: "Gece mavisi cam ve buz mavisi vurgular",
        levels: "bar", cards: "glass", tabs: "dot", start: "own", figures: "bold", switcherLight: false, preset: -1,
        ground: "#081c30", bright: "#9ae5ff", card: "#19bdefff", raised: "#33bdefff", chip: "#41bdefff", pressed: "#58bdefff",
        quiet: "#c7cbd8", soft: "#e1e5ef", faint: "#aeb7c8", edge: "#369ae5ff",
        outer: 18, inner: 11,
        icons: { tab: "line" },
        settings: { pace: 125, dockOpacity: 76 },
        glass: { cornerRoundness: 54, glassTransparency: 21, shadowStrength: 45, glowStrength: 10, rimThickness: 25, rimTransparency: 65, rimColor: 0, blurBehind: 1, widgetSpacing: 8 }
    }, {
        id: "koz", name: "Köz", about: "Koyu grafit yüzeyler ve mercan rengi kontroller",
        levels: "bar", cards: "solid", tabs: "fill", start: "own", figures: "bold", switcherLight: false, preset: -1,
        ground: "#181519", bright: "#ffa17d", card: "#282328", raised: "#382f34", chip: "#47383b", pressed: "#564245",
        quiet: "#c7cbd8", soft: "#e1e5ef", faint: "#aeb7c8", edge: "#36ffa17d",
        outer: 16, inner: 9,
        icons: { tab: "color" },
        settings: { pace: 100, dockOpacity: 97 },
        glass: { cornerRoundness: 48, glassTransparency: 3, shadowStrength: 45, glowStrength: 20, rimThickness: 25, rimTransparency: 65, rimColor: 0, blurBehind: 0, widgetSpacing: 8 }
    }, {
        id: "nane", name: "Nane", about: "Pebbles · nane yeşili anahtarlar ve yuvarlak denetimler",
        levels: "bar", cards: "solid", tabs: "words", start: "own", figures: "light", switcherLight: false, preset: -1,
        ground: "#0b0b0e", bright: "#52fab0", card: "#232327", raised: "#313136", chip: "#393940", pressed: "#325c5b",
        quiet: "#c7cbd8", soft: "#e1e5ef", faint: "#aeb7c8", edge: "#3691f6ce",
        outer: 26, inner: 21,
        icons: { tab: "line" },
        settings: { pace: 135, dockOpacity: 100 },
        glass: { cornerRoundness: 33, glassTransparency: 0, shadowStrength: 45, glowStrength: 0, rimThickness: 25, rimTransparency: 65, rimColor: 0, blurBehind: 0, widgetSpacing: 8 }
    }, {
        id: "inci", name: "İnci", about: "Açık leylak cam ve mor vurgular",
        levels: "bar", cards: "glass", tabs: "fill", start: "own", figures: "bold", switcherLight: true, preset: -1,
        ground: "#f2f1fb", bright: "#6346db", card: "#bcffffff", raised: "#dedcf3", chip: "#d6d4ee", pressed: "#c8c4e6",
        quiet: "#53526a", soft: "#46445d", faint: "#67657a", edge: "#607f77a8",
        outer: 19, inner: 10, icons: { tab: "line" },
        settings: { pace: 115, dockOpacity: 92 },
        glass: { cornerRoundness: 50, glassTransparency: 12, shadowStrength: 50, glowStrength: 0, rimThickness: 35, rimTransparency: 60, rimColor: 0, blurBehind: 1, widgetSpacing: 7 }
    }, {
        id: "gece", name: "Gece", about: "Gece moru cam ve menekşe vurgular",
        levels: "bar", cards: "glass", tabs: "fill", start: "own", figures: "bold", switcherLight: false, preset: -1,
        ground: "#100f22", bright: "#9181ff", card: "#18c6c5ff", raised: "#39c6c1ff", chip: "#46c7c2ff", pressed: "#59c6c1ff",
        quiet: "#c9c6ee", soft: "#e7e3ff", faint: "#beb8db", edge: "#45dedaff",
        outer: 21, inner: 10, icons: { tab: "line" },
        settings: { pace: 115, dockOpacity: 83 },
        glass: { cornerRoundness: 50, glassTransparency: 22, shadowStrength: 60, glowStrength: 15, rimThickness: 30, rimTransparency: 65, rimColor: 0, blurBehind: 1, widgetSpacing: 7 }
    }, {
        id: "hale", name: "Hale", about: "Antrasit yüzeyler, kehribar halkalar ve ölçülü ışık",
        levels: "ring", cards: "solid", tabs: "words", start: "own", figures: "bold", switcherLight: false, preset: -1,
        ground: "#101215", bright: "#ffcf70", card: "#22262b", raised: "#30353d", chip: "#3d444e", pressed: "#4e5662",
        quiet: "#bbc3cd", soft: "#dce1e7", faint: "#9aa4b1", edge: "#38ffcf70",
        outer: 20, inner: 12,
        icons: { tab: "line" },
        settings: { pace: 120, dockOpacity: 95 },
        glass: { cornerRoundness: 55, glassTransparency: 4, shadowStrength: 55, glowStrength: 0, rimThickness: 35, rimTransparency: 65, rimColor: 0, blurBehind: 0, widgetSpacing: 8 }
    }, {
        id: "monokrom", name: "Monokrom", about: "Yüksek kontrast, ince çizgiler ve serinkanlı siyah beyaz",
        levels: "bar", cards: "line", tabs: "fill", start: "own", figures: "bold", switcherLight: false, preset: -1,
        ground: "#090a0c", bright: "#f4f4f4", card: "#17191d", raised: "#22252a", chip: "#30333a", pressed: "#3c4149",
        quiet: "#c8cbd1", soft: "#e4e6eb", faint: "#a3a7ae", edge: "#457f8590",
        outer: 12, inner: 6, icons: { tab: "line" },
        settings: { pace: 155, dockOpacity: 98 },
        glass: { cornerRoundness: 46, glassTransparency: 0, shadowStrength: 10, glowStrength: 0, rimThickness: 14, rimTransparency: 70, rimColor: 0, blurBehind: 0, widgetSpacing: 7 }
    }, {
        id: "aurora", name: "Aurora", about: "Kuzey ışıkları · petrol cam, camgöbeği halkalar ve sakin hareket",
        levels: "ring", cards: "glass", tabs: "dot", start: "own", figures: "light", switcherLight: false, preset: -1,
        ground: "#0b2026", bright: "#69e7d0", card: "#162adfc3", raised: "#2a45d7bd", chip: "#3440bda9", pressed: "#454db6a9",
        quiet: "#c7e1db", soft: "#e5f3ee", faint: "#adc8c1", edge: "#4169e7d0",
        outer: 28, inner: 16, icons: { tab: "line" },
        settings: { pace: 85, dockOpacity: 88 },
        glass: { cornerRoundness: 62, glassTransparency: 18, shadowStrength: 48, glowStrength: 18, rimThickness: 28, rimTransparency: 65, rimColor: 0, blurBehind: 1, widgetSpacing: 10 }
    }, {
        id: "paper", name: "Kâğıt", about: "Sıcak fildişi, mürekkep yazılar ve bakır vurgulu düz kartlar",
        levels: "bar", cards: "solid", tabs: "words", start: "warm", figures: "bold", switcherLight: true, preset: -1,
        ground: "#f7f2e6", bright: "#884c32", card: "#fffaf0", raised: "#eee6d6", chip: "#e5dacc", pressed: "#dbcab5",
        quiet: "#5c4a3a", soft: "#4b3a2d", faint: "#6a584b", edge: "#70a18a72",
        outer: 13, inner: 7, icons: { tab: "line" },
        settings: { pace: 105, dockOpacity: 100 },
        glass: { cornerRoundness: 42, glassTransparency: 0, shadowStrength: 22, glowStrength: 0, rimThickness: 16, rimTransparency: 72, rimColor: 0, blurBehind: 0, widgetSpacing: 9 }
    }, {
        // Optional retro display palette: flat block shapes, not imported pixel art or a font override.
        id: "piksel", name: "Piksel", about: "Piksel esintili · yeşil palet, keskin kartlar ve mat yüzeyler",
        levels: "bar", cards: "solid", tabs: "fill", start: "own", figures: "bold", switcherLight: false, preset: -1,
        ground: "#111b1a", bright: "#d3e78c", card: "#253532", raised: "#354744", chip: "#41534c", pressed: "#506456",
        quiet: "#b9ccc2", soft: "#dae4ca", faint: "#a5b8ac", edge: "",
        outer: 4, inner: 2, icons: { tab: "line" },
        settings: { pace: 145, dockOpacity: 100 },
        glass: { cornerRoundness: 50, glassTransparency: 0, shadowStrength: 0, glowStrength: 0, rimThickness: 0, rimTransparency: 100, rimColor: 0, blurBehind: 0, widgetSpacing: 6 }
    }, {
        id: "liquid", name: "Akışkan cam", about: "Derin yarı saydam cam, ince ışık çizgileri ve katmanlı yansımalar",
        levels: "bar", cards: "glass", tabs: "fill", start: "own", figures: "bold", switcherLight: false, preset: -1,
        ground: "#18222f", bright: "#c8e6ff", card: "#13ffffff", raised: "#24ffffff", chip: "#32ffffff", pressed: "#42ffffff",
        quiet: "#dfe8f3", soft: "#edf4fa", faint: "#c5d3e1", edge: "#55deedff",
        outer: 26, inner: 15,
        icons: { tab: "line" },
        settings: { pace: 110, dockOpacity: 76 },
        glass: { cornerRoundness: 50, glassTransparency: 24, shadowStrength: 65, glowStrength: 0, rimThickness: 50,
                 rimTransparency: 45, rimColor: 0, blurBehind: 1, widgetSpacing: 8 }
    }
]

// A built-in optical material, not a custom theme-pack capability or layout.
function isLiquid(theme) { return theme?.id === "liquid" }

function find(id, extensions = []) { return list.find(theme => theme.id === id) ?? extensions.find(theme => theme.id === id) ?? list[0] }

// Which of today's themes someone wore before there were whole themes, judged by the settings they left behind.
function formerly(design, glass) {
    if (["vitray", "tayf", "kesme"].includes(design)) return design
    const was = (corner, clear, light) => glass?.cornerRoundness === corner && glass?.glassTransparency === clear && glass?.glowStrength === light
    return was(72, 42, 45) ? "buzlu" : was(62, 12, 100) ? "neon" : was(50, 9, 78) ? "aksam" : was(20, 0, 0) ? "sade" : ""
}

const glassLimits = {cornerRoundness:100, glassTransparency:65, shadowStrength:100, glowStrength:100,
    rimThickness:100, rimTransparency:100, rimColor:5, blurBehind:1, widgetSpacing:20}
function validGlass(key, value) {
    return Number.isInteger(value) && value >= 0 && value <= glassLimits[key]
}
function validLook(key, value) {
    return key === "pace" ? Number.isInteger(value) && value >= 25 && value <= 250
        : typeof value === "string" && /^#[0-9a-f]{6}$/i.test(value)
}
function record(value) { return value !== null && typeof value === "object" && !Array.isArray(value) }

// Local snapshots predate whole themes and can have partial glass values.
// Sanitize on read without rewriting the user's raw stored data; only an
// explicit save/removal will persist the bounded, normalized list.
function storedOwnThemes(source) {
    if (typeof source !== "string" || source.length > 131072) return []
    let stored
    try { stored = JSON.parse(source) } catch (_) { return [] }
    if (!Array.isArray(stored)) return []
    const rows = []
    for (const theme of stored) {
        if (!record(theme) || typeof theme.name !== "string" || ![-1,0,1,2,3].includes(theme.preset) || !record(theme.values)) continue
        const name = theme.name.trim().slice(0,24)
        if (!name || /[\u0000-\u001f\u007f]/.test(name)) continue
        const chosen = theme.base ?? theme.look?.design
        const base = typeof chosen === "string" && /^[a-z0-9][a-z0-9._-]{0,63}$/.test(chosen) ? chosen : "klasik"
        const values = {}, look = {}, icons = {}
        for (const key of Object.keys(glassLimits)) if (validGlass(key, theme.values[key])) values[key] = theme.values[key]
        for (const key of owned) if (validLook(key, theme.look?.[key])) look[key] = theme.look[key]
        const tab = theme.icons?.tab
        if (typeof tab === "string" && /^(?:line|color|(?:theme|own):[^\/\\\u0000-\u001f\u007f]{1,128})$/.test(tab)) icons.tab = tab
        const previous = rows.findIndex(row => row.name === name)
        if (previous >= 0) rows.splice(previous, 1)
        rows.push({name, base, preset:theme.preset, values, look, icons})
        if (rows.length > 12) rows.shift()
    }
    return rows
}

// Only settings that belong to a theme may cross the clipboard boundary.
function fromCode(source, extensions = []) {
    if (typeof source !== "string" || source.length > 4096 || !source.startsWith("Prizma/1 ")) return null
    let data
    try { data = JSON.parse(source.slice(9)) } catch (_) { return null }
    if (!data || !list.concat(extensions).some(t => t.id === data.base) || ![-1,0,1,2,3].includes(data.preset)) return null
    const values = {}, look = {}
    for (const key of Object.keys(glassLimits)) {
        const n = data.values?.[key]
        if (!validGlass(key, n)) return null
        values[key] = n
    }
    for (const key of owned) {
        const value = data.look?.[key]
        if (value === undefined) continue
        if (!validLook(key, value)) return null
        look[key] = value
    }
    const tab = data.icons?.tab
    return {base: data.base, preset: data.preset, values, look, icons: {tab: tab === "color" ? "color" : "line"}}
}


// Resolve a wallpaper accent (never a theme or saved-user value). CSS/Qt
// colours are opaque or Qt's #AARRGGBB, and no unsupported source is invented.
function colorComponents(hex) {
    if (typeof hex !== "string" || !/^#[0-9a-f]{6}(?:[0-9a-f]{2})?$/i.test(hex)) return null
    const digits = hex.slice(-6)
    return { rgb: [0, 2, 4].map(i => parseInt(digits.slice(i, i + 2), 16)),
        alpha: hex.length === 9 ? parseInt(hex.slice(1, 3), 16) / 255 : 1 }
}
function luminance(rgb) {
    return rgb.map(byte => { const c = byte / 255
        return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4
    }).reduce((sum, c, i) => sum + c * [0.2126, 0.7152, 0.0722][i], 0)
}
function contrastRatio(a, b) {
    const one = luminance(a), other = luminance(b)
    return (Math.max(one, other) + 0.05) / (Math.min(one, other) + 0.05)
}
function adaptiveAccent(seed, ground, card, light) {
    const color = colorComponents(seed), base = colorComponents(ground), tile = colorComponents(card)
    if (!color || color.alpha !== 1 || !base) return ""
    const backgrounds = [base.rgb]
    if (tile) backgrounds.push(tile.rgb.map((c, i) => c * tile.alpha + base.rgb[i] * (1 - tile.alpha)))
    const target = light ? 0 : 255
    // Keep the source hue whenever possible; blend only enough to achieve
    // minimum 3:1 non-text contrast on the ordinary theme surfaces.
    for (let step = 0; step <= 100; step++) {
        const rgb = color.rgb.map(c => Math.round(c + (target - c) * step / 100))
        if (backgrounds.every(bg => contrastRatio(rgb, bg) >= 3))
            return "#" + rgb.map(c => c.toString(16).padStart(2, "0")).join("")
    }
    return "" // The selected palette remains in effect when no safe tone exists.
}
function accentForeground(hex) {
    const color = colorComponents(hex)
    if (!color) return "#141416"
    const darkRatio = contrastRatio(color.rgb, [20, 20, 22])
    const whiteRatio = contrastRatio(color.rgb, [255, 255, 255])
    if (whiteRatio >= Math.max(4.5, darkRatio)) return "#ffffff"
    return darkRatio >= 4.5 ? "#141416" : "#000000"
}
