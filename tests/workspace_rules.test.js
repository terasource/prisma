const {readFileSync} = require('node:fs')
const assert = require('node:assert/strict')
const vm = require('node:vm')
const path = require('node:path')
const {test} = require('node:test')
const context = vm.createContext({})
vm.runInContext(readFileSync(path.join(__dirname, '../ui/WorkspaceRules.js'), 'utf8'), context)
const {evaluate} = context

test('additional monitor can suggest one bound profile, with no automatic action', () => {
    const changed = {type: 'outputs-changed', previous: 1, next: 2}
    const state = {suggestOnSecondMonitor: true, profile: {id: 'dev', name: 'Development'}}
    const result = evaluate(changed, state)
    assert.equal(result.profileId, 'dev')
    assert.equal(result.rule, 'additional-monitor')
    assert.equal(evaluate({...changed, next: 1}, state), null)
    assert.equal(evaluate(changed, {...state, suggestOnSecondMonitor: false}), null)
    assert.equal(evaluate(changed, {...state, presentationMode: true}), null)
    assert.equal(evaluate(changed, {...state, profile: {}}), null)
})


test('monitor removal never moves anything by default; opt-in requires an active profile', () => {
    const changed = {type: 'outputs-changed', previous: 2, next: 1}
    assert.equal(evaluate(changed, {activeProfileId: 'dev'}), null)
    assert.equal(evaluate(changed, {adaptOnDisconnect: true}), null)
    const result = evaluate(changed, {adaptOnDisconnect: true, activeProfileId: 'dev'})
    assert.equal(result.rule, 'single-monitor-adapt')
    assert.equal(result.profileId, 'dev')
})

test('explicit monitor profile does not silently fall back if removed', () => {
    const event = {type: 'outputs-changed', previous: 1, next: 2}
    const state = {suggestOnSecondMonitor: true, profile: {id: 'bound'}, chosenProfileId: 'selected',
        profiles: [{id: 'selected', name: 'Selected'}]}
    assert.equal(evaluate(event, state).profileId, 'selected')
    assert.equal(evaluate(event, {...state, profiles: []}), null)
})

test('incomplete or invalid output counts never trigger an action', () => {
    const state = {suggestOnSecondMonitor: true, profile: {id: 'dev'},
        adaptOnDisconnect: true, activeProfileId: 'dev'}
    for (const [previous, next] of [[0, 2], [2, 0], [2.5, 1], [2, '1'], [-1, 2]]) {
        assert.equal(evaluate({type: 'outputs-changed', previous, next}, state), null)
    }
    assert.equal(evaluate({type: 'outputs-changed', previous: 2, next: 3}, state).rule,
        'additional-monitor')
})
