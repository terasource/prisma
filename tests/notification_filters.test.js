const {readFileSync} = require('node:fs')
const {resolve} = require('node:path')
const {test} = require('node:test')
const assert = require('node:assert/strict')
const {matching}=new Function(readFileSync(resolve(__dirname,'../ui/NotificationFilters.js'),'utf8').replace('.pragma library','')+'\nreturn {matching}')()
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
