.pragma library

const maxOverrideBytes = 131072
const maxStringLength = 8192
const enumValues = {
    idle: ['clock','date','weather','heat'],
    dockPlace: ['left','centre','right'],
    dockReadingSide: ['left','right'],
    motionPreset: ['personal','slow','normal','fast'],
    controlsLevelStyle: ['theme','bars','rings'],
    recordQuality: ['medium','high','very_high','ultra']
}
function hasOwn(object, key) { return Object.prototype.hasOwnProperty.call(object, key) }
function normalizedValue(key, value, defaults, bounds) {
    if (!hasOwn(defaults,key) || typeof value !== typeof defaults[key]) return undefined
    if (typeof value === 'boolean') return value
    if (typeof value === 'number') {
        if (!Number.isFinite(value) || !hasOwn(bounds,key)) return undefined
        const [min,max] = bounds[key]
        return Math.max(min, Math.min(max, Math.round(value)))
    }
    if (typeof value !== 'string' || value.length > maxStringLength || /[\u0000-\u001f\u007f]/.test(value)) return undefined
    if (hasOwn(enumValues,key) && !enumValues[key].includes(value)) return undefined
    if (key === "dockGroupOrder" && value !== "") {
        const ids = value.split(",")
        if (ids.length !== 4 || !["apps","status","tray","clock"].every(id => ids.includes(id))) return undefined
    }
    if ((key === 'accent' || key === 'ground') && value !== '' && !/^#[0-9a-f]{6}$/i.test(value)) return undefined
    if (key === 'theme' && !/^[a-z0-9][a-z0-9._-]{0,63}$/.test(value)) return undefined
    return value
}
function readOverrides(source, defaults, bounds) {
    if (typeof source !== 'string' || source.length > maxOverrideBytes) return {}
    let raw
    try { raw = JSON.parse(source) } catch (_) { return {} }
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return {}
    const clean = {}
    for (const key of Object.keys(defaults)) {
        if (!hasOwn(raw,key)) continue
        const value = normalizedValue(key,raw[key],defaults,bounds)
        if (value !== undefined) clean[key] = value
    }
    // Only these old design identifiers are consumed by Themes.formerly.
    if (hasOwn(raw,'design') && ['tayf','vitray','kesme'].includes(raw.design)) clean.design = raw.design
    return clean
}
