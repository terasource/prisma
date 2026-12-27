const {readFileSync}=require('node:fs')
const {resolve}=require('node:path')
const {test}=require('node:test')
const assert=require('node:assert/strict')
const {prepare,matches}=new Function(
    readFileSync(resolve(__dirname,'../ui/TaskExport.js'),'utf8').replace('.pragma library','')+
    '\nreturn {prepare,matches}')()

const fixture={id:'task-a',title:'Fixture parent',completed:false,projectPath:'/fixture/private-project',created:1234,
    checklist:[{id:'a-1',title:'First step',completed:true},{id:'a-2',title:'Second step',completed:false}]}
test('exports only one selected task and its ordered checked states',()=>{
    const preview=prepare(fixture)
    assert.equal(preview.text,'- [ ] Fixture parent\n  - [x] First step\n  - [ ] Second step')
    assert.doesNotMatch(preview.text,/private-project|task-a|a-1|1234/)
    assert.equal(prepare({id:'empty',title:'Single task',completed:true}).text,'- [x] Single task')
    assert.equal(matches(preview,{...fixture,projectPath:'/fixture/other'}),true)
})
test('stale or malformed records never silently alter the reviewed text',()=>{
    const review=prepare(fixture)
    for(const changed of [
        {...fixture,id:'task-b'},{...fixture,title:'Changed'},{...fixture,completed:true},
        {...fixture,checklist:fixture.checklist.slice().reverse()},
        {...fixture,checklist:[{...fixture.checklist[0],id:'replacement'},fixture.checklist[1]]},
        {...fixture,checklist:[{...fixture.checklist[0],completed:false},fixture.checklist[1]]},
        null
    ]) assert.equal(matches(review,changed),false)
    for(const bad of [
        {...fixture,title:'a\nb'},{...fixture,title:'x\u202ey'},{...fixture,title:'a'.repeat(2049)},
        {...fixture,completed:'true'},{...fixture,checklistUnavailable:true},
        {...fixture,checklist:[...fixture.checklist,fixture.checklist[0]]},
        {...fixture,checklist:[{...fixture.checklist[0],title:'a'.repeat(161)}]},
        {...fixture,checklist:'not a list'},
        {...fixture,checklist:Array.from({length:25},(_,i)=>({id:String(i),title:'item',completed:false}))}
    ]) assert.equal(prepare(bad),null)
})
