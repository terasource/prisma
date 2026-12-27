const {readFileSync} = require('node:fs')
const {resolve: path} = require('node:path')
const {test} = require('node:test')
const assert = require('node:assert/strict')
const load = (filename, fields) => new Function(readFileSync(path(__dirname, '../ui', filename), 'utf8').replace('.pragma library', '') + `\nreturn {${fields}}`)()
const {resolve, vocabulary, stable, matches, allowed} = load('AppearanceIntent.js', 'resolve,vocabulary,stable,matches,allowed')
const {list} = load('Themes.js', 'list')

test('whole TR/EN phrases map to four distinct existing built-in themes', () => {
    const pairs = [[' DAHA SICAK YAP! ', 'aksam'], ['make it feel warmer', 'aksam'],
        ['daha karanlık yap', 'tayf'], ['make it darker', 'tayf'], ['daha sakin yap', 'sade'],
        ['make it feel calmer', 'sade'], ['daha aydınlık yap', 'inci'], ['make it brighter', 'inci']]
    for (const [phrase, id] of pairs) assert.equal(resolve(phrase).id, id)
    assert.equal(new Set(vocabulary.map(x => x.id)).size, 4)
    for (const entry of vocabulary) assert.ok(list.some(theme => theme.id === entry.id))
})
test('unknown, compound, shell-like and oversized text never becomes an appearance intent', () => {
    for (const phrase of ['', null, 'make it', 'make it warmer and delete files', 'warmer; echo hi',
        'warmer\n', 'please make it warmer', 'rm -rf /', 'a'.repeat(81), 'make it feel warmer colder'])
        assert.equal(resolve(phrase), null)
})
test('review and undo are allowed only against their unchanged snapshots', () => {
    const current = {look: {base: 'klasik', values: {glowStrength: 0, shadowStrength: 30}, icons: {tab: 'line'}}, themeIcons: true}
    const plan = {applied: false, signature: stable(current)}
    const reordered = {themeIcons: true, look: {icons: {tab: 'line'}, values: {shadowStrength: 30, glowStrength: 0}, base: 'klasik'}}
    assert.ok(matches(plan.signature, reordered))
    assert.ok(allowed(plan, current, false, false, false))
    assert.ok(!allowed(plan, current, true, false, false))
    assert.ok(!allowed(plan, current, false, true, false))
    assert.ok(!allowed(plan, current, false, false, true))
    const changed = {...current, themeIcons: false}
    assert.ok(!allowed(plan, changed, false, false, false))
    const previewed = {applied: true, signature: stable(changed)}
    assert.ok(allowed(previewed, changed, false, false, true))
    assert.ok(!allowed(previewed, current, false, false, true))
    assert.ok(!allowed(null, current, false, false, false))
})
