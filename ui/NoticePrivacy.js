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
