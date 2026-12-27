const { readFileSync, existsSync } = require('node:fs')
const { join } = require('node:path')
const { test } = require('node:test')
const assert = require('node:assert/strict')
const vm = require('node:vm')
function model() {
    const path = join(__dirname,'../ui/ShortcutReport.js')
    assert.ok(existsSync(path),'shortcut report model exists')
    const context=vm.createContext({})
    vm.runInContext(readFileSync(path,'utf8').replace(/^\.pragma library\n/,''),context)
    return context
}
function plain(value) { return JSON.parse(JSON.stringify(value)) }

test('only exact full PortableText sequences from different registered actions are duplicates',()=>{
    const { summarize }=model()
    const rows=[
        {id:'notes',sequences:['Ctrl+N','Meta+N','Ctrl+N']},
        {id:'record',sequences:['Ctrl+R','Meta+N']},
        {id:'snip',sequences:['Ctrl+N, Ctrl+S','meta+n']},
        {id:'game',sequences:['Ctrl+N, Ctrl+S']},
        {id:'pick-color',sequences:['Ctrl+Shift+C']},
        {id:'copy-text',sequences:['Shift+Ctrl+C']},
    ]
    const report=summarize(rows)
    assert.deepEqual(plain(report.notes),{state:'duplicate',sequences:['Ctrl+N','Meta+N'],duplicates:['Meta+N']})
    assert.deepEqual(plain(report.record.duplicates),['Meta+N'])
    assert.deepEqual(plain(report.snip.duplicates),['Ctrl+N, Ctrl+S'])
    assert.deepEqual(plain(report.game.duplicates),['Ctrl+N, Ctrl+S'])
    assert.equal(report['pick-color'].state,'assigned')
    assert.equal(report['copy-text'].state,'assigned')
})
test('missing, ambiguous or malformed reports cannot infer an assignment or a duplicate',()=>{
    const { summarize }=model()
    const report=summarize([
        {id:'notes',sequences:[]},
        {id:'record',keys:'Ctrl+N'},
        {id:'snip',sequences:['Ctrl+N','']},
        {id:'game',sequences:['Ctrl+N']},
        {id:'game',sequences:['Ctrl+N']},
        {id:'pick-color',sequences:['Ctrl+N']},
    ])
    assert.equal(report.notes.state,'unassigned')
    assert.equal(report.record,undefined)
    assert.equal(report.snip,undefined)
    assert.equal(report.game,undefined)
    assert.equal(report['pick-color'].state,'assigned')
    assert.deepEqual(plain(summarize(undefined)),{})
})
