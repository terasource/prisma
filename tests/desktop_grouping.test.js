const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const load = name => fs.readFileSync(path.resolve(__dirname,'../ui',name),'utf8').replace('.pragma library','').replace(/^\.import.*$/mg,'')
const Organizer = Function(load('DesktopOrganizer.js')+'\nreturn {parse,encode,createGroup,addLocal,addApp,localReference,resolveApp,groupName,maxTotal};')()
const Grouping = Function('Organizer',load('DesktopGrouping.js')+'\nreturn {propose,apply};')(Organizer)
const labels = {work:'Work',apps:'Apps',projects:'Projects'}
const catalog = [{id:'browser.desktop', name:'Browser'}]
const selected = [
    {kind:'file',ref:'file:///tmp/Contract.PDF'},
    {kind:'folder',ref:'file:///tmp/Code'},
    {kind:'app',ref:'browser.desktop'},
    {kind:'file',ref:'file:///tmp/Photo.jpg'},
    {kind:'file',ref:'file:///tmp/Contract.PDF'},
    {kind:'file',ref:'file:///tmp/unknown.exe'}
]

test('mixed selected references get explainable suggestions with no actual changes until apply', () => {
    const state = Organizer.parse(''), before = Organizer.encode(state)
    const plan = Grouping.propose(state, selected, catalog, labels)
    assert.equal(Organizer.encode(state),before)
    assert.equal(plan.invalid,1)
    assert.deepEqual(plan.rows.map(row=>[row.status,row.name]),[['ready','Work'],['ready','Projects'],['ready','Apps'],['unmatched',''],['duplicate','Work']])
    const result = Grouping.apply(state,plan,[0,2],catalog)
    assert.equal(result.error,'')
    assert.deepEqual(result.state.groups.map(g=>[g.name,g.items[0].ref]),[['Work','file:///tmp/Contract.PDF'],['Apps','browser.desktop']])
    assert.equal(Organizer.encode(state),before)
})

test('already organized references are skipped, stale previews and tampered targets are refused', () => {
    let state=Organizer.createGroup(Organizer.parse(''),'Work')
    state=Organizer.addLocal(state,state.groups[0].id,'file','file:///tmp/Contract.PDF')
    const plan=Grouping.propose(state,selected,catalog,labels)
    assert.equal(plan.rows[0].status,'existing')
    assert.equal(Grouping.apply(state,plan,[0],catalog).error,'selection')
    const changed=Organizer.createGroup(state,'New')
    assert.equal(Grouping.apply(changed,plan,[1],catalog).error,'stale')
    const tampered={...plan,rows:plan.rows.map((r,i)=>i===1?{...r,name:'Hijacked'}:r)}
    assert.equal(Grouping.apply(state,tampered,[1],catalog).error,'stale')
    assert.equal(Grouping.apply(state,plan,[2],[]).error,'stale')
})

test('group creation capacity failures leave original state completely unchanged', () => {
    let state=Organizer.parse('')
    for(let i=0;i<11;i++) state=Organizer.createGroup(state,'Group '+i)
    const before=Organizer.encode(state),plan=Grouping.propose(state,selected,catalog,labels)
    const result=Grouping.apply(state,plan,[0,1],catalog)
    assert.equal(result.error,'capacity')
    assert.equal(result.state,null)
    assert.equal(Organizer.encode(state),before)
    assert.equal(Grouping.propose(state,Array(121).fill(selected[0]),catalog,labels),null)
})
