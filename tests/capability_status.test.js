const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const source = fs.readFileSync(path.resolve(__dirname, '../ui/CapabilityStatus.js'), 'utf8').replace('.pragma library', '')
const { hostName, tileState, captureState, noticeState, agentState } = Function(source + '\nreturn {hostName, tileState, captureState, noticeState, agentState};')()

test('native Qt-only host is not a real macOS platform, even with an island layout', () => {
    assert.equal(hostName(true, 'linux'), 'Qt native preview')
    assert.equal(hostName(true, 'osx'), 'macOS')
    assert.equal(hostName(true, 'windows'), 'Windows')
    assert.equal(hostName(false, 'linux'), 'KDE / Linux')
})

test('native tile preview is distinguished from verified window writing', () => {
    assert.equal(tileState(false, true, true, true, false), 'preview')
    assert.equal(tileState(false, true, false, false, true), 'ready')
    assert.equal(tileState(false, false, false, false, true), 'unavailable')
    assert.equal(tileState(true, false, false, true, true), 'unsupported')
})

test('capture reports actual backing capability without requesting permission', () => {
    assert.equal(captureState(true, 'osx', false, true), 'unknown')
    assert.equal(captureState(true, 'windows', false, true), 'ready')
    assert.equal(captureState(true, 'linux', false, false), 'unsupported')
    assert.equal(captureState(false, 'linux', false, false), 'unavailable')
    assert.equal(captureState(false, 'linux', true, true), 'private')
})

test('optional notices and agent feeds have clear disabled and privacy states', () => {
    assert.equal(noticeState(true, false, true, false, false), 'off')
    assert.equal(noticeState(true, false, false, false, false), 'unsupported')
    assert.equal(noticeState(false, false, false, false, true), 'unknown')
    assert.equal(noticeState(true, true, true, true, true), 'private')
    assert.equal(agentState(true, true, true, 'ready'), 'private')
    assert.equal(agentState(false, true, false, 'disabled'), 'off')
    assert.equal(agentState(false, true, true, 'stale'), 'unavailable')
    assert.equal(agentState(false, true, true, 'ready'), 'ready')
})
