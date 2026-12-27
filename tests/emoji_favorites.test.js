const assert = require('node:assert/strict')
const {readFileSync} = require('node:fs')
const {resolve} = require('node:path')
const {test} = require('node:test')
const {decode, catalogEntry, entries, toggle, recentEntries, maximumFavorites} =
    new Function(readFileSync(resolve(__dirname,'../ui/EmojiFavorites.js'),'utf8')
        .replace('.pragma library','')+'\nreturn {decode,catalogEntry,entries,toggle,recentEntries,maximumFavorites}')()
const known = ['😀','❤️','👨‍👩‍👧','→','¯\\_(ツ)_/¯', ...Array.from({length:40}, (_,i)=>String.fromCodePoint(0x1f600+i+30))]
const lookup = text => known.includes(text) ? {text,name:'catalog '+text} : {}
test('exact known emoji and existing signs only, including ZWJ and variation selectors',()=>{
    for (const text of known.slice(0,5)) assert.equal(catalogEntry(text,lookup).text,text)
    for (const text of ['arbitrary user text','',null,'😀\n','😀😀','\u202e😀','x'.repeat(65)])
        assert.equal(catalogEntry(text,lookup),null)
    assert.equal(catalogEntry('😀',()=>({text:'❤️',name:'different'})),null)
})
test('bounded strict stored shape and no duplicates; malformed preferences are inactive',()=>{
    assert.deepEqual(decode('[]'),[])
    assert.deepEqual(decode(JSON.stringify(known.slice(0,5))),known.slice(0,5))
    for (const raw of ['',null,'{}','[1]','["😀","😀"]','[""]',JSON.stringify(known.slice(0,maximumFavorites+1)),' '.repeat(4097)])
        assert.equal(decode(raw),null)
    assert.equal(entries('bad',lookup),null)
    assert.equal(toggle('bad','😀',lookup),null)
})
test('unknown retired or imported values are never displayed, inserted or retained on an explicit mutation',()=>{
    const raw=JSON.stringify(['custom text','😀','→'])
    assert.deepEqual(entries(raw,lookup).map(row=>row.text),['😀','→'])
    assert.equal(toggle(raw,'custom text',lookup),null)
    assert.equal(toggle(raw,'❤️',lookup),JSON.stringify(['😀','→','❤️']))
})
test('explicit ordered toggles are stable; capacity never evicts a pinned item',()=>{
    let raw='[]'
    raw=toggle(raw,'😀',lookup)
    raw=toggle(raw,'→',lookup)
    assert.deepEqual(decode(raw),['😀','→'])
    raw=toggle(raw,'😀',lookup)
    assert.deepEqual(decode(raw),['→'])
    const full=JSON.stringify(known.slice(0,maximumFavorites))
    assert.equal(toggle(full,known[maximumFavorites],lookup),null)
    assert.equal(decode(toggle(full,known[0],lookup)).length,maximumFavorites-1)
})

test('recent model preserves order, caps and deduplicates valid symbols without trusting imported text',()=>{
    assert.deepEqual(recentEntries(['😀','custom text','→','😀'],lookup),
        [{text:'😀',name:'😀'},{text:'→',name:'→'}])
    assert.equal(recentEntries(known,lookup).length,27)
    assert.deepEqual(recentEntries({length:-1},lookup),[])
})
