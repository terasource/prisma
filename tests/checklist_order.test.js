const { readFileSync, existsSync } = require('node:fs')
const { join } = require('node:path')
const { test } = require('node:test')
const assert = require('node:assert/strict')
const vm = require('node:vm')
function model() {
    const path = join(__dirname,'../ui/ChecklistOrder.js')
    assert.ok(existsSync(path),'checklist order model exists')
    const context = vm.createContext({})
    vm.runInContext(readFileSync(path,'utf8').replace(/^\.pragma library\n/,''),context)
    return context
}
const plain = x => JSON.parse(JSON.stringify(x))
test('explicit adjacent move plans snapshot exact IDs and preserve source records', () => {
    const { plan,matches } = model()
    const records=Object.freeze([{id:'a',title:'A',completed:true},{id:'b',title:'B',completed:false},{id:'c',title:'C',completed:true}].map(Object.freeze))
    const up=plan(records,'b',-1,24), down=plan(records,'b',1,24)
    assert.deepEqual(plain(up),{id:'b',direction:-1,before:['a','b','c'],after:['b','a','c'],index:0})
    assert.deepEqual(plain(down),{id:'b',direction:1,before:['a','b','c'],after:['a','c','b'],index:2})
    assert.equal(matches(records,up.before,24),true)
    assert.equal(matches([records[1],records[0],records[2]],up.before,24),false)
    assert.equal(matches([records[1],records[0],records[2]],up.after,24),true)
    assert.equal(matches([{...records[0],completed:false},records[1],records[2]],up.before,24),true,'completion is not order')
    assert.equal(matches(records.slice(0,2),up.before,24),false)
    assert.deepEqual(records.map(x=>x.id),['a','b','c'])
    assert.equal(records[0].completed,true)
})
test('invalid, oversized, ambiguous, and boundary requests have no plan', () => {
    const { plan,snapshot,matches } = model()
    const records=[{id:'a'},{id:'b'},{id:'c'}]
    for (const [id,delta] of [['a',-1],['c',1],['missing',1],['b',0],['b',2],['b','1'],[null,-1]])
        assert.equal(plan(records,id,delta,24),null)
    for (const items of [null,{},[{id:'a'},{id:'a'}],[{id:'a'},{id:42}],[null], [{id:'x/y'}], [{id:'a'.repeat(65)}],Array.from({length:25},(_,i)=>({id:'a'+i}))]) {
        assert.equal(snapshot(items,24),null)
        assert.equal(plan(items,'a',1,24),null)
    }
    assert.equal(snapshot(records,2),null)
    assert.equal(snapshot(records,25),null)
    assert.equal(matches(records,['a','b','b'],24),false)
    assert.equal(matches(records,'a,b,c',24),false)
    assert.equal(matches(null,[],24),false)
})
