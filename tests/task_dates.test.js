const { readFileSync, existsSync } = require('node:fs')
const { join } = require('node:path')
const { test } = require('node:test')
const assert = require('node:assert/strict')
const vm = require('node:vm')
function dates() {
    const path = join(__dirname, '../ui/TaskDates.js')
    assert.ok(existsSync(path), 'task dates module exists')
    const context = vm.createContext({})
    vm.runInContext(readFileSync(path, 'utf8').replace(/^\.pragma library\n/, ''), context)
    return context
}
test('valid date is exact Gregorian day, optional clearing is distinct', () => {
    const { isIsoDay, isOptionalDate } = dates()
    for (const d of ['0001-01-01','2028-02-29','2000-02-29','9999-12-31']) assert.equal(isIsoDay(d),true,d)
    for (const d of ['',null,undefined,42,'0000-01-01','2027-02-29','1900-02-29','2028-2-29','2027-13-01','2027-04-31','2027-00-01','2027-01-00',' 2027-01-01','2027-01-01\n','2027-01-01T00:00:00Z']) assert.equal(isIsoDay(d),false,String(d))
    assert.equal(isOptionalDate(''),true)
    assert.equal(isOptionalDate('2028-02-29'),true)
    assert.equal(isOptionalDate(null),false)
})
test('dates are compared to the caller-supplied local day, not UTC or event timestamps', () => {
    const { status } = dates()
    const row = dueDate => ({ dueDate, completed: false })
    assert.equal(status(row('2027-01-01'),'2027-01-02'),'overdue')
    assert.equal(status(row('2027-01-02'),'2027-01-02'),'today')
    assert.equal(status(row('2027-01-03'),'2027-01-02'),'upcoming')
    assert.equal(status({ dueDate:'2027-01-01',completed:true },'2027-01-02'),'dated')
    assert.equal(status(row('2027-01-01'),'invalid'),'dated')
    assert.equal(status({ completed:false },'2027-01-02'),'none')
    assert.equal(status(row(''),'2027-01-02'),'none')
    assert.equal(status(row('2027-02-29'),'2027-01-02'),'unavailable')
    assert.equal(status({ dueDate:'2027-01-01',dueDateUnavailable:true },'2027-01-02'),'unavailable')
})
test('due-date facets preserve input order and distinguish undated, completed, and invalid', () => {
    const { filterRows } = dates()
    const rows = Object.freeze([
        Object.freeze({id:'future',dueDate:'2027-01-03',completed:false}),
        Object.freeze({id:'old',dueDate:'2027-01-01',completed:false}),
        Object.freeze({id:'today',dueDate:'2027-01-02',completed:false}),
        Object.freeze({id:'old-2',dueDate:'2026-12-01',completed:false}),
        Object.freeze({id:'undated',completed:false}),
        Object.freeze({id:'completed-old',dueDate:'2027-01-01',completed:true}),
        Object.freeze({id:'completed-undated',completed:true}),
        Object.freeze({id:'corrupt',dueDateUnavailable:true}),
        Object.freeze({id:'invalid',dueDate:'2027-02-29',completed:false}),
    ])
    const ids = (mode, day) => Array.from(filterRows(rows,mode,day), row => row.id)
    const day = '2027-01-02'
    assert.deepEqual(ids('all',day),rows.map(row=>row.id))
    assert.deepEqual(ids('invalid-mode',day),rows.map(row=>row.id))
    assert.deepEqual(ids('overdue',day),['old','old-2'])
    assert.deepEqual(ids('today',day),['today'])
    assert.deepEqual(ids('upcoming',day),['future'])
    assert.deepEqual(ids('none',day),['undated','completed-undated'])
    assert.deepEqual(ids('today','2027-01-03'),['future'])
    assert.deepEqual(ids('overdue','2027-01-03'),['old','today','old-2'])
    assert.deepEqual(ids('upcoming','not-a-date'),[])
    assert.deepEqual(Array.from(filterRows(null,'all',day)),[])
    assert.equal(filterRows(rows,'today',day)[0],rows[2], 'filter preserves original record identity')
})
