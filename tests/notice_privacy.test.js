const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const source = fs.readFileSync(path.resolve(__dirname, '../ui/NoticePrivacy.js'), 'utf8').replace('.pragma library', '')
const { sourceGroup, allowed, visibleRows, receiptKey, currentReceipt, codeFor, openReceipt } = Function(source + '\nreturn {sourceGroup,allowed,visibleRows,receiptKey,currentReceipt,codeFor,openReceipt};')()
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

test('same group, ID and timestamp never alias exact source or KDE receipt', () => {
    const old = {id:21, at:100, receipt:'1', source:'Outlook (new)', summary:'Verification', body:'123456', actionable:true}
    const replacement = {...old, receipt:'2', body:'654321'}
    const sourceChanged = {...old, source:'Microsoft Outlook'}
    assert.notEqual(receiptKey(old),receiptKey(replacement))
    assert.notEqual(receiptKey(old),receiptKey(sourceChanged))
    assert.equal(currentReceipt([replacement],old),null)
    assert.equal(currentReceipt([sourceChanged],old),null)
    assert.equal(currentReceipt([{...old,current:false}],old),null)
    assert.equal(currentReceipt([old,old],old),null)
    assert.deepEqual(currentReceipt([old],old),old)
    assert.equal(codeFor(old),'123456')
    assert.equal(codeFor(replacement),'654321')
    assert.equal(codeFor({...old, summary:'Newsletter', body:'123456'}),'')
    assert.ok(!receiptKey(old).includes('123456') && !receiptKey(old).includes('Verification'))
})
test('KDE exact receipt action never degrades to raw ID; native legacy action stays explicit', () => {
    const row = {id:21, at:100, receipt:'1', source:'Mail', current:true, actionable:true}
    const calls = []
    const exact = {openReceipt(id,receipt){ calls.push([id,receipt]); return true },open(id){ calls.push(id); return true }}
    assert.equal(openReceipt(exact,{...row,receipt:''}),false)
    assert.equal(openReceipt(exact,{...row,current:false}),false)
    assert.equal(openReceipt(exact,{...row,actionable:false}),false)
    assert.equal(openReceipt(exact,row),true)
    assert.deepEqual(calls,[[21,'1']])
    assert.equal(openReceipt({open(id){calls.push(id);return true}},row),true)
    assert.deepEqual(calls,[[21,'1'],21])
})
