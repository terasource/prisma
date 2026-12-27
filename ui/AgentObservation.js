.pragma library

// Feed scopes are display-only producer claims, not provider account/session IDs.
const providers = {codex:"Codex", claude:"Claude Code", gemini:"Gemini CLI", other:"Other"}
function providerName(key) { return Object.prototype.hasOwnProperty.call(providers,key) ? providers[key] : "" }
function providerChoices(rows, all, unknown, other) {
    const keys = Array.from(new Set(rows.filter(row=>row.agentFeed).map(row=>providerName(row.agentProvider) ? row.agentProvider : "unknown")))
    const choices = keys.sort().map(key=>({key,label:key==="unknown"?unknown:key==="other"?other:providerName(key)}))
    return [{key:"all",label:all},...choices]
}
function workspaceChoices(rows, all, unknown) {
    const seen = new Map()
    for (const row of rows) if (row.agentFeed) seen.set(row.agentWorkspaceKey || "unknown",row.agentWorkspaceLabel || unknown)
    const entries = Array.from(seen.entries()).sort((a,b)=>a[1].localeCompare(b[1]) || a[0].localeCompare(b[0]))
    const totals = new Map(), counts = new Map()
    for (const [,label] of entries) totals.set(label,(totals.get(label)||0)+1)
    return [{key:"all",label:all},...entries.map(([key,label])=>{
        const count=(counts.get(label)||0)+1; counts.set(label,count)
        return {key,label:totals.get(label)>1 ? label+" · "+count : label}
    })]
}
function matches(row,state,provider,workspace) {
    if (provider!=="all" && (!row.agentFeed || (providerName(row.agentProvider)?row.agentProvider:"unknown")!==provider)) return false
    if (workspace!=="all" && (!row.agentFeed || (row.agentWorkspaceKey||"unknown")!==workspace)) return false
    if (state==="active") return row.active===true
    if (state==="attention") return ["question","approval","failed"].includes(row.phase)
    if (state==="finished") return ["finished","failed","stopped"].includes(row.phase)
    return true
}
function elapsed(row) {
    if (!row.agentFeed || typeof row.agentElapsedMs!=="number" || !Number.isFinite(row.agentElapsedMs) || row.agentElapsedMs<0 || row.agentElapsedMs>604800000) return ""
    const seconds=Math.floor(row.agentElapsedMs/1000)
    return String(Math.floor(seconds/60)).padStart(2,"0")+":"+String(seconds%60).padStart(2,"0")
}
