.pragma library

function sourceGroup(source) {
    const name = String(source ?? "").trim().toLowerCase()
    if (/^(?:microsoft[ .])?outlook(?: \((?:new|classic)\)| for windows|forwindows(?:_[a-z0-9]+)?|\.desktop)?$/.test(name)) return "Outlook"
    if (/^(?:mozilla[ .]|org\.mozilla\.)?thunderbird(?:\.desktop)?$/.test(name)) return "Thunderbird"
    if (/^(?:google[ .])?gmail(?:\.desktop)?$/.test(name)) return "Gmail"
    if (/^(?:proton ?mail|ch\.protonmail\.desktop)(?:\.desktop)?$/.test(name)) return "Proton Mail"
    if (/^(?:spark mail|spark desktop|com\.readdle\.spark(?:desktop)?)(?:\.desktop)?$/.test(name)) return "Spark Mail"
    if (/^(?:org\.gnome\.)?geary(?:\.desktop)?$/.test(name)) return "Geary"
    if (/^(?:org\.gnome\.)?evolution(?:\.desktop)?$/.test(name)) return "Evolution"
    if (/^(?:org\.kde\.)?kmail2?(?:\.desktop)?$/.test(name)) return "KMail"
    if (/^(?:(?:apple |windows )?mail|mail and calendar|posta|microsoft\.windowscommunicationsapps(?:_[a-z0-9]+)?|com\.apple\.mail)$/.test(name)) return "Mail"
    return ""
}

function allowed(row, privateMail, presentation) { return !presentation && !!row && (!privateMail || !sourceGroup(row.source)) }
function visibleRows(rows, clearedAt, privateMail, presentation) { return Array.from(rows ?? []).filter(row => row.at > clearedAt && allowed(row,privateMail,presentation)) }


// A daemon ID may be reused or replaced in the same millisecond. KDE adds
// a session receipt for each observed notification; native actions without a
// receipt use their exact source/ID/time only (external toasts aren't actionable).
// No message body or title is stored in local identity keys.
function receiptKey(row) {
    if (!row || !["number", "string"].includes(typeof row.id)) return ""
    const at = Number(row.at)
    if (!Number.isFinite(at) || !String(row.source ?? "") || (typeof row.id === "string" && !row.id)) return ""
    if (typeof row.id === "number" && !Number.isInteger(row.id)) return ""
    return JSON.stringify([row.id, at, String(row.source), String(row.receipt ?? "")])
}
function currentReceipt(rows, snapshot) {
    const key = receiptKey(snapshot)
    if (!key) return null
    const matches = Array.from(rows ?? []).filter(row => row.current !== false && receiptKey(row) === key)
    return matches.length === 1 ? matches[0] : null
}
function codeFor(row) {
    const words = [row?.summary, row?.body].join(" ")
    return /(?:verification|login|security|one.time|otp|doğrulama|giriş|güvenlik|onay)(?![a-z])/i.test(words)
        ? words.match(/(?:^|[^0-9])([0-9]{4,8})(?![0-9])/)?.[1] ?? "" : ""
}
function openReceipt(feed, row) {
    if (!row || row.current === false || row.actionable !== true || !feed) return false
    if (typeof feed.openReceipt === "function")
        return !!row.receipt && feed.openReceipt(row.id, row.receipt) === true
    return typeof feed.open === "function" && feed.open(row.id) === true
}
