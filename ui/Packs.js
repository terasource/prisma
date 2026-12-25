.pragma library

// Ways to draw every symbol, and the names those symbols go by in icon themes.
const drawn = [["line", "Çizgi"], ["color", "Renkli"], ["bold", "Kalın"], ["tile", "Apple"], ["windows", "Windows"], ["material", "Android"],
    ["circle", "Daire"], ["compact", "Kompakt"], ["glass", "Cam"], ["neon", "Neon"], ["pastel", "Pastel"], ["mono", "Siyah beyaz"],
    ["ink", "Koyu"], ["outline", "Çerçeve"], ["aurora", "Gökkuşağı"], ["retro", "Retro"]]

function outside(style) { return /^(?:theme|own):/.test(style ?? "") }

function look(style, tone) {
    const light = tone.hslLightness > 0.8
    const shifted = Qt.hsla((Math.max(0, tone.hslHue) + 0.14) % 1, Math.max(0.6, tone.hslSaturation), 0.55, 1)
    const base = { radius: 0.28, scale: 1.3, glyph: 0.68, weight: 1.75, top: Qt.lighter(tone, 1.22), bottom: Qt.darker(tone, 1.14),
        ink: light ? "#141416" : "#ffffff", border: "transparent", line: 0, shadow: "transparent" }
    const own = {
        tile: {},
        windows: { radius: 0.12, top: Qt.lighter(tone, 1.32), bottom: tone, glyph: 0.72 },
        material: { radius: 0.38, top: Qt.hsla(tone.hslHue, tone.hslSaturation * 0.55, 0.24, 1), bottom: Qt.hsla(tone.hslHue, tone.hslSaturation * 0.55, 0.24, 1),
            ink: Qt.hsla(tone.hslHue, Math.min(0.9, tone.hslSaturation), 0.82, 1) },
        circle: { radius: 0.5, glyph: 0.6 },
        compact: { radius: 0.3, scale: 1.06, glyph: 0.74, weight: 2.1 },
        glass: { top: Qt.alpha(tone, 0.5), bottom: Qt.alpha(tone, 0.16), border: "#70ffffff", line: 1 },
        neon: { radius: 0.3, top: Qt.alpha(tone, 0.2), bottom: Qt.alpha(tone, 0.06), ink: Qt.lighter(tone, 1.35), border: Qt.lighter(tone, 1.15), line: 1.4 },
        pastel: { radius: 0.34, top: Qt.hsla(tone.hslHue, tone.hslSaturation * 0.8, 0.88, 1), bottom: Qt.hsla(tone.hslHue, tone.hslSaturation * 0.75, 0.78, 1),
            ink: Qt.hsla(tone.hslHue, tone.hslSaturation * 0.8, 0.3, 1), weight: 2 },
        mono: { top: "#fbfbfd", bottom: "#dcdce0", ink: "#141416" },
        ink: { top: "#3a3a3e", bottom: "#1b1b1e", ink: Qt.lighter(tone, 1.15), border: "#26ffffff", line: 1 },
        outline: { radius: 0.32, top: "transparent", bottom: "transparent", ink: tone, border: tone, line: 1.6 },
        aurora: { top: Qt.lighter(tone, 1.15), bottom: shifted },
        retro: { radius: 0, scale: 1.18, top: tone, bottom: tone, ink: "#141416", border: "#141416", line: 1.4, shadow: "#f5f5f7", weight: 2.3 }
    }
    return own[style] ? Object.assign(base, own[style]) : null
}

const names = {
    music: ["multimedia-audio-player", "multimedia-player", "applications-multimedia", "folder-music"],
    globe: ["internet-web-browser", "web-browser", "applications-internet"],
    bell: ["preferences-desktop-notification", "preferences-desktop-notification-bell", "notifications"],
    folder: ["system-file-manager", "folder", "folder-documents"],
    clipboard: ["klipper", "gpaste", "clipboard", "edit-paste"],
    apps: ["applications-all", "launchpad", "preferences-desktop-apps", "applications-other"],
    grid: ["preferences-desktop-apps", "applications-all", "applications-other", "launchpad"],
    sliders: ["preferences-desktop", "preferences-other", "multimedia-volume-control"],
    dots: ["spectacle", "applets-screenshooter", "org.kde.spectacle", "accessories-screenshot", "camera-photo"],
    phone: ["kdeconnect", "smartphone", "phone"],
    headphones: ["audio-headphones", "audio-headset", "preferences-desktop-sound", "teamspeak"],
    gear: ["preferences-system", "systemsettings"],
    download: ["folder-download", "folder-downloads", "kget", "download"],
    note: ["accessories-notes", "knotes", "xpad", "accessories-text-editor"],
    volume: ["preferences-desktop-sound", "multimedia-volume-control", "audio-speakers", "pavucontrol"],
    muted: ["preferences-desktop-sound", "multimedia-volume-control", "audio-speakers", "pavucontrol"],
    battery: ["preferences-system-power-management", "preferences-system-power", "gnome-power-manager", "battery"],
    charging: ["preferences-system-power-management", "preferences-system-power", "gnome-power-manager", "battery"],
    weather: ["indicator-weather", "weather", "org.gnome.Weather", "weather-clear"],
    search: ["start-here", "start-here-kde", "distributor-logo", "system-search"],
    memory: ["ksysguard", "utilities-system-monitor", "org.kde.plasma-systemmonitor", "gnome-system-monitor"],
    layouts: ["preferences-system-windows", "folder-development", "applications-development", "kdevelop"]
}
function known(symbol) { return (names[symbol] ?? []).concat([symbol]) }
