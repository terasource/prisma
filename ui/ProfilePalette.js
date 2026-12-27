.pragma library

function normalize(value) {
    return String(value ?? "").trim().toLowerCase().replace(/ı/g,"i").normalize("NFD").replace(/[\u0300-\u036f]/g,"").replace(/ +/g," ")
}
function recognizes(input) {
    if (typeof input !== "string") return false
    const text = normalize(input.slice(0, 121))
    if (["profil sec","profil degistir","switch profile","proje modu","projeler","projects","profiller","profiles","project","proje"].includes(text)) return false
    return /^(?:(?:preview|open) +)?(?:profil|profile)(?: +|$)/.test(text)
        || /^(?:(?:preview|open) +)?(?:proje|project) +/.test(text)
        || / +(?:profilini|profili|profile|projesini|project)(?: +(?:ac|uygula|onizle))?$/.test(text)
}
function parse(input) {
    if (typeof input !== "string" || input.length > 120 || /[\r\n\t/\\]/.test(input)) return null
    const text = normalize(input)
    if (["profil sec","profil degistir","switch profile","proje modu","projeler","projects","profiller","profiles"].includes(text)) return null
    let match = /^(?:(?:preview|open) +)?(?:profil|profile)(?: +(.+))?$/.exec(text)
    if (match) return {kind:"profile",term:match[1] || ""}
    match = /^(?:(?:preview|open) +)?(?:proje|project) +(.+)$/.exec(text)
    if (match) return {kind:"project",term:match[1]}
    match = /^(.+?) +(?:profilini|profili|profile)(?: +(?:ac|uygula|onizle))?$/.exec(text)
    if (match) return {kind:"profile",term:match[1]}
    match = /^(.+?) +(?:projesini|project)(?: +(?:ac|onizle))?$/.exec(text)
    return match ? {kind:"project",term:match[1]} : null
}
function safeLabel(value, maximum) {
    return typeof value === "string" && value.trim() && value.length <= maximum && !/[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069<>/\\]/.test(value) ? value.trim() : ""
}
function describeAll(profiles) {
    const rows = Array.from(profiles ?? [])
    const ids = new Map()
    for (const profile of rows) ids.set(profile.id,(ids.get(profile.id)||0)+1)
    const described=[]
    for (const profile of rows) {
        if (typeof profile.id !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(profile.id) || ids.get(profile.id)!==1) continue
        const name=safeLabel(profile.name,120), mode=safeLabel(profile.mode,48)
        const windows=Number(profile.windows ?? 0), monitors=Number(profile.monitors ?? 0)
        if (!name || !Number.isInteger(windows) || windows<=0 || windows>128 || !Number.isInteger(monitors) || monitors<0 || monitors>128) continue
        const projectLabels=Array.from(new Set(Array.from(profile.projects ?? []).filter(path=>typeof path==="string")
            .map(path=>safeLabel(path.replace(/[/\\]+$/,"").split(/[/\\]/).pop(),96)).filter(Boolean))).sort()
        const revision = typeof profile.revision === "string" && /^[0-9a-f]{64}$/.test(profile.revision) ? profile.revision : ""
        described.push({id:profile.id,name,mode,windows,monitors,projectLabels,revision,label:[name,mode].filter(Boolean).join(" · ")})
    }
    const counts=new Map(), order=new Map()
    for(const row of described) counts.set(row.label,(counts.get(row.label)||0)+1)
    for(const row of described) {
        if(counts.get(row.label)>1) {
            const next=(order.get(row.label)||0)+1; order.set(row.label,next); row.label += " · "+next
        }
    }
    return described
}
function byId(profiles,id) { return describeAll(profiles).find(row=>row.id===id) || null }
function candidates(profiles, request) {
    if (!request || !["profile","project"].includes(request.kind)) return []
    const term=request.term
    return describeAll(profiles).map((row,index)=>{
        const labels=request.kind==="project" ? row.projectLabels.map(normalize) : [normalize(row.name),normalize(row.label)]
        const score=!term?1:labels.some(label=>label===term)?3:labels.some(label=>label.includes(term))?2:0
        return {row,index,score}
    }).filter(item=>item.score>0).sort((a,b)=>b.score-a.score || a.index-b.index).slice(0,32).map(item=>item.row)
}
function current(profiles,selected) {
    if(!selected) return null
    const row=byId(profiles,selected.id)
    if(!row || row.name!==selected.name || row.mode!==selected.mode || row.windows!==selected.windows || row.monitors!==selected.monitors || row.revision!==(selected.revision||"")
        || JSON.stringify(row.projectLabels)!==JSON.stringify(selected.projectLabels)) return null
    return row
}
