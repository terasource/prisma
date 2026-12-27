const {readFileSync} = require('node:fs')
const {resolve} = require('node:path')
const {test} = require('node:test')
const assert = require('node:assert/strict')
const {matching, completionEligible, activeSnoozes, snoozeCompletion, restoreCompletion, historySlice, snoozeDurationMs, maxSnoozes}=new Function(readFileSync(resolve(__dirname,'../ui/NotificationFilters.js'),'utf8').replace('.pragma library','')+'\nreturn {matching, completionEligible, activeSnoozes, snoozeCompletion, restoreCompletion, historySlice, snoozeDurationMs, maxSnoozes}')()
const rows=[{desktop:true,source:'Mail',summary:'İstanbul görüşmesi',body:'Çarşamba',at:20},{desktop:false,source:'Codex',project:'Prizma',cwd:'/private/not-indexed',approval:true,at:10},{desktop:false,source:'Claude',project:'Other',at:2}]
test('multi-word Turkish folding and public fields only',()=>{
    assert.deepEqual(matching(rows,'istanbul carsamba','all',0),[rows[0]])
    assert.deepEqual(matching(rows,'not-indexed','all',0),[])
    assert.deepEqual(matching(rows,'codex prizma','all',0),[rows[1]])
})
test('categories are applied before grouping without mutating input',()=>{
    assert.deepEqual(matching(rows,'','desktop',0),[rows[0]])
    assert.deepEqual(matching(rows,'','ai',0),rows.slice(1))
    assert.deepEqual(matching(rows,'','approval',0),[rows[1]])
    assert.deepEqual(matching(rows,'','unread',10),[rows[0]])
    assert.equal(rows.length,3)
})

const finished = {id:'turn:abc', at:100, approval:false, source:'Codex', project:'Private project', cwd:'/private/path'}
const approval = {id:'turn:approve', at:101, approval:true, source:'Codex'}
const critical = {desktop:true, id:'turn:abc', at:100, urgency:2, approval:false, source:'System'}
const unknown = {id:'unknown', at:102, source:'Unknown'}
const history = [finished, approval, critical, unknown]
test('only exact known completion identities are eligible, never approval/desktop/unknown', ()=>{
    assert.equal(completionEligible(finished),true)
    for (const row of [approval,critical,unknown,{...finished,agentFeed:true},{...finished,critical:true},{...finished,urgency:2},{...finished,id:''},{...finished,at:NaN}])
        assert.equal(completionEligible(row),false)
    assert.equal(snoozeCompletion([],history,approval,1000),null)
    assert.equal(snoozeCompletion([],history,critical,1000),null)
    assert.equal(snoozeCompletion([],history,{...finished,at:99},1000),null)
})
test('session snooze stores only identity and explicit expiry, and leaves protected rows visible', ()=>{
    const entries=snoozeCompletion([],history,finished,1000)
    assert.deepEqual(entries,[{id:'turn:abc',at:100,createdAt:1000,expiresAt:1000+snoozeDurationMs}])
    assert.deepEqual(historySlice(history,entries,false),[approval,critical,unknown])
    assert.deepEqual(historySlice(history,entries,true),[finished])
    assert.equal(snoozeCompletion(entries,history,finished,1001),null,'no silent extension')
    assert.deepEqual(activeSnoozes(entries,history,1000+snoozeDurationMs),[])
    assert.deepEqual(activeSnoozes(entries,history,999),[],'backward clock expires rather than extending')
    assert.deepEqual(activeSnoozes(entries,[{...finished,approval:true}],2000),[],'fresh approval stays visible')
    assert.deepEqual(activeSnoozes(entries,[],2000),[],'evicted or cleared notice expires')
    assert.deepEqual(restoreCompletion(entries,history,finished,2000),[])
    assert.equal(restoreCompletion(entries,history,critical,2000),null)
    assert.equal(history.length,4,'never mutates original history')
})
test('snooze capacity is bounded and does not drop existing valid entries', ()=>{
    const many=Array.from({length:maxSnoozes+1},(_,i)=>({...finished,id:'turn:'+i,at:i+1}))
    let entries=[]
    for (let i=0;i<maxSnoozes;i++) entries=snoozeCompletion(entries,many,many[i],1000)
    assert.equal(entries.length,maxSnoozes)
    assert.equal(snoozeCompletion(entries,many,many[maxSnoozes],1000),null)
    assert.deepEqual(activeSnoozes(entries,many,2000),entries)
})
