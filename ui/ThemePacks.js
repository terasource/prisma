.pragma library

// Community themes are data, not QML/JS plug-ins. No paths, fonts, commands,
// URLs, permissions or layout settings may enter the visual configuration.
const prefix = "Prizma/2 "
const maximum = 12
const maxCode = 8192
const fields = ["id", "name", "about", "levels", "cards", "tabs", "start", "figures", "switcherLight", "preset",
    "ground", "bright", "card", "raised", "chip", "pressed", "quiet", "soft", "faint", "edge", "outer", "inner", "icons", "settings", "glass"]
const glassBounds = { cornerRoundness:100, glassTransparency:40, shadowStrength:100, glowStrength:100,
    rimThickness:100, rimTransparency:100, rimColor:5, blurBehind:1, widgetSpacing:20 }
function exact(value, keys) { return !!value && typeof value === "object" && !Array.isArray(value)
    && Object.keys(value).length === keys.length && keys.every(key => Object.prototype.hasOwnProperty.call(value,key)) }
function integer(value, min, max) { return Number.isInteger(value) && value >= min && value <= max }
function message(value, max) { return typeof value === "string" && value.length > 0 && value.length <= max
    && value.trim() === value && !/[<>\u0000-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]/.test(value) }
function color(value, alpha) { return typeof value === "string" && (alpha ? /^#[0-9a-f]{6}([0-9a-f]{2})?$/i : /^#[0-9a-f]{6}$/i).test(value) }
function rgba(hex) {
    const h = hex.slice(1)
    const channels = h.match(/../g).map(part => parseInt(part,16))
    return h.length === 8 ? { a:channels[0]/255, rgb:channels.slice(1) } : { a:1, rgb:channels }
}
function over(top, below) { return top.rgb.map((channel, i) => channel * top.a + below[i] * (1 - top.a)) }
function luminance(rgb) {
    return rgb.map(part => { const c = part / 255; return c <= 0.04045 ? c / 12.92 : ((c + .055) / 1.055) ** 2.4 })
        .reduce((sum, channel, i) => sum + channel * [.2126,.7152,.0722][i],0)
}
function contrast(a,b) { const values = [luminance(a), luminance(b)].sort((one,two) => two-one); return (values[0]+.05)/(values[1]+.05) }
function readable(theme) {
    const ground = rgba(theme.ground).rgb
    const pale = (Math.max(...ground) + Math.min(...ground)) / 510 > .65
    const ink = pale ? [25,24,43] : [245,245,247]
    const surfaces = [ground]
    // The transparent background is tested against the worst solid backdrop.
    if (theme.cards === "glass" && theme.glass.blurBehind)
        surfaces.push(over({a:1-theme.glass.glassTransparency/100,rgb:ground}, pale ? [0,0,0] : [255,255,255]))
    for (const surface of surfaces) for (const key of ["card","raised","chip","pressed"]) {
        const background = over(rgba(theme[key]),surface)
        if (contrast(ink,background) < 4.5 || contrast(rgba(theme.quiet).rgb,background) < 3
            || contrast(rgba(theme.soft).rgb,background) < 3 || contrast(rgba(theme.faint).rgb,background) < 2.5) return false
    }
    return contrast(ink,ground) >= 4.5
}
function valid(pack) {
    if (!exact(pack,["format","version","author","license","theme"]) || pack.format !== "prizma-theme" || pack.version !== 1
        || !message(pack.author,48) || typeof pack.license !== "string" || !/^[A-Za-z0-9.+-]{1,40}$/.test(pack.license)) return false
    const t = pack.theme
    if (!exact(t,fields) || typeof t.id !== "string" || !/^community\.[a-z0-9][a-z0-9-]{0,47}$/.test(t.id)
        || !message(t.name,32) || !message(t.about,140)
        || !["bar","ring"].includes(t.levels) || !["solid","glass","line","cut","neon"].includes(t.cards)
        || !["dot","fill","words"].includes(t.tabs) || !["warm","own"].includes(t.start) || !["bold","light"].includes(t.figures)
        || typeof t.switcherLight !== "boolean" || ![-1,0,1,2,3].includes(t.preset)
        || !integer(t.outer,0,32) || !integer(t.inner,0,24)) return false
    if (!["ground","bright","quiet","soft","faint"].every(key => color(t[key],false))
        || !["card","raised","chip","pressed","edge"].every(key => color(t[key],true))) return false
    if (!exact(t.icons,["tab"]) || !["line","color"].includes(t.icons.tab)
        || !exact(t.settings,["pace","dockOpacity"]) || !integer(t.settings.pace,25,250) || !integer(t.settings.dockOpacity,60,100)
        || !exact(t.glass,Object.keys(glassBounds)) || !Object.keys(glassBounds).every(key => integer(t.glass[key],0,glassBounds[key]))) return false
    return readable(t)
}
// Run only after JSON.parse establishes valid JSON, on bounded input. The
// lexical scan keeps string contents opaque and compares decoded member names
// per object, including escaped spellings. For a stored array, flag only its
// affected top-level record; a bad legacy record must not hide valid siblings.
function ambiguousEntries(raw) {
    const duplicates = new Set(), stack = []
    const tokens = /"(?:\\.|[^"\\])*"|[{}\[\],]/g
    let entry = 0, token
    while ((token = tokens.exec(raw)) !== null) {
        const first = token[0][0]
        if (first === "{" || first === "[") stack.push(first === "{" ? new Set() : null)
        else if (first === "}" || first === "]") stack.pop()
        else if (first === "," && stack.length === 1 && stack[0] === null) ++entry
        else if (first === '"' && stack.length && stack[stack.length - 1] !== null) {
            let after = tokens.lastIndex
            while (/\s/.test(raw[after] ?? "")) ++after
            if (raw[after] !== ":") continue
            const key = JSON.parse(token[0]), keys = stack[stack.length - 1]
            if (keys.has(key)) duplicates.add(entry)
            keys.add(key)
        }
    }
    return duplicates
}
function parse(code) {
    if (typeof code !== "string" || code.length > maxCode) return null
    try {
        const raw = code.startsWith(prefix) ? code.slice(prefix.length) : code
        const pack = JSON.parse(raw)
        return valid(pack) && ambiguousEntries(raw).size === 0 ? pack : null
    } catch (_) { return null }
}
function encode(pack) { return valid(pack) ? prefix + JSON.stringify(pack) : "" }
function installed(saved) {
    if (typeof saved !== "string" || saved.length > maximum * maxCode * 2) return []
    try {
        const input = JSON.parse(saved)
        if (!Array.isArray(input)) return []
        const seen = new Set(), output = [], ambiguous = ambiguousEntries(saved)
        for (let i = 0; i < Math.min(input.length, maximum * 4); ++i) {
            const pack = input[i]
            if (ambiguous.has(i) || !valid(pack) || seen.has(pack.theme.id)) continue
            seen.add(pack.theme.id); output.push(pack)
            if (output.length === maximum) break
        }
        return output
    } catch (_) { return [] }
}

// Capture the current appearance, never the surrounding workspace or any
// preferences that aren't visual tokens. Invalid contrast is not auto-repaired.
function draft(base, metadata, visual) {
    if (!base || !metadata || !visual) return null
    const theme = {}
    for (const key of fields) theme[key] = base[key]
    theme.id = "community." + String(metadata.slug ?? "")
    theme.name = metadata.name; theme.about = metadata.about
    for (const key of ["ground", "bright", "card", "raised", "chip", "pressed", "quiet", "soft", "faint", "edge"])
        theme[key] = visual[key]
    theme.settings = {pace:visual.settings?.pace,dockOpacity:visual.settings?.dockOpacity}
    theme.icons = {tab:visual.icons?.tab}
    theme.glass = {}
    for (const key of Object.keys(glassBounds)) theme.glass[key] = visual.glass?.[key]
    const pack = {format:"prizma-theme",version:1,author:metadata.author,license:metadata.license,theme}
    return valid(pack) ? pack : null
}
