const {readFileSync} = require('node:fs')
const {resolve} = require('node:path')
const assert = require('node:assert/strict')
const {test} = require('node:test')
const root = resolve(__dirname, '..')
const source = readFileSync(resolve(root, 'ui/LayoutProfiles.js'), 'utf8').replace('.pragma library', '')
const {profiles, fallback, value, valid, normalized, controls} = new Function(source + '\nreturn {profiles,fallback,value,valid,normalized,controls}')()

test('layout choices are bounded identifiers and invalid storage falls back, not a new preset', () => {
    assert.deepEqual(profiles.map(row => row.id), ['default', 'compact', 'workspace', 'smooth', 'refract', 'clone'])
    for (const id of [undefined, null, '', [], {}, '__proto__', '../compact', 'workspace ', 'x'.repeat(8000)]) {
        assert.equal(valid(id), false)
        assert.equal(normalized(id), fallback)
        assert.equal(value(id, 'dockGap'), undefined)
    }
    assert.deepEqual(profiles[0].defaults, {}, 'default preserves theme/legacy geometry')
    assert.equal(normalized('workspace'), 'workspace')
})

test('layout profiles only control structural defaults, not theme/material or per-display settings', () => {
    const ranges = {dockGap:[0,16],dockIcon:[22,36],dockBottom:[0,24],pageSize:[90,130]}
    const booleans = ['dockIslands','compactNavigation','homeDashboard']
    for (const row of profiles) {
        for (const [key, val] of Object.entries(row.defaults)) {
            assert.equal(controls(key), true)
            if (ranges[key]) assert.ok(Number.isInteger(val) && val >= ranges[key][0] && val <= ranges[key][1])
            else if (booleans.includes(key)) assert.equal(typeof val, 'boolean')
            else assert.ok((key === 'dockReadingSide' && val === 'right') || (key === 'dockPlace' && val === 'centre') || (key === 'controlsLevelStyle' && val === 'bars')
                || (key === 'dockGroupOrder' && [...new Set(val.split(','))].sort().join(',') === 'apps,clock,status,tray')
                || (key === 'dockReadingOrder' && val.split(',').length === 16 && new Set(val.split(',')).size === 16))
        }
    }
    for (const key of ['theme','accent','ground','pace','dockOpacity','dockTop','dockSize','dockOutputProfileStore','constructor','__proto__']) {
        assert.equal(controls(key), false, key)
        assert.equal(value('workspace', key), undefined)
    }
    assert.equal(value('compact','compactNavigation'),true)
    assert.equal(value('workspace','homeDashboard'),true)
    assert.equal(value('workspace','dockIslands'),false)
    assert.equal(value('smooth','dockIslands'),true)
    assert.equal(value('smooth','homeDashboard'),true)
    assert.equal(value('smooth','controlsLevelStyle'),'bars')
    assert.equal(value('refract','dockIslands'),true)
    assert.equal(value('refract','homeDashboard'),true)
    assert.equal(value('clone','dockIslands'),true)
    assert.equal(value('clone','compactNavigation'),false)
    assert.equal(value('clone','homeDashboard'),false)
    assert.equal(value('clone','dockPlace'),'centre')
    assert.equal(value('clone','controlsLevelStyle'),'bars')
})
