const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const root = path.resolve(__dirname, '../integration/wallpaper/contents/ui')
const source = fs.readFileSync(path.join(root, 'AmbientTime.js'), 'utf8').replace('.pragma library', '')
const { phaseAt, delayUntilUpdate, shouldTick } = Function(source + '\nreturn {phaseAt,delayUntilUpdate,shouldTick};')()
const date = (hour, minute = 0, second = 0) => new Date(2027, 0, 15, hour, minute, second)

test('ambient is disabled or stopped when paused or hidden', () => {
    for (const [enabled, playing, visible] of [[false,true,true], [true,false,true], [true,true,false]])
        assert.equal(shouldTick(enabled, playing, visible), false)
    assert.equal(shouldTick(true, true, true), true)
})

test('local coarse phases are deterministic and the overlay remains subtle', () => {
    for (const [hour, phase] of [[0,'night'], [4,'night'], [5,'dawn'], [7,'dawn'], [8,'day'], [16,'day'], [17,'dusk'], [19,'dusk'], [20,'night'], [23,'night']]) {
        const style = phaseAt(date(hour))
        assert.equal(style.phase, phase)
        assert.match(style.color, /^#[0-9a-f]{6}$/i)
        assert.ok(style.opacity >= 0 && style.opacity <= 0.22)
    }
    assert.equal(phaseAt(new Date(NaN)).opacity, 0)
})

test('one-shot scheduling uses at least a minute and never polls faster', () => {
    assert.equal(delayUntilUpdate(date(4, 58)), 120000)
    assert.equal(delayUntilUpdate(date(4, 59, 59)), 60000)
    assert.equal(delayUntilUpdate(date(5)), 3600000)
    assert.equal(delayUntilUpdate(date(16, 45)), 900000)
    assert.equal(delayUntilUpdate(date(23)), 3600000)
    assert.equal(delayUntilUpdate(new Date(NaN)), 3600000)
})

test('the preference updates only existing Prizma wallpapers, and old wallpaper restoration remains intact', () => {
    const backend = fs.readFileSync(path.resolve(__dirname, '../src/live_wallpaper.cpp'), 'utf8')
    function script(name) {
        const start = backend.indexOf('QString LiveWallpaper::' + name + '(')
        assert.ok(start >= 0)
        return backend.slice(start).match(/R"JS\(([\s\S]*?)\)JS"/)[1]
    }
    const desktop = (id, wallpaperPlugin, config) => ({
        id, wallpaperPlugin, config,
        writeConfig(key, value) { this.config[key] = value }
    })
    const old = desktop(1, 'org.kde.image', {Image: 'fixture://untouched'})
    const moving = desktop(2, 'app.prizma.live', {Scene: 'video', Video: 'fixture://video', Playing: false})
    const rows = [old, moving]
    const desktops = () => rows
    Function('desktops', script('ambientScript').replace('%1', 'true'))(desktops)
    assert.deepEqual(old.config, {Image: 'fixture://untouched'})
    assert.deepEqual(moving.config, {Scene: 'video', Video: 'fixture://video', Playing: false, AmbientTint: true})
    assert.equal(old.wallpaperPlugin, 'org.kde.image')
    Function('desktops', script('effectScript').replace('%1', '"rain"').replace('%2', '"0"'))(desktops)
    assert.deepEqual(old.config, {Image: 'fixture://untouched'})
    assert.equal(moving.config.AmbientEffect, 'rain')
    assert.equal(moving.config.Playing, false)

    let saved
    Function('desktops', 'print', script('applyScript').replace('%1', '"waves"').replace('%2', '""').replace('%3', 'false').replace('%4', '"off"').replace('%5', '"0"'))(
        desktops, value => { saved = JSON.parse(value) })
    assert.deepEqual(saved, {'1': 'org.kde.image'})
    assert.equal(old.config.AmbientTint, false)
    assert.equal(moving.config.AmbientTint, false)
    assert.equal(moving.config.AmbientEffect, 'off')
    Function('desktops', script('removeScript').replace('%1', JSON.stringify(saved)))(desktops)
    assert.equal(old.wallpaperPlugin, 'org.kde.image')
    assert.equal(old.config.Image, 'fixture://untouched')
})
