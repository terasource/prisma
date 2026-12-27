const { readFileSync } = require('node:fs')
const { join } = require('node:path')
const { test } = require('node:test')
const assert = require('node:assert/strict')
const vm = require('node:vm')
const context = vm.createContext({})
vm.runInContext(readFileSync(join(__dirname, '../ui/DesktopOrganizer.js'), 'utf8').replace(/^\.pragma library\n/, ''), context)
const { parse, encode, createGroup, renameGroup, removeGroup, addApp, addLocal, removeItem, resolveApp, localReference, appChoices, autoFileBatch, moveTargets, previewMove, applyMove } = context
const plain = value => JSON.parse(JSON.stringify(value))
const fresh = () => createGroup(parse(''), 'Work')
const catalog = [{ id: 'browser.desktop', name: 'Browser' }, { id: 'C:/Apps/Editor.exe', name: 'Editor' }]

test('versioned persistence never repairs or overwrites unknown/corrupt state', () => {
    assert.deepEqual(plain(parse('')), { version: 1, nextId: 1, groups: [] })
    assert.equal(parse('{"version":2,"nextId":1,"groups":[]}'), null)
    assert.equal(parse('not JSON'), null)
    assert.equal(parse(' '.repeat(131073)), null)
    const state = fresh()
    assert.deepEqual(plain(parse(encode(state))), plain(state))
    assert.equal(parse(JSON.stringify({ ...state, commands: ['run'] })), null)
    assert.equal(parse(JSON.stringify({ ...state, groups: [{ ...state.groups[0], executable: 'run' }] })), null)
})

test('groups are immutable, named, bounded, and never reuse an identifier', () => {
    let state = fresh(), original = state
    assert.equal(createGroup(state, ' work '), null)
    assert.equal(createGroup(state, 'x'.repeat(49)), null)
    assert.equal(createGroup(state, 'Bad\u0000name'), null)
    state = renameGroup(state, 'g1', 'Writing')
    assert.equal(original.groups[0].name, 'Work')
    assert.equal(state.groups[0].name, 'Writing')
    state = removeGroup(state, 'g1')
    state = createGroup(state, 'New')
    assert.equal(state.groups[0].id, 'g2')
    for (let n = 1; n < 12; n++) state = createGroup(state, 'Group ' + n)
    assert.equal(createGroup(state, 'Too many'), null)
    assert.equal(removeGroup(state, 'missing'), null)
})

test('only exact trusted catalog app IDs can be added or resolved for opening', () => {
    const state = fresh()
    assert.equal(addApp(state, 'g1', 'sh -c something', catalog), null)
    const withApp = addApp(state, 'g1', 'browser.desktop', catalog)
    assert.equal(state.groups[0].items.length, 0)
    assert.deepEqual(plain(withApp.groups[0].items[0]), { kind: 'app', ref: 'browser.desktop', label: 'Browser' })
    assert.equal(addApp(withApp, 'g1', 'browser.desktop', catalog), null)
    assert.equal(resolveApp(withApp.groups[0].items[0], []), null)
    assert.equal(resolveApp(withApp.groups[0].items[0], catalog).id, 'browser.desktop')
    assert.equal(addApp(withApp, 'g1', 'C:/Apps/Editor.exe', catalog).groups[0].items.length, 2)
    assert.equal(appChoices([catalog[0], catalog[0], { id: 'bad\n', name: 'Bad' }], 'browser').length, 1)
})

test('local refs are canonical hostless file URLs, never commands, network locations or traversal', () => {
    assert.equal(localReference('file', 'file:///home/demo/a b.txt').ref, 'file:///home/demo/a%20b.txt')
    assert.equal(localReference('file', 'file:///C:/Users/Demo/report.txt').ref, 'file:///C:/Users/Demo/report.txt')
    assert.equal(localReference('folder', 'file:///home/demo/docs/').ref, 'file:///home/demo/docs')
    assert.equal(localReference('folder', 'file:///').label, '/')
    for (const url of ['https://example.test/a', 'file://host/path', 'file:////server/share', 'file:///a/../b',
        'file:///a/%2e%2e/b', 'file:///a/%2Fb', 'file:///a/%00b', 'file:///a?query=1', 'file:///a#fragment',
        'file:///a/%5Cfoo', 'file:///C:/demo/run.exe%20', 'file:///C:/demo/run.exe:stream', 'file:///tmp/run.sh', 'file:///tmp/run.desktop', 'file:///tmp/run.exe'])
        assert.equal(localReference('file', url), null, url)
    assert.equal(localReference('folder', 'file:///Applications/App.app'), null)
    assert.equal(localReference('command', 'file:///home/demo/file'), null)
    let state = addLocal(fresh(), 'g1', 'file', 'file:///home/demo/a b.txt')
    assert.equal(addLocal(state, 'g1', 'file', 'file:///home/demo/a%20b.txt'), null)
    state = removeItem(state, 'g1', 'file', 'file:///home/demo/a%20b.txt')
    assert.equal(state.groups[0].items.length, 0)
})

