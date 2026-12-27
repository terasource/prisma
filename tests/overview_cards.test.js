const { readFileSync, existsSync } = require('node:fs')
const { join } = require('node:path')
const { test } = require('node:test')
const assert = require('node:assert/strict')
const vm = require('node:vm')
function model() {
    const path = join(__dirname,'../ui/OverviewCards.js')
    assert.ok(existsSync(path),'overview card preference model exists')
    const context=vm.createContext({})
    vm.runInContext(readFileSync(path,'utf8').replace(/^\.pragma library\n/,''),context)
    return context
}
const plain=value=>JSON.parse(JSON.stringify(value))
test('only the four optional built-in cards can be hidden; malformed values never hide anything',()=>{
    const { parse, shown, setShown }=model()
    assert.deepEqual(plain(shown(parse('[]'))),['date','focus','weather','load'])
    for (const invalid of ['{','null','["bell"]','["approval"]','["date","date"]','["date",2]','["settings"]']) {
        assert.equal(parse(invalid),null)
        assert.deepEqual(plain(shown(parse(invalid))),['date','focus','weather','load'])
        assert.equal(setShown(invalid,'weather',false),null)
    }
    assert.equal(setShown('[]','bell',false),null)
    assert.equal(setShown('[]','date',false),'["date"]')
    assert.equal(setShown('["date"]','load',false),'["date","load"]')
    assert.equal(setShown('["date","load"]','date',true),'["load"]')
})
test('all possible visibility combinations preserve stable order and fill the last row',()=>{
    const { parse, shown, slot }=model()
    const all=['date','focus','weather','load']
    for (let mask=0;mask<16;mask++) {
        const hidden=all.filter((_,i)=>mask&(1<<i))
        const ids=shown(parse(JSON.stringify(hidden)))
        const expected=all.filter(id=>!hidden.includes(id))
        assert.deepEqual(plain(ids),expected)
        for (const id of hidden) assert.equal(slot(ids,id),null)
        const rows=[]
        for (const [i,id] of expected.entries()) {
            const placement=slot(ids,id)
            assert.equal(placement.row,Math.floor(i/2))
            assert.equal(placement.column,i%2)
            rows[placement.row]=(rows[placement.row]??0)+placement.span
        }
        assert.ok(rows.every(width=>width===2))
    }
})
