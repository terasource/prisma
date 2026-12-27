const {readFileSync} = require('node:fs')
const {resolve} = require('node:path')
const {test} = require('node:test')
const assert = require('node:assert/strict')
const {completionQuietRange, completionQuietSchedule, completionQuietActive} =
    new Function(readFileSync(resolve(__dirname, '../ui/NotificationFilters.js'), 'utf8')
        .replace('.pragma library', '') + '\nreturn {completionQuietRange, completionQuietSchedule, completionQuietActive}')()

const at = (hours, minutes) => new Date(2026, 11, 27, hours, minutes)

test('validates a single explicit pair of distinct, canonical local times', () => {
    assert.equal(completionQuietSchedule('22:00', '08:00'), '22:00-08:00')
    assert.deepEqual(completionQuietRange('22:00-08:00'), {start: '22:00', end: '08:00'})
    for (const [start, end] of [
        ['22:00', '22:00'], ['2:00', '08:00'], ['24:00', '08:00'], ['22:60', '08:00'],
        ['22:00 ', '08:00'], ['22:00', '8:00'], [2200, '08:00'], ['', ''],
    ]) assert.equal(completionQuietSchedule(start, end), null)
    for (const raw of ['', null, {}, '22:00-22:00', '22:00-08:00\n', '22:00-08:00-07:00'])
        assert.equal(completionQuietRange(raw), null)
})

test('same-day and overnight ranges include the start but exclude the end', () => {
    for (const [hours, minutes, expect] of [[8,59,false],[9,0,true],[16,59,true],[17,0,false],[0,0,false]])
        assert.equal(completionQuietActive('09:00-17:00', at(hours,minutes)), expect)
    for (const [hours, minutes, expect] of [[21,59,false],[22,0,true],[23,59,true],[0,0,true],[7,59,true],[8,0,false]])
        assert.equal(completionQuietActive('22:00-08:00', at(hours,minutes)), expect)
    assert.equal(completionQuietActive('23:59-00:00', at(23,59)), true)
    assert.equal(completionQuietActive('23:59-00:00', at(0,0)), false)
})

test('unknown or corrupted preferences and clocks never silently mute replies', () => {
    for (const raw of ['', '09:00-09:00', '24:00-08:00', 'corrupt', null])
        assert.equal(completionQuietActive(raw, at(22,0)), false)
    for (const clock of [null, new Date(NaN), {}, {getHours:()=>24,getMinutes:()=>0}])
        assert.equal(completionQuietActive('22:00-08:00', clock), false)
})

test('uses local wall-clock minutes through both DST occurrences, not UTC or elapsed time', () => {
    const old = process.env.TZ
    try {
        process.env.TZ = 'America/New_York'
        assert.equal(completionQuietActive('01:00-02:00', new Date('2026-11-01T05:30:00Z')), true)
        assert.equal(completionQuietActive('01:00-02:00', new Date('2026-11-01T06:30:00Z')), true)
        assert.equal(completionQuietActive('01:00-02:00', new Date('2026-11-01T07:00:00Z')), false)
        process.env.TZ = 'Europe/Istanbul'
        assert.equal(completionQuietActive('08:00-09:00', new Date('2026-12-27T05:30:00Z')), true)
    } finally {
        if (old === undefined) delete process.env.TZ
        else process.env.TZ = old
    }
})
