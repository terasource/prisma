.pragma library
.import "DesktopOrganizer.js" as Organizer

// Pure, bounded reference classification. A plan is not a filesystem action.
// Every local path is normalized by the organizer; every application identity
// must exist in the supplied trusted catalogue. Actual application is atomic
// in memory and revalidates the reviewed state against the current revision.
const documents = new Set(['pdf','doc','docx','odt','rtf','txt','md','csv','xls','xlsx','ods','ppt','pptx','odp','tex'])
function normalize(input,catalog) {
    if (!input || typeof input !== 'object') return null
    if (input.kind === 'app') {
        const row = Organizer.resolveApp({kind:'app',ref:input.ref},catalog)
        return row ? {kind:'app',ref:row.id,label:row.name} : null
    }
    return Organizer.localReference(input.kind,input.ref)
}
function classify(item) {
    if (item.kind === 'app') return 'apps'
    if (item.kind === 'folder') return 'projects'
    const basename = decodeURIComponent(item.ref.split('/').slice(-1)[0] ?? '')
    const dot = basename.lastIndexOf('.')
    return dot > 0 && documents.has(basename.slice(dot+1).toLowerCase()) ? 'work' : ''
}
function namesFor(labels) {
    if (!labels) return null
    const names = {work:Organizer.groupName(labels.work),apps:Organizer.groupName(labels.apps),projects:Organizer.groupName(labels.projects)}
    const list = Object.values(names)
    return list.every(Boolean) && new Set(list.map(name=>name.toLowerCase())).size === list.length ? names : null
}
function itemKey(item) { return item.kind + ':' + item.ref }
function propose(state,selection,catalog,labels) {
    const base = Organizer.encode(state), names = namesFor(labels)
    if (base === null || !names || !Array.isArray(selection) || selection.length > Organizer.maxTotal) return null
    const present = new Set()
    for (const group of state.groups) for (const item of group.items) present.add(itemKey(item))
    const seen = new Set(), rows = []
    let invalid = 0
    for (const source of selection) {
        const item = normalize(source,catalog)
        if (!item) { invalid++; continue }
        const key = itemKey(item), reason = classify(item), name = reason ? names[reason] : ''
        const group = name ? state.groups.find(row=>row.name.toLowerCase()===name.toLowerCase()) : null
        const status = seen.has(key) ? 'duplicate' : present.has(key) ? 'existing' : name ? 'ready' : 'unmatched'
        seen.add(key)
        rows.push({item,status,reason,name,groupId:group?.id ?? ''})
    }
    return {base,labels:names,rows,invalid}
}
function apply(state,plan,indices,catalog) {
    const fail = error => ({state:null,error})
    if (!plan || Organizer.encode(state) !== plan.base || !Array.isArray(plan.rows) || plan.rows.length > Organizer.maxTotal) return fail('stale')
    // Recompute trusted classification and catalogue data, rather than applying
    // arbitrary caller-supplied group names or stale reconstructed rows.
    const reviewed = propose(state,plan.rows.map(row=>row.item),catalog,plan.labels)
    if (!reviewed || JSON.stringify(reviewed.rows) !== JSON.stringify(plan.rows)) return fail('stale')
    if (!Array.isArray(indices) || !indices.length || indices.length > reviewed.rows.length
        || new Set(indices).size !== indices.length || indices.some(index=>!Number.isInteger(index) || reviewed.rows[index]?.status !== 'ready')) return fail('selection')
    let next = state
    for (const index of indices.slice().sort((a,b)=>a-b)) {
        const row = reviewed.rows[index]
        let group = next.groups.find(group=>group.name.toLowerCase()===row.name.toLowerCase())
        if (!group) {
            next = Organizer.createGroup(next,row.name)
            if (!next) return fail('capacity')
            group = next.groups[next.groups.length - 1]
        }
        next = row.item.kind === 'app' ? Organizer.addApp(next,group.id,row.item.ref,catalog)
            : Organizer.addLocal(next,group.id,row.item.kind,row.item.ref)
        if (!next) return fail('capacity')
    }
    return {state:next,error:''}
}