test('per-group, total and serialized size limits refuse excess without partial mutation', () => {
    let state = fresh()
    for (let n = 0; n < 24; n++) state = addLocal(state, 'g1', 'file', 'file:///fixtures/' + n + '.txt')
    assert.equal(addLocal(state, 'g1', 'file', 'file:///fixtures/extra.txt'), null)
    for (let g = 2; g <= 6; g++) state = createGroup(state, 'G' + g)
    for (let g = 2; g <= 5; g++)
        for (let n = 0; n < 24; n++) state = addLocal(state, 'g' + g, 'file', 'file:///fixtures/' + n + '.txt')
    assert.equal(state.groups.slice(0, 5).reduce((sum, group) => sum + group.items.length, 0), 120)
    assert.equal(addLocal(state, 'g6', 'file', 'file:///fixtures/extra.txt'), null)
    const fullMove=applyMove(state,previewMove(state,'g1','g6','file','file:///fixtures/0.txt'))
    assert.equal(fullMove.groups.reduce((sum,group)=>sum+group.items.length,0),120)
    assert.equal(fullMove.groups[0].items.length,23)
    assert.equal(fullMove.groups[5].items.length,1)
    assert.equal(state.groups[5].items.length,0)
    const malicious = plain(state)
    malicious.groups[0].items[0].ref = 'https://example.test/private'
    assert.equal(encode(malicious), null)
    let long = fresh()
    for (let g = 2; g <= 5; g++) long = createGroup(long, 'Long ' + g)
    let refused = false
    for (let g = 1; g <= 5 && !refused; g++) {
        for (let n = 0; n < 24; n++) {
            const next = addLocal(long, 'g' + g, 'file', 'file:///fixtures/' + n + '-' + 'x'.repeat(1900) + '.txt')
            if (!next) { refused = true; break }
            long = next
        }
    }
    assert.equal(refused, true)
    assert.ok(encode(long).length <= 131072)
    assert.equal(long.groups.reduce((sum, group) => sum + group.items.length, 0) < 120, true)
})

test("automatic reference batch only accepts explicit folder extension and deduplicates existing references", () => {
    const state = addLocal(fresh(),"g1","file","file:///fixture/watch/existing.pdf")
    const rows = [
        {id:"1",ref:"file:///fixture/watch/new.pdf"},
        {id:"2",ref:"file:///fixture/watch/existing.pdf"},
        {id:"3",ref:"file:///fixture/watch/sub/deep.pdf"},
        {id:"4",ref:"file:///fixture/other.pdf"},
        {id:"5",ref:"file:///fixture/watch/new.png"},
        {id:"6",ref:"file:///fixture/watch/new.pdf"},
        {id:"7",ref:"file:///fixture/watch/evil.sh"}
    ]
    const plan = autoFileBatch(state,"g1","file:///fixture/watch",["pdf"],rows)
    assert.deepEqual(plain(plan.accepted), ["1","2","6"])
    assert.deepEqual(plain(plan.added.map(item=>item.label)), ["new.pdf"])
    assert.equal(plan.state.groups[0].items.length,2)
    assert.equal(state.groups[0].items.length,1)
    assert.equal(autoFileBatch(state,"g2","file:///fixture/watch",["pdf"],rows),null)
    assert.equal(autoFileBatch(state,"g1","file:///fixture/watch",["pdf"],new Array(33).fill(rows[0])),null)
    const crowded = Array.from({length:24},(_,i)=>({id:String(i),ref:"file:///fixture/watch/file"+i+".pdf"}))
    const limited = autoFileBatch(state,"g1","file:///fixture/watch",["pdf"],crowded)
    assert.equal(limited.capacity,true)
    assert.equal(limited.state.groups[0].items.length,24)
})

test('moving one exact reference is atomic, bounded, immutable and stale-safe', () => {
    let state=createGroup(fresh(),'Archive')
    state=createGroup(state,'Other')
    state=addLocal(state,'g1','file','file:///fixtures/report.txt')
    state=addLocal(state,'g1','folder','file:///fixtures/docs')
    state=addApp(state,'g1','browser.desktop',catalog)
    state=addLocal(state,'g3','file','file:///fixtures/report.txt')
    const original=encode(state)
    const candidates=moveTargets(state,'g1','file','file:///fixtures/report.txt')
    assert.deepEqual(plain(candidates.map(row=>row.id)),['g2'])
    assert.equal(previewMove(state,'g1','g3','file','file:///fixtures/report.txt'),null)
    assert.equal(previewMove(state,'g1','g1','file','file:///fixtures/report.txt'),null)
    assert.equal(previewMove(state,'g1','g2','folder','file:///fixtures/report.txt'),null)
    assert.equal(previewMove(state,'g1','g2','file','file:///fixtures/missing.txt'),null)
    const plan=previewMove(state,'g1','g2','file','file:///fixtures/report.txt')
    assert.equal(encode(state),original,'preview does not mutate')
    const moved=applyMove(state,plan)
    assert.equal(encode(state),original)
    assert.deepEqual(plain(moved.groups[0].items.map(row=>row.kind)),['folder','app'])
    assert.deepEqual(plain(moved.groups[1].items),plain([state.groups[0].items[0]]))
    assert.deepEqual(plain(moved.groups[2]),plain(state.groups[2]))
    assert.equal(moved.nextId,state.nextId)
    assert.equal(applyMove(moved,plan),null)
    assert.equal(applyMove(renameGroup(state,'g3','Changed'),plan),null)
    assert.equal(applyMove(state,{...plan,target:'g3'}),null)
    const appPlan=previewMove(moved,'g1','g2','app','browser.desktop')
    assert.equal(applyMove(moved,appPlan).groups[1].items[1].ref,'browser.desktop')
    let full=state
    for(let i=0;i<24;i++) full=addLocal(full,'g2','file','file:///fixtures/full'+i+'.txt')
    assert.equal(moveTargets(full,'g1','file','file:///fixtures/report.txt').length,0)
    assert.equal(previewMove(full,'g1','g2','file','file:///fixtures/report.txt'),null)
})
