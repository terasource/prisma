const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const source = fs.readFileSync(path.resolve(__dirname, '../ui/PerformancePolicy.js'), 'utf8').replace('.pragma library', '')
const { lightEffects, replayWanted, defaultReplayMode } = Function(source + '\nreturn {lightEffects, replayWanted, defaultReplayMode};')()

test('game light effects are temporary and respect a deliberate opt-out', () => {
    assert.equal(lightEffects(false, false, false, true), false)
    assert.equal(lightEffects(false, false, true, true), true)
    assert.equal(lightEffects(false, false, true, false), false)
    assert.equal(lightEffects(false, false, false, true), false)
    assert.equal(lightEffects(true, false, true, false), true)
    assert.equal(lightEffects(false, true, false, false), true)
})

test('replay buffering needs an explicit mode and is never active in private presentation or a mirror', () => {
    assert.equal(replayWanted('off', true, true, false, false), false)
    assert.equal(replayWanted(undefined, true, true, false, false), false)
    assert.equal(replayWanted('games', false, true, false, false), false)
    assert.equal(replayWanted('games', true, true, false, false), true)
    assert.equal(replayWanted('always', false, true, false, false), true)
    assert.equal(replayWanted('always', true, false, false, false), false)
    assert.equal(replayWanted('always', true, true, true, false), false)
    assert.equal(replayWanted('always', true, true, false, true), false)
})

test('fresh settings do not automatically buffer game recordings', () => {
    assert.equal(defaultReplayMode(), 'off')
})
