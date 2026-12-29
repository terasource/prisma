.pragma library

// Structural defaults only. Explicit visual overrides and connector profiles
// stay above these defaults; no color, glass, permissions or window actions.
const fallback = "default"
const profiles = Object.freeze([
    Object.freeze({ id: fallback, name: "Klasik", detail: "Mevcut tema ve yerleşim ayarları.", defaults: Object.freeze({}) }),
    Object.freeze({ id: "compact", name: "Kompakt şerit", detail: "Kısa bar, kapsül gezinme, küçük ada.", defaults: Object.freeze({
        dockGap: 1, dockIcon: 26, dockBottom: 4, dockIslands: false, compactNavigation: true, pageSize: 90, homeDashboard: false
    }) }),
    Object.freeze({ id: "workspace", name: "Çalışma alanı", reference: "PixelPerch", entryHint: "Prisma düğmesi: geniş Başlat. Üst ada: ana pano ve takvim.", detail: "Başlat düğmesinde geniş çalışma alanı ve günlük pano.", defaults: Object.freeze({
        dockGap: 5, dockIcon: 34, dockBottom: 10, dockIslands: false, compactNavigation: false, pageSize: 115, homeDashboard: true,
        tabOrder: "activity,sites,phone,calendar,overview,notes,dashboard,record,controls,tools,system,call,clipboard,sessions"
    }) }),
    Object.freeze({ id: "smooth", name: "Yüzen adalar", reference: "Smooth", entryHint: "Prisma düğmesi: Başlat. Saat: dikey ana pano. Ses: hızlı ayarlar.", detail: "Kapsül gezinme, kompakt kontroller ve ayrı bar adaları.", defaults: Object.freeze({
        dockGap: 3, dockIcon: 29, dockBottom: 12, dockIslands: true, compactNavigation: true, pageSize: 100, homeDashboard: true,
        controlsLevelStyle: "bars", dockGroupOrder: "status,clock,apps,tray", dockReadingOrder: "load,memory,weather,sound,battery,event,music,limits,network,heat,updates,downloads,notes,desktop,screenTime,diskSpace"
    }) }),
    Object.freeze({ id: "refract", name: "Sağ pano", reference: "Refract", entryHint: "Prisma düğmesi: uygulama menüsü. Alt bardaki saat: sağ pano. Ses: halka kontrolleri.", detail: "Alt bardaki saatten dikey sağ pano ve bölümlü bar.", defaults: Object.freeze({
        dockGap: 2, dockIcon: 25, dockBottom: 8, dockIslands: true, dockReadingSide: "right", compactNavigation: true, pageSize: 100, homeDashboard: true, controlsLevelStyle: "rings"
    }) }),
    Object.freeze({ id: "clone", name: "Notch düzeni", reference: "Clone", entryHint: "Üst ada: kompakt sekmeler, medya, sistem ve pano. Alt bar: durum adacıkları.", detail: "Kompakt referans adası ve solda durum adacıkları.", defaults: Object.freeze({
        dockGap: 2, dockIcon: 30, dockBottom: 5, dockIslands: true, dockReadingSide: "left", dockPlace: "centre",
        compactNavigation: false, pageSize: 100, homeDashboard: false, controlsLevelStyle: "bars",
        tabOrder: "activity,sites,sessions,tools,clipboard,overview,controls,record,phone,call,notes,system,dashboard,calendar",
        dockReadingOrder: "memory,weather,battery,sound,music"
    }) })
])
function valid(id) { return typeof id === "string" && profiles.some(profile => profile.id === id) }
function normalized(id) { return valid(id) ? id : fallback }
function find(id) { return profiles.find(profile => profile.id === id) ?? profiles[0] }
function value(id, key) {
    const defaults = find(id).defaults
    return Object.prototype.hasOwnProperty.call(defaults, key) ? defaults[key] : undefined
}
function controls(key) { return profiles.some(profile => Object.prototype.hasOwnProperty.call(profile.defaults, key)) }
