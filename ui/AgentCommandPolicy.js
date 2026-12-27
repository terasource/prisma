.pragma library

// Validation and preview policy only. This module has no transport, process,
// filesystem, account access, action executor, or grant of user authority.
const version = 1
const maxRequest = 16384
const maxPreviewLifeMs = 60000
function exact(obj, keys) {
    return !!obj && typeof obj === 'object' && !Array.isArray(obj)
        && Object.keys(obj).length === keys.length
        && keys.every(key => Object.prototype.hasOwnProperty.call(obj,key))
}
function id(value) { return typeof value === 'string' && /^[A-Za-z0-9_-]{1,64}$/.test(value) }
function tokenId(value) { return typeof value === 'string' && /^[A-Za-z0-9_-]{32,128}$/.test(value) }
function name(value) {
    return typeof value === 'string' && value.length > 0 && value.length <= 48 && value === value.trim()
        && !/[\u0000-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]/.test(value)
}
function intent(params) {
    if (!exact(params,['action','arguments'])) return false
    const args = params.arguments
    switch (params.action) {
    case 'theme.select':
        return exact(args,['themeId']) && typeof args.themeId === 'string' && /^[a-z0-9][a-z0-9._-]{0,63}$/.test(args.themeId)
    case 'group.create': return exact(args,['name']) && name(args.name)
    case 'group.rule':
        return exact(args,['selectionId','groupId','extension']) && id(args.selectionId)
            && typeof args.groupId === 'string' && /^g[1-9][0-9]{0,8}$/.test(args.groupId)
            && typeof args.extension === 'string' && /^[a-z0-9]{1,12}$/.test(args.extension)
    case 'file-rule.prepare': return exact(args,['extension']) && typeof args.extension === 'string' && /^[a-z0-9]{1,12}$/.test(args.extension)
    case 'dock-clock.prepare': return exact(args,['side']) && ['left','right'].includes(args.side)
    case 'today.place': return exact(args,['side']) && ['left','right','off'].includes(args.side)
    case 'today.anchor': return exact(args,['side','outputId']) && ['left','right'].includes(args.side) && id(args.outputId)
    case 'workspace.restore': return exact(args,['profileId']) && id(args.profileId)
    default: return false
    }
}
function validRequest(request) {
    if (!exact(request,['version','id','method','params']) || request.version !== version || !id(request.id)) return false
    switch(request.method) {
    case 'capabilities': return exact(request.params,[])
    case 'preview': return intent(request.params)
    case 'apply': case 'undo': return exact(request.params,['token']) && tokenId(request.params.token)
    default: return false
    }
}
function parseRequest(raw) {
    if (typeof raw !== 'string' || raw.length > maxRequest) return null
    let request
    try { request = JSON.parse(raw) } catch (_) { return null }
    return validRequest(request) ? request : null
}
// `record.approved` and `localApproval` are supplied by the trusted local
// controller/UI, NOT external clients. Consume the token atomically before
// applying anything. The eventual native transport creates random tokens.
function mayApply(record, request, revision, now, localApproval) {
    return !!record && validRequest(request) && request.method === 'apply'
        && validRequest(record.preview) && record.preview.method === 'preview' && !['file-rule.prepare','dock-clock.prepare'].includes(record.preview.params.action)
        && localApproval === true && record.approved === true && record.used === false
        && tokenId(record.token) && request.params.token === record.token
        && id(revision) && revision === record.revision
        && Number.isFinite(now) && now >= 0 && Number.isFinite(record.expiresAt)
        && record.expiresAt > now && record.expiresAt - now <= maxPreviewLifeMs
}
