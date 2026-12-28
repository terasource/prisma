const {readFileSync, readdirSync} = require('node:fs')
const {resolve} = require('node:path')
const assert = require('node:assert/strict')
const {test} = require('node:test')

// Holds ui/Themes.js and the pages to docs/SOZLESME.md.
const ui = resolve(__dirname, '../ui')
const source = readFileSync(resolve(ui, 'Themes.js'), 'utf8').replace('.pragma library', '')
const {list, owned, find, formerly} = new Function(source + '\nreturn { list, owned, find, formerly }')()
const contract = readFileSync(resolve(__dirname, '../docs/SOZLESME.md'), 'utf8')

const parse = colour => { const h = colour.slice(1); const [a, ...rgb] = h.length === 8 ? [h.slice(0, 2), h.slice(2, 4), h.slice(4, 6), h.slice(6)] : ['ff', h.slice(0, 2), h.slice(2, 4), h.slice(4)]
    return { a: parseInt(a, 16) / 255, rgb: rgb.map(part => parseInt(part, 16)) } }
const over = (top, below) => top.rgb.map((part, i) => part * top.a + below[i] * (1 - top.a))
const light = rgb => rgb.map(part => { const s = part / 255; return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4 }).reduce((sum, part, i) => sum + part * [0.2126, 0.7152, 0.0722][i], 0)
const contrast = (one, other) => { const [high, low] = [light(one), light(other)].sort((x, y) => y - x); return (high + 0.05) / (low + 0.05) }

test('every theme says everything', () => {
    assert.equal(new Set(list.map(theme => theme.id)).size, list.length)
    for (const theme of list) {
        assert.deepEqual(Object.keys(theme).sort(), Object.keys(list[0]).sort(), theme.id)
        for (const part of ['settings', 'glass', 'icons']) assert.deepEqual(Object.keys(theme[part]).sort(), Object.keys(list[0][part]).sort(), theme.id + ' ' + part)
        assert.ok(['solid', 'glass', 'pane', 'line', 'cut', 'neon'].includes(theme.cards), theme.id)
        assert.ok(['dot', 'fill', 'words'].includes(theme.tabs), theme.id)
        assert.ok(['warm', 'own'].includes(theme.start) && ['bold', 'light'].includes(theme.figures), theme.id)
        if (theme.tabs === 'fill') assert.ok(theme.bright, theme.id + ': a filled tab needs a bright colour')
        assert.ok(contract.includes('**' + theme.name + '**'), theme.id + ' is not in the contract')
    }
    assert.deepEqual(Object.keys(list[0].settings).sort(), ['dockOpacity', 'pace'], 'the shape of the bar is not a theme\'s business')
    assert.ok(owned.every(key => !key.startsWith('dock')))
})

