.pragma library

// A colour of its own for every symbol, the same wherever it appears.
const named = {
    music: "#ff375f", disc: "#ff375f", globe: "#0a84ff", bell: "#ff453a", "bell-off": "#bf5af2", folder: "#32ade6",
    clipboard: "#30d158", apps: "#0a84ff", grid: "#ff9f0a", sliders: "#5e5ce6", dots: "#bf5af2", phone: "#30d158", headphones: "#ff2d92",
    gear: "#8e8e93", settings: "#8e8e93", download: "#0a84ff", note: "#ffcc00", volume: "#ff2d92", muted: "#ff453a",
    battery: "#30d158", charging: "#30d158", weather: "#ffb340", search: "#5e5ce6", layouts: "#5e5ce6", windows: "#0a84ff",
    timer: "#ff9f0a", calendar: "#ff453a", tokens: "#bf5af2", cpu: "#0a84ff", heat: "#ff6b4a", heart: "#ff375f", memory: "#ff9f0a", picture: "#30d158",
    camera: "#0a84ff", scissors: "#30d158", dropper: "#ff2d92", scan: "#ff9f0a", record: "#ff453a", stop: "#ff453a", dot: "#ff453a",
    history: "#ff9f0a", microphone: "#ff9f0a", "mic-muted": "#ff453a", terminal: "#30d158", editor: "#0a84ff", spark: "#bf5af2",
    appearance: "#ff2d92", sun: "#ffb340", night: "#5e5ce6", wifi: "#0a84ff", bluetooth: "#0a84ff", gamepad: "#bf5af2",
    check: "#30d158", link: "#0a84ff", text: "#ff9f0a", power: "#ff453a", lock: "#8e8e93", refresh: "#30d158", claude: "#d97757",
    codex: "#5e5ce6", gemini: "#4285f4", play: "#ff375f", calculator: "#ff9f0a", currency: "#30d158", ruler: "#32ade6", pin: "#ff453a", smile: "#ffcc00", eye: "#0a84ff", arrow: "#ff453a"
}
function of(symbol, fallback) { return named[symbol] ?? fallback ?? "#8e8e93" }

const choices = ["#ff453a", "#ff9f0a", "#ffcc00", "#30d158", "#32ade6", "#0a84ff", "#5e5ce6", "#bf5af2", "#ff2d92", "#8e8e93", "#f5f5f7"]
const symbols = ["apps", "music", "globe", "bell", "folder", "clipboard", "grid", "sliders", "dots", "phone", "headphones", "gear", "download", "note",
    "volume", "battery", "weather", "timer", "calendar", "picture", "camera", "spark", "sun", "night", "gamepad", "terminal", "editor",
    "windows", "layouts", "search", "disc", "microphone", "link", "text", "tokens", "cpu", "heat", "memory", "play", "power", "lock", "pin"]

// The colour of a site or program that plays, or else one that belongs to the title.
function media(brand, app, title) {
    const known = { youtube: "#ff0033", youtubemusic: "#ff0033", spotify: "#1db954", soundcloud: "#ff5500", twitch: "#9146ff", netflix: "#e50914" }
    if (known[brand]) return known[brand]
    if (/spotify/i.test(app ?? "")) return known.spotify
    const hue = Array.from(String(title ?? "")).reduce((sum, letter) => (sum * 31 + letter.charCodeAt(0)) % 360, 210)
    return String(Qt.hsla(hue / 360, 0.72, 0.52, 1))
}
