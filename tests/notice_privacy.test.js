const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const source = fs.readFileSync(path.resolve(__dirname, '../ui/NoticePrivacy.js'), 'utf8').replace('.pragma library', '')
const { sourceGroup, allowed, visibleRows } = Function(source + '\nreturn {sourceGroup,allowed,visibleRows};')()
const rows = [
    {id:1, at:100, source:'Microsoft Outlook', summary:'private title', body:'OTP 123456'},
    {id:2, at:101, source:'Thunderbird', summary:'another mail'},
    {id:3, at:102, source:'Proton VPN', summary:'connected'},
    {id:4, at:103, source:'Firefox', summary:'ordinary app'},
    {id:5, at:49, source:'Mail', summary:'cleared'}
]
test('recognized mail is private across every desktop notice view; similarly named apps are not classified as mail', () => {
    assert.equal(sourceGroup('Microsoft Outlook'), 'Outlook')
    assert.equal(sourceGroup('Proton VPN'), '')
    assert.deepEqual(visibleRows(rows,50,false,false).map(r=>r.id),[1,2,3,4])
    assert.deepEqual(visibleRows(rows,50,true,false).map(r=>r.id),[3,4])
    assert.deepEqual(visibleRows(rows,50,false,true),[])
})
test('a retained mail flash or old delegate cannot open or copy a notice after privacy is enabled', () => {
    const retained = rows[0]
    assert.equal(allowed(retained,false,false),true)
    assert.equal(allowed(retained,true,false),false)
    assert.equal(allowed(rows[2],true,false),true)
    assert.equal(allowed(rows[2],false,true),false)
    assert.equal(allowed(null,false,false),false)
})
