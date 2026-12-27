const { test } = require('node:test')
const assert = require('node:assert/strict')
const { readFileSync } = require('node:fs')
const { resolve } = require('node:path')
const load = (name, symbols) => new Function(readFileSync(resolve(__dirname, '../ui', name), 'utf8').replace('.pragma library', '') + '\nreturn {' + symbols + '}')()
const Themes = load('Themes.js', 'find')
const source = resolve(__dirname, '../ui/ThemePacks.js')
const Packs = () => new Function(readFileSync(source, 'utf8').replace('.pragma library', '') + '\nreturn {parse, installed, encode, draft}')()
const fixture = () => ({format:'prizma-theme',version:1,author:'Community',license:'MIT',theme:{...structuredClone(Themes.find('hale')),id:'community.sunset',name:'Sunset',about:'Warm amber on graphite'}})
const code = pack => 'Prizma/2 ' + JSON.stringify(pack)

test('a portable theme pack has an explicit namespace, author and complete visual tokens', () => {
    const {parse, encode} = Packs(); const pack = fixture()
    assert.deepEqual(parse(code(pack)), pack)
    assert.deepEqual(parse(encode(pack)), pack)
    assert.deepEqual(parse(JSON.stringify(pack)), pack)
    assert.equal(parse(code({...pack,version:2})), null)
    assert.equal(parse(code({...pack,theme:{...pack.theme,id:'hale'}})), null)
    assert.equal(parse(code({...pack,theme:{...pack.theme,settings:{...pack.theme.settings,dockTop:true}}})), null)
})

test('invalid or executable packs and unreadable colors are rejected, never partially applied', () => {
    const {parse} = Packs()
    for (const change of [theme => theme.script = 'file:///tmp/a', theme => theme.ground = 'url(https://example.com)',
        theme => theme.name = '<b>trick</b>', theme => theme.quiet = theme.card,
        theme => theme.glass.blurBehind = 7, theme => theme.settings.pace = 1, theme => delete theme.levels]) {
        const pack=fixture(); change(pack.theme); assert.equal(parse(code(pack)), null)
    }
    assert.equal(parse('Prizma/2 ' + 'x'.repeat(9000)), null)
    assert.equal(parse('Prizma/2 {'), null)
})

test('installed packs are bounded, deduplicated, revalidated and corrupt entries do not hide valid packs', () => {
    const {installed} = Packs(); const good = fixture(); const duplicate = fixture(); duplicate.theme.name = 'Different'
    assert.deepEqual(installed(JSON.stringify([good, {}, duplicate])), [good])
    assert.deepEqual(installed('{'), [])
    const list = Array.from({length:20}, (_, i) => { const p = fixture(); p.theme.id += i; return p })
    assert.equal(installed(JSON.stringify(list)).length, 12)
})

test('the contributed example is valid', () => {
    assert.equal(Packs().parse(readFileSync(resolve(__dirname, '../examples/themes/boreal.prizmatheme'), 'utf8')).theme.id, 'community.boreal')
})

test('current appearance can become a standalone data-only pack without copying unrelated preferences', () => {
    const {draft, parse, encode} = Packs(); const base = Themes.find('hale')
    const metadata = {slug:'goldnight',name:'Gold Night',about:'Gold and graphite',author:'Contributor',license:'MIT'}
    const visual = {ground:'#101215', bright:'#ffcf70', card:base.card, raised:base.raised, chip:base.chip, pressed:base.pressed, quiet:base.quiet, soft:base.soft, faint:base.faint, edge:base.edge, settings:{pace:110,dockOpacity:90}, glass:{...base.glass}, icons:{tab:'color'}, dockTop:true, path:'/private'}
    const pack = draft(base, metadata, visual)
    assert.equal(pack.theme.id,'community.goldnight')
    assert.equal(pack.theme.settings.pace,110)
    assert.equal(pack.theme.icons.tab,'color')
    assert.equal(pack.theme.dockTop,undefined)
    assert.deepEqual(parse(encode(pack)),pack)
    assert.equal(draft(base,{...metadata,license:''},visual),null)
    assert.equal(draft(base,metadata,{...visual,settings:{pace:110,dockOpacity:10}}),null)
})

test('theme JSON rejects duplicate member spellings at every nested depth', () => {
    const {parse, installed} = Packs()
    const pack = fixture(), raw = JSON.stringify(pack)
    const duplicates = [
        raw.replace('"version":1','"version":7,"version":1'),
        raw.replace('"author":"Community"','"author": {"script":"file:///tmp/bad"},"author":"Community"'),
        raw.replace('"id":"community.sunset"','"id":"../bad","id":"community.sunset"'),
        raw.replace('"dockOpacity":','"dockOpacity":1,"\\u0064ockOpacity":'),
        raw.replace('"cornerRoundness":','"cornerRoundness":-1,"cornerRoundness":')
    ]
    for (const duplicate of duplicates) {
        assert.equal(parse(duplicate), null, duplicate)
        assert.equal(parse('Prizma/2 ' + duplicate), null)
    }
    const good = fixture(); good.theme.id = 'community.other'
    // An ambiguous legacy record is ignored, but a valid sibling remains.
    assert.deepEqual(installed('[' + duplicates[0] + ',' + JSON.stringify(good) + ']'), [good])
    assert.deepEqual(installed('[' + JSON.stringify(good) + ',' + duplicates[1] + ']'), [good])
    const punctuation = fixture()
    punctuation.theme.about = 'A quote " and colon: plus { }, [ ]'
    assert.deepEqual(parse(JSON.stringify(punctuation)), punctuation)
    assert.deepEqual(installed(JSON.stringify([{},punctuation])), [punctuation])
})