test('text can be read in every theme', () => {
    for (const theme of list) {
        if (theme.cards === 'pane') continue // Its panes are in Look.qml and tested below.
        const ground = parse(theme.ground).rgb
        // Glass is judged over a white window, the worst that can lie behind it.
        const pale = light(ground) > 0.5
        const ink = pale ? [25, 24, 43] : [245, 245, 247]
        const base = theme.cards === 'glass' ? over({ a: 1 - theme.glass.glassTransparency / 100, rgb: ground }, pale ? [0, 0, 0] : [255, 255, 255]) : ground
        const card = over(parse(theme.card), base)
        const least = theme.cards === 'glass' ? 3 : 4
        assert.ok(contrast(ink, card) >= (theme.cards === 'glass' ? 4 : 7), `${theme.id}: text ${contrast(ink, card).toFixed(1)}`)
        for (const voice of ['quiet', 'soft']) assert.ok(contrast(parse(theme[voice]).rgb, card) >= least, `${theme.id}: ${voice} ${contrast(parse(theme[voice]).rgb, card).toFixed(1)}`)
        assert.ok(contrast(parse(theme.faint).rgb, card) >= 2.5, `${theme.id}: faint ${contrast(parse(theme.faint).rgb, card).toFixed(1)}`)
    }
    const panes = [...readFileSync(resolve(ui, 'Look.qml'), 'utf8').match(/panes: \(\{(.*?)\}\)/)[1].matchAll(/#[0-9a-f]{6}/g)].map(match => parse(match[0]).rgb)
    assert.equal(panes.length, 7)
    for (const pane of panes) assert.ok(contrast(parse(find('vitray').quiet).rgb, pane) >= 4)
})

test('themes differ in more than corners', () => {
    const traits = theme => [theme.ground, theme.cards + theme.card, theme.bright, theme.outer + '/' + theme.inner, JSON.stringify(theme.settings), theme.icons.tab, theme.tabs + theme.start + theme.figures, JSON.stringify(theme.glass)]
    for (const one of list) for (const other of list) {
        if (one === other) continue
        const differing = traits(one).filter((trait, i) => trait !== traits(other)[i]).length
        assert.ok(differing >= 5, `${one.id} and ${other.id} differ in ${differing} of 8 parts`)
    }
})

test('pages ask Look instead of deciding for themselves', () => {
    const broken = []
    for (const file of readdirSync(ui).filter(name => name.endsWith('.qml') && name !== 'Look.qml')) {
        readFileSync(resolve(ui, file), 'utf8').split('\n').forEach((line, at) => {
            if (/choices: \[/.test(line)) return // Grounds to choose from, not one that is used.
            if (/"#(8e8e93|a5a5aa|77777c|1c1c1e|2b2b2e|333336|3a3a3d)"/i.test(line)) broken.push(`${file}:${at + 1} grey of its own`)
            if (/Look\.theme\.id === "|theme: *"(vitray|tayf|kesme|buzlu|neon)"/.test(line)) broken.push(`${file}:${at + 1} asks for a theme by name`)
        })
    }
    assert.deepEqual(broken, [])
})

test('old settings lead to the theme they came from', () => {
    assert.equal(formerly(undefined, { cornerRoundness: 72, glassTransparency: 42, glowStrength: 45 }), 'buzlu')
    assert.equal(formerly('tayf', {}), 'tayf')
    assert.equal(formerly(undefined, { cornerRoundness: 100, glassTransparency: 7, glowStrength: 0 }), '')
    assert.equal(find('gone').id, 'klasik')
})

test('theme codes carry visual settings only and reject out-of-range data', () => {
    const read = new Function(source + '\nreturn fromCode')()
    const data = {base:'inci', preset:-1, values:{...find('inci').glass}, look:{pace:120,dockTop:true,wallpaperAccent:true}, command:'ignored'}
    const code = () => 'Prizma/1 ' + JSON.stringify(data)
    assert.deepEqual(read(code()).look, {pace:120})
    assert.equal(read(code()).command, undefined)
    data.values.rimColor = 99
    assert.equal(read(code()), null)
    assert.equal(read('Prizma/1 {'), null)
    assert.equal(read('Prizma/2 {}'), null)
})


test('wallpaper accents retain a readable foreground in light and dark themes', () => {
    const {adaptiveAccent, accentForeground} = new Function(source + '\nreturn {adaptiveAccent, accentForeground}')()
    const backgrounds = [['#161618', '#323336', false], ['#f2f1fb', '#dedcf3', true]]
    for (const [ground, card, pale] of backgrounds) {
        for (const seed of ['#252525', '#eeeeee', '#ff0000', '#00ff00', '#0000ff', '#dfa785', '#000000', '#ffffff']) {
            const tone = adaptiveAccent(seed, ground, card, pale)
            assert.match(tone, /^#[0-9a-f]{6}$/)
            assert.ok(contrast(parse(tone).rgb, parse(ground).rgb) >= 3, `ground ${seed} ${tone}`)
            assert.ok(contrast(parse(tone).rgb, parse(card).rgb) >= 3, `card ${seed} ${tone}`)
            assert.ok(contrast(parse(tone).rgb, parse(accentForeground(tone)).rgb) >= 4.5)
        }
    }
    assert.equal(adaptiveAccent('unavailable', '#000000', '#111111', false), '')
    assert.equal(adaptiveAccent('#ffcf70', '#101215', '#22262b', false), '#ffcf70')
    assert.equal(adaptiveAccent('#225577', '#f2f1fb', '#dedcf3', true), '#225577')
    for (const seed of ['#777777','#ffff00','#0055aa','#ff0000','#292929'])
        assert.ok(contrast(parse(seed).rgb, parse(accentForeground(seed)).rgb) >= 4.5)
})

test('local saved themes preserve old partial glass settings but ignore malformed values', () => {
    const read = new Function(source + '\nreturn storedOwnThemes')()
    const rows = read(JSON.stringify([
        {name:' Old ', preset:1, values:{cornerRoundness:45, glowStrength:1000, unknown:44}, look:{design:'tayf', pace:75, ground:'not-a-color', dockGap:999}, icons:{tab:'line'}},
        {name:'Bad', preset:99, values:{}},
        {name:'Array', preset:1, values:[]},
        {name:'Missing community', base:'community.own', preset:-1, values:{widgetSpacing:8}}
    ]))
    assert.deepEqual(rows, [{name:'Old', base:'tayf', preset:1, values:{cornerRoundness:45}, look:{pace:75}, icons:{tab:'line'}},
        {name:'Missing community', base:'community.own', preset:-1, values:{widgetSpacing:8}, look:{}, icons:{}}])
})

test('local theme reads are bounded and keep the newest unique named entries', () => {
    const read = new Function(source + '\nreturn storedOwnThemes')()
    assert.deepEqual(read('x'.repeat(131073)), [])
    assert.deepEqual(read('{}'), [])
    const rows = Array.from({length:15}, (_,i) => ({name:'Theme '+i, preset:-1, values:{widgetSpacing:8}}))
    rows.push({name:'Theme 14', preset:1, values:{widgetSpacing:9}})
    const actual = read(JSON.stringify(rows))
    assert.equal(actual.length, 12)
    assert.equal(actual[0].name,'Theme 3')
    assert.equal(actual.at(-1).preset,1)
})

test('three additional coherent presets cover high contrast, aurora glass and warm paper', () => {
    const mono = list.find(theme=>theme.id==='monokrom'), aurora = list.find(theme=>theme.id==='aurora'), paper = list.find(theme=>theme.id==='paper')
    assert.ok(mono && aurora && paper)
    assert.equal(mono.cards,'line')
    assert.equal(mono.glass.glowStrength,0)
    assert.equal(aurora.cards,'glass')
    assert.equal(aurora.levels,'ring')
    assert.ok(aurora.glass.glowStrength <= 20)
    assert.equal(paper.cards,'solid')
    assert.ok(light(parse(paper.ground).rgb) > .75)
    assert.equal(paper.glass.blurBehind,0)
})

test('Piksel is an explicit, matte retro-inspired theme with no ambient effect burden', () => {
    const pixel = find('piksel')
    assert.equal(pixel.id, 'piksel')
    assert.equal(pixel.cards, 'solid')
    assert.equal(pixel.tabs, 'fill')
    assert.ok(pixel.outer > 0 && pixel.outer <= 4 && pixel.inner <= 2)
    for (const key of ['glassTransparency', 'shadowStrength', 'glowStrength', 'blurBehind'])
        assert.equal(pixel.glass[key], 0, key)
    const language = readFileSync(resolve(ui, 'Language.js'), 'utf8')
    assert.ok(language.includes('"Piksel": "Pixel"'))
    assert.ok(language.includes('"' + pixel.about + '":'))
})

test('Piksel round-trips only by explicit selection and does not become the default', () => {
    const {fromCode, storedOwnThemes} = new Function(source + '\nreturn {fromCode, storedOwnThemes}')()
    const pixel = find('piksel')
    const code = 'Prizma/1 ' + JSON.stringify({
        base:'piksel', preset:-1, values:pixel.glass,
        look:{pace:pixel.settings.pace, dockGap:16, family:'Forced font'}
    })
    const restored = fromCode(code)
    assert.ok(restored)
    assert.equal(restored.base, 'piksel')
    assert.deepEqual(restored.look, {pace:pixel.settings.pace})
    assert.deepEqual(storedOwnThemes(JSON.stringify([{name:'Retro', ...restored}]))[0].look, restored.look)
    assert.equal(list[0].id, 'klasik')
    assert.equal(find('').id, 'klasik')
    assert.equal(find('unknown').id, 'klasik')
    assert.notEqual(formerly(undefined, pixel.glass), 'piksel')
    assert.match(readFileSync(resolve(ui, 'Look.qml'), 'utf8'), /theme:\s*"klasik"/)
})

test('Liquid Glass is opt-in, bounded and uses the existing visual-only theme serialization', () => {
    const {isLiquid, fromCode} = new Function(source + '\nreturn {isLiquid, fromCode}')()
    const liquid = find('liquid')
    assert.ok(isLiquid(liquid))
    assert.equal(isLiquid(find('buzlu')), false)
    assert.equal(liquid.cards, 'glass')
    assert.equal(liquid.glass.blurBehind, 1)
    assert.equal(liquid.glass.glowStrength, 0)
    assert.ok(liquid.glass.glassTransparency <= 24)
    assert.equal(list[0].id, 'klasik')
    const decoded = fromCode('Prizma/1 ' + JSON.stringify({
        base:'liquid', preset:liquid.preset, values:liquid.glass,
        look:{pace:liquid.settings.pace,dockTop:true,layoutProfile:'forbidden'}
    }))
    assert.equal(decoded.base, 'liquid')
    assert.deepEqual(decoded.look, {pace:liquid.settings.pace})
})
