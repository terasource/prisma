const { readFileSync, existsSync } = require('node:fs')
const { join } = require('node:path')
const { test } = require('node:test')
const assert = require('node:assert/strict')
const vm = require('node:vm')
function model() {
    const path = join(__dirname,'../ui/TaskTitles.js')
    assert.ok(existsSync(path),'task-title model exists')
    const context=vm.createContext({})
    vm.runInContext(readFileSync(path,'utf8').replace(/^\.pragma library\n/,''),context)
    return context
}
test('rename draft validates exact single-line bounds without truncation',()=>{
    const { normalize, expectedTitle }=model()
    assert.equal(normalize('  New title  ',''),'New title')
    assert.equal(normalize('x'.repeat(2048),''),'x'.repeat(2048))
    assert.equal(normalize('x'.repeat(2049),''),null)
    assert.equal(normalize('x'.repeat(160),'step-a'),'x'.repeat(160))
    assert.equal(normalize('x'.repeat(161),'step-a'),null)
    assert.equal(normalize('New','../step'),null)
    for (const value of [null,42,'','   ','A\nB','A\rB','A\tB','A\u2028B','A\u2029B','A\u202eB','A\u2067B'])
        assert.equal(normalize(value,''),null,String(value))
    assert.equal(expectedTitle({title:'  Legacy title  '},''),'  Legacy title  ','old title is exact, not normalized')
    assert.equal(expectedTitle({title:'x'.repeat(2049)},''),null)
    assert.equal(expectedTitle({title:42},''),null)
})
test('exact task and step identity resolve only uniquely held current records',()=>{
    const { target }=model()
    const step={id:'a',title:'Step'}
    const task={id:'one',title:'Parent',checklist:[step]}
    const other={id:'two',title:'Other',checklist:[{id:'a',title:'Another step'}]}
    const rows=[task,other]
    assert.equal(target(rows,'one',''),task)
    assert.equal(target(rows,'one','a'),step)
    assert.equal(target(rows,'two','a'),other.checklist[0])
    assert.equal(target(rows,'missing','a'),null)
    assert.equal(target(rows,'one','missing'),null)
    assert.equal(target([task,task],'one',''),null)
    assert.equal(target([{...task,checklistUnavailable:true},other],'one','a'),null)
    assert.equal(target([{...task,checklist:[step,step]},other],'one','a'),null)
    assert.equal(target([{...task,checklist:'a'}],'one','a'),null)
    assert.equal(target([{...task,checklist:{length:25}}],'one','a'),null)
    assert.equal(target(rows,'../one',''),null)
})
