const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const source = fs.readFileSync(path.resolve(__dirname, '../ui/PreferenceData.js'), 'utf8').replace('.pragma library', '')
const { readOverrides } = Function(source + '\nreturn {readOverrides};')()
const defaults = { theme: 'klasik', pace: 100, dockPlace: 'centre', dockGap: 2, accent: '', family: '', dockTop: false, dockReadingSide: 'right', dockGroupOrder: '' }
const bounds = { pace: [25,250], dockGap:[0,16] }

test('settings use known own keys, keep a recognized legacy design and discard prototype keys', () => {
    const raw = '{"__proto__":{"dockTop":true},"constructor":"fake","dockTop":true,"extra":"unknown","design":"tayf","theme":"community.ice"}'
    const got = readOverrides(raw, defaults, bounds)
    assert.deepEqual(got, {dockTop:true, design:'tayf', theme:'community.ice'})
    assert.equal(Object.getPrototypeOf(got), Object.prototype)
    assert.equal(Object.hasOwn(got,'constructor'), false)
})

test('damaged scalars are ignored or clamped without losing valid preferences', () => {
    assert.deepEqual(readOverrides(JSON.stringify({pace:999, dockGap:-2, dockPlace:'invalid', accent:'#112233', family:'Name', dockTop:'true', dockReadingSide:'left'}), defaults, bounds),
        {pace:250,dockGap:0,accent:'#112233',family:'Name',dockReadingSide:'left'})
    assert.deepEqual(readOverrides('{"pace":1e999,"accent":"red","theme":"../../invalid","design":"unsupported"}',defaults,bounds),{})
})

test('large and malformed settings fail closed; a large value does not poison the rest', () => {
    assert.deepEqual(readOverrides('x'.repeat(131073), defaults, bounds),{})
    assert.deepEqual(readOverrides('[1,2]', defaults,bounds),{})
    assert.deepEqual(readOverrides(JSON.stringify({family:'x'.repeat(8193),dockTop:true}),defaults,bounds),{dockTop:true})
    assert.deepEqual(readOverrides(JSON.stringify({family:'bad\nvalue'}),defaults,bounds),{})
})

test("dock group override must contain all four known groups exactly once", () => {
    assert.deepEqual(readOverrides('{"dockGroupOrder":"clock,apps,tray,status"}',defaults,bounds),{dockGroupOrder:"clock,apps,tray,status"})
    for(const order of ["apps,apps,tray,clock","status,clock","apps,status,unknown,clock", "apps,status,tray,clock,"]) {
        assert.deepEqual(readOverrides(JSON.stringify({dockGroupOrder:order,dockReadingSide:"left"}),defaults,bounds),{dockReadingSide:"left"})
    }
})
