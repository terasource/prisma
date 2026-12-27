const { readFileSync } = require('node:fs')
const { join } = require('node:path')
const { test } = require('node:test')
const assert = require('node:assert/strict')
const vm = require('node:vm')
const context = vm.createContext({})
vm.runInContext(readFileSync(join(__dirname, '../ui/DesktopBoardLayout.js'), 'utf8').replace(/^\.pragma library\n/, ''), context)
const { parse, encode, canvasMetrics, cardGeometry, move, setSize, setCollapsed, resetGroup } = context
const plain = x => JSON.parse(JSON.stringify(x))
const ids = Array.from({length:12}, (_,i)=>'g'+(i+1))
const empty = () => parse('')
function within(card, metrics) {
    assert.ok(card.x >= 0 && card.y >= 0)
    assert.ok(card.x + card.width <= metrics.width + 0.01)
    assert.ok(card.y + card.height <= metrics.height + 0.01)
}
test('default responsive grid never overlaps and fits a bounded scrollable canvas', () => {
    for (const [w,h] of [[320,220],[720,420],[1024,600],[1920,1080]]) {
        const metrics = canvasMetrics(ids.length,w,h)
        const cards = ids.map(id=>cardGeometry(empty(),ids,id,metrics))
        cards.forEach(card=>within(card,metrics))
        for (let i=0;i<cards.length;i++) for (let j=i+1;j<cards.length;j++) {
            const a=cards[i],b=cards[j]
            assert.ok(a.x+a.width<=b.x || b.x+b.width<=a.x || a.y+a.height<=b.y || b.y+b.height<=a.y)
        }
    }
})
test('manual positions are normalized, bounded after resize, and preserve independent sizes/collapse', () => {
    const metrics=canvasMetrics(ids.length,800,540)
    let state=move(empty(),ids,'g1',metrics,999999,-400)
    assert.deepEqual(plain(state.entries[0]), {id:'g1',x:1,y:0,size:'regular',collapsed:false})
    state=setSize(state,ids,'g1','large')
    state=setCollapsed(state,ids,'g1',true)
    for (const [w,h] of [[360,200],[1320,800]]) {
        const changed=canvasMetrics(ids.length,w,h)
        const card=cardGeometry(state,ids,'g1',changed)
        within(card,changed)
        assert.equal(card.collapsed,true)
        assert.equal(card.x+card.width,changed.width-12)
        assert.equal(card.y,12)
    }
    assert.equal(cardGeometry(state,ids,'g2',metrics).size,'regular')
    assert.equal(cardGeometry(state,ids,'g2',metrics).collapsed,false)
    state=resetGroup(state,ids,'g1')
    assert.equal(state.entries.length,0)
})
test('keyboard/pointer moves can only target current group identifiers and prune obsolete entries', () => {
    const metrics=canvasMetrics(ids.length,800,540)
    assert.equal(move(empty(),ids,'missing',metrics,100,100),null)
    assert.equal(move(empty(),ids,'g1',metrics,NaN,20),null)
    let state=setSize(empty(),ids,'g1','compact')
    state=move(state,['g2','g3'],'g2',metrics,120,140)
    assert.equal(state.entries.length,1)
    assert.equal(state.entries[0].id,'g2')
    assert.equal(setSize(state,['g2'],'g2','unknown'),null)
    assert.equal(setCollapsed(state,['g2'],'g2','true'),null)
})
test('strict versioned layout does not store references or accept invalid values', () => {
    const state=setSize(empty(),ids,'g1','large')
    assert.deepEqual(plain(parse(encode(state))),plain(state))
    assert.equal(parse('{"version":2,"entries":[]}'),null)
    assert.equal(parse(' '.repeat(8193)),null)
    assert.equal(encode({...state, files:['file:///private']}),null)
    assert.equal(encode({version:1,entries:[{...state.entries[0],x:2,y:1}]}),null)
    assert.equal(encode({version:1,entries:[{...state.entries[0],x:null,y:1}]}),null)
    assert.equal(encode({version:1,entries:[{...state.entries[0],ref:'file:///private'}]}),null)
    assert.equal(encode({version:1,entries:[state.entries[0],state.entries[0]]}),null)
})
test('a narrow desktop canvas beside Today switches to one vertical column', () => {
    const metrics = canvasMetrics(2,410,520)
    assert.equal(metrics.width,410)
    assert.equal(metrics.columns,1)
    const first=cardGeometry(empty(),['g1','g2'],'g1',metrics)
    const second=cardGeometry(empty(),['g1','g2'],'g2',metrics)
    assert.ok(second.y >= first.y + first.height)
})
