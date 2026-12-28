const {readFileSync} = require('node:fs')
const {resolve} = require('node:path')
const assert = require('node:assert/strict')
const {test} = require('node:test')
const vm = require('node:vm')

const context = vm.createContext({})
vm.runInContext(readFileSync(resolve(__dirname, '../ui/Reminders.js'), 'utf8').replace('.pragma library', ''), context)
const now = new Date(2026, 11, 25, 14, 10, 30).getTime() // A Friday.
const at = (...parts) => new Date(...parts).getTime()
const plain = source => { const found = context.parse(source, now); return found && [found.at, found.text] }

test('spans of time', () => {
    assert.deepEqual(plain('20 dk sonra çayı kapat'), [now + 1200000, 'çayı kapat'])
    assert.deepEqual(plain('20dk sonra Çayı Kapat'), [now + 1200000, 'Çayı Kapat'])
    assert.deepEqual(plain('1,5 saat sonra mola'), [now + 5400000, 'mola'])
    assert.deepEqual(plain('yarım saat sonra ara'), [now + 1800000, 'ara'])
    assert.deepEqual(plain('1 saat 20 dakika sonra fırın'), [now + 4800000, 'fırın'])
    assert.deepEqual(plain('in 5 minutes stretch a bit'), [now + 300000, 'stretch a bit'])
})
test('times of day', () => {
    assert.deepEqual(plain('18:00 ekmek al'), [at(2026, 11, 25, 18, 0), 'ekmek al'])
    assert.deepEqual(plain("18.30'da maç"), [at(2026, 11, 25, 18, 30), 'maç'])
    assert.deepEqual(plain('9:30 ilaç'), [at(2026, 11, 26, 9, 30), 'ilaç'])
    assert.deepEqual(plain('yarın saat 9:30 toplantı'), [at(2026, 11, 26, 9, 30), 'toplantı'])
    assert.deepEqual(plain('cuma 12:00 rapor'), [at(2027, 0, 1, 12, 0), 'rapor'])
    assert.deepEqual(plain('cuma 20:00 film'), [at(2026, 11, 25, 20, 0), 'film'])
    assert.deepEqual(plain('salı 08:15 ders'), [at(2026, 11, 29, 8, 15), 'ders'])
})
test('ordinary searches are left alone', () => {
    for (const text of ['firefox', '20 dk', '20 dk odak', '12*8', '100 dolar kaç tl', '20 dk sonra', 'bugün 9:00 geçmiş',
        'yarın görüşürüz', '25:00 olmaz', '3 saat film', ''])
        assert.equal(plain(text), null, text)
})

test('appointments preserve the title and handle noon, midnight and invalid hours', () => {
    for (const [source, hour] of [['Dentist at 3 pm tomorrow', 15], ['Dentist 12 am tomorrow', 0],
        ['Dentist 12 pm tomorrow', 12], ['yarın 15:00 Dentist', 15]]) {
        const result = context.appointment(source, now)
        assert.equal(result.at, at(2026, 11, 26, hour))
        assert.equal(result.text, 'Dentist')
    }
    assert.equal(context.appointment('Dentist 25 pm tomorrow', now), null)
})

test('calendar title followed by day and time is parsed without changing the title', () => {
    for (const [source, hour, minute, title] of [
        ['Call mum tomorrow 6pm', 18, 0, 'Call mum'],
        ['toplantı yarın 09:30', 9, 30, 'toplantı'],
        ['Study tomorrow at 12 am', 0, 0, 'Study'],
    ]) {
        const result = context.appointment(source, now)
        assert.equal(result?.at, at(2026, 11, 26, hour, minute))
        assert.equal(result.text, title)
    }
    assert.equal(context.appointment('Call mum tomorrow 25:00', now), null)
    assert.equal(context.appointment('Call mum tomorrow 6', now), null)
})
