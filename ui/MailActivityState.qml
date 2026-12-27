import QtQuick

// Adapter over existing desktop notice feeds. No mailbox polling or account credentials.
QtObject {
    id: state
    property var feed: null
    property bool blocked: false
    property double clearedAt: 0
    property var dismissed: []
    readonly property var rows: {
        if (blocked) return []
        const result = []
        const seen = new Set()
        for (const notice of (feed?.history ?? [])) {
            const group = sourceGroup(notice.source)
            if (!group || notice.id === undefined || !(Number(notice.at) > clearedAt)) continue
            const key = entryKey(notice, group)
            if (dismissed.includes(key) || seen.has(key)) continue
            seen.add(key)
            result.push({key: key, id: notice.id, group: group, source: String(notice.source),
                         summary: String(notice.summary ?? "").slice(0, 512),
                         at: Number(notice.at), actionable: notice.actionable === true && notice.current !== false})
        }
        return result.sort((a, b) => b.at - a.at)
    }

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
    function entryKey(notice, group) { return JSON.stringify([String(notice.id), Number(notice.at), group]) }
    function dismiss(key) {
        if (blocked || !rows.some(row => row.key === key)) return false
        dismissed = dismissed.concat([key]).slice(-2000)
        return true
    }
    function clear() {
        if (!blocked) dismissed = [...new Set(dismissed.concat(rows.map(row => row.key)))].slice(-2000)
    }
    function open(key) {
        if (blocked || !feed) return false
        const row = rows.find(item => item.key === key)
        return !!row?.actionable && feed.open(row.id) === true
    }
}
